// SPDX-License-Identifier: MIT
/*
 * nspanel-relay: switch the relays of the Sonoff NSPanel Pro 120 (in its wall
 * part, lines RL1..RL4: GPIO3_C2..C5, active high, named "relay1".."relay4"
 * in the board DTS) through the GPIO character device (uAPI v2).
 *
 *   nspanel-relay status          the level of each relay line
 *   nspanel-relay <1-4> on|off    drive the line high or low
 *
 * Nothing in the kernel owns these lines (docs/hardware-120.md): a line keeps
 * the level it was last driven to after this tool exits, and the level the
 * stock U-Boot set from its saved relay state until something drives it.
 * "status" requests the lines "as is" (no direction given), so reading does
 * not change them.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/gpio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define RELAYS 4

struct line {
	char chip[300];
	unsigned int offset;
};

/* Find the chip and offset of the line called name; 0 when found. */
static int find_line(const char *name, struct line *out)
{
	DIR *d = opendir("/dev");
	struct dirent *e;
	int found = -1;

	if (!d)
		return -1;
	while (found && (e = readdir(d))) {
		struct gpiochip_info info;
		char path[300];
		int fd;

		if (strncmp(e->d_name, "gpiochip", 8))
			continue;
		snprintf(path, sizeof(path), "/dev/%s", e->d_name);
		fd = open(path, O_RDONLY);
		if (fd < 0)
			continue;
		if (ioctl(fd, GPIO_GET_CHIPINFO_IOCTL, &info) == 0) {
			for (unsigned int i = 0; i < info.lines; i++) {
				struct gpio_v2_line_info li;

				memset(&li, 0, sizeof(li));
				li.offset = i;
				if (ioctl(fd, GPIO_V2_GET_LINEINFO_IOCTL, &li))
					continue;
				if (!strcmp(li.name, name)) {
					snprintf(out->chip, sizeof(out->chip), "%s", path);
					out->offset = i;
					found = 0;
					break;
				}
			}
		}
		close(fd);
	}
	closedir(d);
	return found;
}

/* Request one line; returns the request fd or -1. flags 0 = as is. */
static int request(const struct line *l, unsigned long long flags, int value)
{
	struct gpio_v2_line_request req;
	int fd = open(l->chip, O_RDWR);
	int ret;

	if (fd < 0)
		return -1;
	memset(&req, 0, sizeof(req));
	req.offsets[0] = l->offset;
	req.num_lines = 1;
	snprintf(req.consumer, sizeof(req.consumer), "nspanel-relay");
	req.config.flags = flags;
	if (flags & GPIO_V2_LINE_FLAG_OUTPUT) {
		req.config.num_attrs = 1;
		req.config.attrs[0].attr.id = GPIO_V2_LINE_ATTR_ID_OUTPUT_VALUES;
		req.config.attrs[0].attr.values = value ? 1 : 0;
		req.config.attrs[0].mask = 1;
	}
	ret = ioctl(fd, GPIO_V2_GET_LINE_IOCTL, &req);
	close(fd);
	return ret ? -1 : req.fd;
}

static int status(void)
{
	int rc = 0;

	for (int n = 1; n <= RELAYS; n++) {
		struct line l;
		struct gpio_v2_line_values v = { .mask = 1 };
		char name[16];
		int fd;

		snprintf(name, sizeof(name), "relay%d", n);
		if (find_line(name, &l)) {
			printf("%s: no such line\n", name);
			rc = 1;
			continue;
		}
		fd = request(&l, 0, 0);
		if (fd < 0 || ioctl(fd, GPIO_V2_LINE_GET_VALUES_IOCTL, &v)) {
			printf("%s: %s\n", name, strerror(errno));
			rc = 1;
		} else {
			printf("%s: %s\n", name, (v.bits & 1) ? "on" : "off");
		}
		if (fd >= 0)
			close(fd);
	}
	return rc;
}

int main(int argc, char **argv)
{
	struct line l;
	char name[16];
	int n, on, fd;

	if (argc == 2 && !strcmp(argv[1], "status"))
		return status();
	if (argc != 3 || (n = atoi(argv[1])) < 1 || n > RELAYS ||
	    (strcmp(argv[2], "on") && strcmp(argv[2], "off"))) {
		fprintf(stderr, "usage: %s status | <1-%d> on|off\n", argv[0], RELAYS);
		return 2;
	}
	on = !strcmp(argv[2], "on");
	snprintf(name, sizeof(name), "relay%d", n);
	if (find_line(name, &l)) {
		fprintf(stderr, "%s: no GPIO line of that name (not an NSPanel Pro 120?)\n", name);
		return 1;
	}
	fd = request(&l, GPIO_V2_LINE_FLAG_OUTPUT, on);
	if (fd < 0) {
		fprintf(stderr, "%s: %s\n", name, strerror(errno));
		return 1;
	}
	close(fd);
	printf("%s: %s\n", name, on ? "on" : "off");
	return 0;
}
