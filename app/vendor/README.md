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

Update: take the same version from crates.io and apply the changes again (each
is marked with a `PanelOS:` comment).
