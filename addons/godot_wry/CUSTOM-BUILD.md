# godot_wry — CUSTOM BUILD (do not replace with the official release)

The `libgodot_wry.so` in `bin/x86_64-unknown-linux-gnu/` is built from source
(`github.com/doceazedo/godot_wry`, master) — it is **not** the official v1.0.2
prebuilt, and replacing it with that prebuilt reintroduces two bugs:

1. **GTK-init panic.** The official Linux prebuilt panics with
   "GTK has not been initialized. Call `gtk::init` first." the moment a
   `WebView` is instantiated (webkit2gtk-rs needs `gtk::init()`; Godot's own
   GTK init doesn't satisfy the Rust binding). The source build calls
   `gtk::init()` in `build_webview` (see upstream issue #73). The WebView in
   `scripts/web_browser.gd` depends on this.

2. **`set_visible` registration conflict.** The addon exposes a
   `#[func] set_visible` that collides with the inherited `Control.set_visible`,
   producing `ERROR: Object 'WebView' already has member 'set_visible'` on
   every boot. That function was removed here (it was unreachable anyway —
   `Control.set_visible` wins — and nothing calls it; `update_visibility()` is
   the supported path and is wired to the node's `visibility_changed`).

## Rebuilding (Linux x86_64)

```sh
git clone --depth 1 https://github.com/doceazedo/godot_wry.git
cd godot_wry/rust
# remove the conflicting set_visible #[func] from src/lib.rs (see above)
cargo build --release
cp target/release/libgodot_wry.so \
  <project>/addons/godot_wry/bin/x86_64-unknown-linux-gnu/libgodot_wry.so
```

Requires: Rust + `webkit2gtk-4.1` dev + `gtk+-3.0` dev.
(The upstream release is still v1.0.2 — the fixes above live in source, not in
any prebuilt.)