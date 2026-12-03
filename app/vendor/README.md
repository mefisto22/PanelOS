# Vendored crates

Crates used in a modified form, through `[patch.crates-io]` in `app/Cargo.toml`.

## i-slint-renderer-skia 1.18.1

Slint's Skia renderer (GPL-3.0-only, among other licences; see its `LICENSES`),
used by the GPU build. Changes:

- `itemrenderer.rs`, `draw_image_impl`: the image origin is no longer rounded to
  whole device pixels, so images moving slowly (the home page's drifting sky)
  move smoothly instead of a pixel at a time.
- `lib.rs`, `free_graphics_resources`: the layer cache (`cache-rendering-hint`)
  also forgets a destroyed component. Without it a component created later at
  the same address (a page swapped for another one) showed the old layer.

## i-slint-core 1.18.1

Slint's runtime core (same licences, see its `LICENSES`). Change, in
`model/repeater.rs` (re-exported from `model.rs`):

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

Change, in `input.rs` (`process_mouse_input`, `send_mouse_event_to_item`, `exit_path`):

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

Update: take the same version from crates.io and apply the changes again (each
is marked with a `PanelOS:` comment).
