// SPDX-License-Identifier: MIT
/*
 * Minimal PID 1 for bring-up tests on the NSPanel Pro.
 *
 * Logs what the kernel found (to /dev/kmsg, so it ends up in ramoops),
 * switches the backlight on, draws colour bars on /dev/fb0, waits, then does a
 * warm reboot. The warm reboot keeps RAM, so the stock Android can read this
 * boot's log from /sys/fs/pstore afterwards.
 */
#define _GNU_SOURCE
#include <dirent.h>
#include <fcntl.h>
#include <linux/fb.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <sys/stat.h>
#include <unistd.h>

#define HOLD_SECONDS 40

/*
 * Test 13: the video pattern generator of the DSI host (dw-mipi-dsi v1.30,
 * VID_MODE_CFG bit 16 vpg_en, bit 24 vpg_orientation). Mainline writes the
 * debugfs value straight into the register. The pattern replaces the pixel
 * data from the VOP; the sync timing still comes from the DPI interface.
 * Seconds the VOP colour bars stay, then each pattern stays; the total is the
 * same 40 s hold as before.
 */
#define VPG_DIR "/sys/kernel/debug/ff450000.dsi"
#define VOP_BARS_SECONDS 10
#define VPG_SECONDS 15

static int kmsg = -1;

static void say(const char *fmt, ...)
{
	char buf[768];
	int n = snprintf(buf, sizeof(buf), "<5>nspanel-test: ");
	va_list ap;

	va_start(ap, fmt);
	n += vsnprintf(buf + n, sizeof(buf) - n, fmt, ap);
	va_end(ap);
	if (n >= (int)sizeof(buf))
		n = sizeof(buf) - 1;
	if (kmsg >= 0 && write(kmsg, buf, n) < 0)
		kmsg = -1;
}

static void dump_file(const char *path)
{
	char buf[1024];
	int fd = open(path, O_RDONLY);
	ssize_t n;
	char *line, *save = NULL;

	if (fd < 0) {
		say("%s: (missing)\n", path);
		return;
	}
	n = read(fd, buf, sizeof(buf) - 1);
	close(fd);
	if (n < 0)
		n = 0;
	buf[n] = 0;
	for (line = strtok_r(buf, "\n", &save); line; line = strtok_r(NULL, "\n", &save))
		say("%s: %s\n", path, line);
}

static void list_dir(const char *path)
{
	char out[600] = "";
	DIR *d = opendir(path);
	struct dirent *e;

	if (!d) {
		say("%s/: (missing)\n", path);
		return;
	}
	while ((e = readdir(d))) {
		if (e->d_name[0] == '.')
			continue;
		if (strlen(out) + strlen(e->d_name) + 2 >= sizeof(out))
			break;
		strcat(out, e->d_name);
		strcat(out, " ");
	}
	closedir(d);
	say("%s/: %s\n", path, out);
}

static void write_file(const char *path, const char *value)
{
	int fd = open(path, O_WRONLY);

	if (fd < 0) {
		say("write %s: open failed\n", path);
		return;
	}
	if (write(fd, value, strlen(value)) < 0)
		say("write %s: failed\n", path);
	close(fd);
}

static void drm_status(void)
{
	DIR *d = opendir("/sys/class/drm");
	struct dirent *e;
	char path[300];

	if (!d)
		return;
	while ((e = readdir(d))) {
		if (strncmp(e->d_name, "card", 4) || !strchr(e->d_name, '-'))
			continue;
		snprintf(path, sizeof(path), "/sys/class/drm/%s/status", e->d_name);
		dump_file(path);
		snprintf(path, sizeof(path), "/sys/class/drm/%s/modes", e->d_name);
		dump_file(path);
	}
	closedir(d);
}

