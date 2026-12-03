# Vendored crates

Crates used in a modified form, through `[patch.crates-io]` in `app/Cargo.toml`.

## i-slint-renderer-skia 1.19.0

Slint's Skia renderer (GPL-3.0-only, among other licences; see its `LICENSES`),
used by the GPU build. Changes:

- `itemrenderer.rs`, `draw_image_impl`: the image origin is no longer rounded to
  whole device pixels, so images moving slowly (the weather scenes' drifting sky)
  move smoothly instead of a pixel at a time (`PANELOS_ALIGN_IMAGES=1` brings
  the upstream rounding back, for measurements).
- `itemrenderer.rs`, `render_and_blend_layer`: a cached layer (`cache-rendering-hint`)
  that moves is drawn at its exact sub-pixel position along the axes it moves on
  (linear filtering), so a scrolling title or the wandering clock glides; a still
  layer is rounded to whole pixels as upstream, so it is no softer at rest
  (`PANELOS_ALIGN_LAYERS=1` always rounds, for measurements).
- `itemrenderer.rs`, `draw_text`, `draw_text_input` and `draw_glyph_run`: the same
  for text: a moving text's origin is not rounded along the axes it moves on (Skia
  keeps glyphs on quarter pixels across), and a vertical move turns Skia's baseline
  snap off for its glyphs (with the snap on, Skia rounds their y to whole pixels);
  a still text is drawn as upstream (`PANELOS_ALIGN_TEXT=1` always rounds, for
  measurements).
- `panelos_motion.rs` (new), used from `itemrenderer.rs` (`moving_axes` and the
  `_axes` variants of the two rounding helpers) and `lib.rs` (the cache in
  `SkiaRenderer`, cleared with the other caches and per destroyed component): the
  last device position of each layer and text item drawn. An axis counts as moving
  while its position changed in two draws less than 0.2 s apart, the last one less
  than 0.2 s ago (a single jump, as when a layout changes, does not count). After a
  frame with a move the renderer asks for one more frame 0.22 s later (a timer, not
  a frame at every refresh), so the item is drawn rounded again once it has
  stopped, and a motion that steps only now and then draws no frames in between.
  No allocation per frame (an entry per item, made when it is first drawn; the
  timer is set up once).
- `cached_image.rs` (`panelos_image_counts`, exported from `lib.rs`) and
  `itemrenderer.rs` (`colorize_image`): two counters for the app's development
  frame statistics, the Skia images made from pixels (a picture not in the image
  cache, uploaded to the GPU again when drawn) and the tinted copies made. One
  atomic add each, nothing else changes.
- `panelos_tint.rs` (new), used from `itemrenderer.rs` (`panelos_colorize_image`,
  called by `draw_image_impl` instead of `colorize_image`, and the `tint_cache`
  next to the other caches) and `lib.rs` (the cache in `SkiaRenderer`, cleared with
  the other graphics caches): a tinted copy (`colorize`) is made once and used
  again. The renderer makes an image element's picture again whenever a property
  it read is marked changed, which for an animated element is every frame even
  when its picture and colour stay the same (the weather icon's frames), and
  upstream makes a new tinted copy on the GPU each time. A copy is found again by
  the Skia image it was made from (the same object, which the entry holds, so no
  other image can take its address), the exact brush, the scale factor and the
  GPU context; only pictures in memory are looked up (a texture's pixels could
  change). At most 32 copies and 4 MiB (a copy and the picture it holds count
  together), the least recently used go first; a bigger copy is made each time,
  as upstream. No allocation when a copy is found.

## i-slint-core 1.19.0

Slint's runtime core (same licences, see its `LICENSES`). Change, in
`model/repeater.rs` (re-exported from `model.rs`; in 1.19 the walk is wrapped in
`Repeater::ensure_updated` and `ConditionalInner::ensure_updated`):

- Before every frame and every pointer event Slint walks the whole item tree to
  create or remove the instances of `if` and `for` elements
  (`WindowInner::ensure_tree_instantiated`). With the home pages' grids this
  walk took about half of the UI thread while swiping on the NSPanel Pro 120.
  Each `Repeater` and `Conditional` now keeps a `PropertyTracker` over the walk
  of its instances and goes into them only when a property read there changed
  (or the last walk created or removed instances). Unchanged subtrees are
  skipped.
- `set_full_instantiation_walk(true)` brings the old full walk back
  (the app sets it when `NSPANEL_SLINT_FULLWALK` is set);
  `instantiation_counters()` counts walked and skipped subtrees (the app's
  `NSPANEL_FRAME_STATS` slow-loop lines show them).
- `set_instantiation_timing(true)` times the walk (the outermost
  `ensure_tree_instantiated` only); `instantiation_time_us()` returns the
  microseconds so far. The app turns it on only while `NSPANEL_FRAME_STATS`
  is on, and its slow-loop and slow-touch lines show the walk's share.

Change, in `input.rs` (`process_mouse_input`, `send_mouse_event_to_item`, `exit_path`; the
items to visit are a parameter of their own, `exit_items`, next to 1.19's `subtree_path`):

- An event without a position (the pointer's `Exit`, which the app sends after every
  release) is cut off by no clipping item, so Slint sent it through the whole item tree,
  hidden pages included, computing every item's geometry (bindings, text sizes) on the
  way. On the NSPanel Pro 120 this was most of the ~22 ms of a release. Outside the
  last event's path the Exit had no effect (only `Clip` and `Flickable` see a
  positionless event before their children; a `Flickable` holding a press is on the
  path), so it now goes only through the items the last event reached, the items
  waiting for a delayed Exit and the observers. `send_exit_events` then sends Exit to
  them as before.
- `input::set_full_exit_walk(true)` brings the whole-tree Exit back (the app sets it
  when `NSPANEL_SLINT_EXIT_FULLWALK` is set).

Change, in `items/input_items.rs` (`SwipeGestureHandler`):

- A press reached the children of a `SwipeGestureHandler` only 100 ms after the finger landed (Slint first
  waits to see whether it becomes a swipe). The home pager wraps every page, so every tap's pressed look came
  100 ms late. `items::set_swipe_press_delay_ms(ms)` sets the delay (0: at once; the handler still takes the
  pointer from the child when the swipe is recognised); the app uses 40 ms, `NSPANEL_SWIPE_PRESS_DELAY_MS`
  overrides it.

Change, in `item_rendering.rs` (`render_layer`):

- `layer_counters()` counts the cached layers drawn and those rendered again (the app's
  `NSPANEL_FRAME_STATS` frame lines show them as `layers drawn … made …`).

Update (both crates): take the same version from crates.io and apply the changes again (each is
marked with a `PanelOS:` comment; `panelos_motion.rs` is PanelOS's own file).