static void color_bars(void)
{
	static const uint32_t colors[] = {
		0xffff0000, 0xff00ff00, 0xff0000ff, 0xffffffff,
		0xffffff00, 0xff00ffff, 0xffff00ff, 0xff000000,
	};
	struct fb_var_screeninfo var;
	struct fb_fix_screeninfo fix;
	uint8_t *fb;
	unsigned int x, y;
	int fd = open("/dev/fb0", O_RDWR);

	if (fd < 0) {
		say("/dev/fb0: not available\n");
		return;
	}
	if (ioctl(fd, FBIOGET_VSCREENINFO, &var) || ioctl(fd, FBIOGET_FSCREENINFO, &fix)) {
		say("/dev/fb0: ioctl failed\n");
		close(fd);
		return;
	}
	say("fb0: %ux%u, %u bpp, line %u bytes\n", var.xres, var.yres,
	    var.bits_per_pixel, fix.line_length);
	fb = mmap(NULL, fix.smem_len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
	if (fb == MAP_FAILED) {
		say("fb0: mmap failed\n");
		close(fd);
		return;
	}
	for (y = 0; y < var.yres; y++) {
		uint32_t c = colors[(y * 8) / var.yres];

		for (x = 0; x < var.xres; x++) {
			uint8_t *p = fb + y * fix.line_length + x * (var.bits_per_pixel / 8);

			if (var.bits_per_pixel == 32) {
				*(uint32_t *)p = c;
			} else if (var.bits_per_pixel == 16) {
				uint16_t r = (c >> 19) & 0x1f, g = (c >> 10) & 0x3f, b = (c >> 3) & 0x1f;

				*(uint16_t *)p = (r << 11) | (g << 5) | b;
			}
		}
	}
	msync(fb, fix.smem_len, MS_SYNC);
	munmap(fb, fix.smem_len);
	close(fd);
	say("fb0: colour bars drawn\n");
}

/* Temperature of every thermal zone, to see what the thermal driver reads. */
static void thermal(void)
{
	char path[300], type[64], temp[32];
	int i, fd;
	ssize_t n;

	for (i = 0; i < 8; i++) {
		snprintf(path, sizeof(path), "/sys/class/thermal/thermal_zone%d/type", i);
		fd = open(path, O_RDONLY);
		if (fd < 0)
			break;
		n = read(fd, type, sizeof(type) - 1);
		close(fd);
		type[n > 0 ? n - 1 : 0] = 0;
		snprintf(path, sizeof(path), "/sys/class/thermal/thermal_zone%d/temp", i);
		fd = open(path, O_RDONLY);
		n = fd < 0 ? -1 : read(fd, temp, sizeof(temp) - 1);
		if (fd >= 0)
			close(fd);
		if (n > 0)
			temp[n - 1] = 0;
		else
			strcpy(temp, "(read failed)");
		say("thermal_zone%d %s: %s\n", i, type, temp);
	}
}

/* Sleep in 5 s steps and log the temperatures after each step. */
static void wait_logging(int seconds)
{
	while (seconds > 0) {
		int s = seconds < 5 ? seconds : 5;

		sleep(s);
		seconds -= s;
		thermal();
	}
}

/* Enable count of a clock from debugfs, -1 if unknown. */
static int clk_enabled(const char *name)
{
	char path[200], buf[32];
	int fd, n;

	snprintf(path, sizeof(path), "/sys/kernel/debug/clk/%s/clk_enable_count", name);
	fd = open(path, O_RDONLY);
	if (fd < 0)
		return -1;
	n = read(fd, buf, sizeof(buf) - 1);
	close(fd);
	if (n <= 0)
		return -1;
	buf[n] = 0;
	return atoi(buf);
}

/*
 * Read-only register dump through /dev/mem, only when the clock of the block
 * is enabled (reading a block with a gated clock can hang the bus).
 */
static void regdump(const char *what, unsigned long base, unsigned int len,
		    const char *clk)
{
	int en = clk ? clk_enabled(clk) : 1;
	int fd;
	unsigned long off = base & 0xfff;
	volatile uint32_t *p;
	void *map;
	unsigned int i;

	if (en <= 0) {
		say("regs %s: skipped, %s enable count %d\n", what, clk, en);
		return;
	}
	fd = open("/dev/mem", O_RDONLY | O_SYNC);
	if (fd < 0) {
		say("regs %s: /dev/mem open failed\n", what);
		return;
	}
	map = mmap(NULL, len + off, PROT_READ, MAP_SHARED, fd, base - off);
	close(fd);
	if (map == MAP_FAILED) {
		say("regs %s: mmap failed\n", what);
		return;
	}
	p = (volatile uint32_t *)((char *)map + off);
	for (i = 0; i < len / 4; i += 4)
		say("regs %s %08lx: %08x %08x %08x %08x\n", what, base + i * 4,
		    p[i], p[i + 1], p[i + 2], p[i + 3]);
	munmap(map, len + off);
}

/*
 * DSI host, GRF VO words, the inno DSI PHY and VOPB (PX30/PX30S addresses).
 * VOPB: the first 0x300 bytes, the part the stock dump has non-zero values in
 * (docs/restore-120.md, "Stock VOPB registers").
 */
static void dsi_regs(const char *stage)
{
	say("---- DSI registers (%s) ----\n", stage);
	regdump("dsi", 0xff450000, 0x100, "pclk_mipi_dsi");
	regdump("grf", 0xff140430, 0x10, NULL);
	regdump("dphy", 0xff2e0000, 0x400, "pclk_mipidsiphy");
	regdump("vopb", 0xff460000, 0x300, "hclk_vopb");
}

/* Log the lines of a (debugfs) file that contain one of the needles. */
static void grep_file(const char *path, const char *const *needles)
{
	static char buf[65536];
	int fd = open(path, O_RDONLY);
	ssize_t n, got = 0;
	char *line, *save = NULL;
	const char *const *nd;

	if (fd < 0) {
		say("%s: (missing)\n", path);
		return;
	}
	while (got < (ssize_t)sizeof(buf) - 1 &&
	       (n = read(fd, buf + got, sizeof(buf) - 1 - got)) > 0)
		got += n;
	close(fd);
	buf[got] = 0;
	for (line = strtok_r(buf, "\n", &save); line; line = strtok_r(NULL, "\n", &save))
		for (nd = needles; *nd; nd++)
			if (strstr(line, *nd)) {
				say("%s: %s\n", path, line);
				break;
			}
}

/*
 * Panel reset line (GPIO3_A0 = pin 96), panel supply and the DRM state, all
 * read-only from debugfs (test 8, docs/restore-120.md).
 */
static void panel_state(const char *stage)
{
	static const char *const pin[] = { "(gpio3-0)", NULL };
	static const char *const gpio[] = { "gpio-96 ", "reset", NULL };
	static const char *const reg[] = { "lcd", "regulator  ", NULL };
	static const char *const drm[] = { "crtc[", "plane[", "connector[",
		"active=", "enable=", "fb=", "mode:", "crtc=", "size=", NULL };
	char path[300];
	DIR *d = opendir("/sys/kernel/debug/pinctrl");
	struct dirent *e;

	say("---- panel state (%s) ----\n", stage);
	while (d && (e = readdir(d))) {
		if (e->d_name[0] == '.')
			continue;
		snprintf(path, sizeof(path), "/sys/kernel/debug/pinctrl/%s/pinmux-pins", e->d_name);
		grep_file(path, pin);
		snprintf(path, sizeof(path), "/sys/kernel/debug/pinctrl/%s/pinconf-pins", e->d_name);
		grep_file(path, pin);
	}
	if (d)
		closedir(d);
	grep_file("/sys/kernel/debug/gpio", gpio);
	grep_file("/sys/kernel/debug/regulator/regulator_summary", reg);
	grep_file("/sys/kernel/debug/dri/0/state", drm);
}

static void inventory(const char *stage)
{
	say("---- inventory (%s) ----\n", stage);
	list_dir("/sys/class/drm");
	drm_status();
	list_dir("/sys/class/backlight");
	list_dir("/sys/class/graphics");
	list_dir("/sys/block");
	list_dir("/sys/class/regulator");
	list_dir("/sys/bus/platform/drivers/rockchip-drm");
	dump_file("/sys/kernel/debug/devices_deferred");
	thermal();
}

int main(void)
{
	mount("devtmpfs", "/dev", "devtmpfs", 0, NULL);
	mount("proc", "/proc", "proc", 0, NULL);
	mount("sysfs", "/sys", "sysfs", 0, NULL);
	mkdir("/sys/kernel/debug", 0755);
	mount("debugfs", "/sys/kernel/debug", "debugfs", 0, NULL);

	kmsg = open("/dev/kmsg", O_WRONLY);
	say("init started\n");
	dump_file("/proc/version");
	dump_file("/proc/cmdline");
	inventory("t=0");

	wait_logging(3);
	inventory("t=3s");
	dsi_regs("t=3s");
	panel_state("t=3s");

	write_file("/sys/class/backlight/backlight/brightness", "200");
	dump_file("/sys/class/backlight/backlight/actual_brightness");

	wait_logging(10);
	color_bars();
	dsi_regs("after colour bars");
	panel_state("after colour bars");

	say("VOP colour bars for %d s\n", VOP_BARS_SECONDS);
	wait_logging(VOP_BARS_SECONDS);

	list_dir(VPG_DIR);
	say("DSI pattern generator ON, vertical bars, for %d s\n", VPG_SECONDS);
	write_file(VPG_DIR "/vpg_horizontal", "0");
	write_file(VPG_DIR "/vpg", "1");
	dump_file(VPG_DIR "/vpg");
	regdump("dsi", 0xff450000, 0x100, "pclk_mipi_dsi");
	wait_logging(VPG_SECONDS);

	say("DSI pattern generator ON, horizontal bars, for %d s\n", VPG_SECONDS);
	write_file(VPG_DIR "/vpg_horizontal", "1");
	dump_file(VPG_DIR "/vpg_horizontal");
	wait_logging(VPG_SECONDS);

	write_file(VPG_DIR "/vpg", "0");
	say("DSI pattern generator OFF\n");
	say("rebooting\n");
	sync();
	reboot(RB_AUTOBOOT);
	return 0;
}
