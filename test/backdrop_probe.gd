extends SceneTree

## Throwaway probe: the backdrop appearance layer's pure decisions
## (backdrop_layer.gd) — image-folder scanning and animation selection — plus
## the bundled config defaults. The layer itself is visual (needs a window), so
## this covers the testable core only.

const Backdrop := preload("res://scripts/backdrop_layer.gd")

## Unique per run — a fixed path can be polluted by an earlier crashed run.
var SANDBOX := "/tmp/opencode/jo-backdrop-probe-%d" % OS.get_process_id()

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== backdrop probe ==")
	_test_scan_images()
	_test_pick_animation()
	_test_bundled_defaults()
	OS.execute("rm", ["-rf", SANDBOX])
	print("== backdrop probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _write(path: String, text: String = "") -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert(f != null)
	f.store_string(text)
	f.close()

# --- 1. image folder scan -------------------------------------------------------

func _test_scan_images() -> void:
	_write(SANDBOX.path_join("b.png"))
	_write(SANDBOX.path_join("a.jpg"))
	_write(SANDBOX.path_join("c.WEBP"))        # extension match is case-insensitive
	_write(SANDBOX.path_join("notes.txt"))      # not an image
	_write(SANDBOX.path_join("sub").path_join("d.png"))   # sub-folders are not recursed
	var imgs := Backdrop.scan_images(SANDBOX)
	_check(imgs.size() == 3, "scans exactly the 3 images (got %d)" % imgs.size())
	var names: Array = []
	for p in imgs:
		names.append(String(p).get_file())
	_check(names == ["a.jpg", "b.png", "c.WEBP"], "sorted, case-insensitive extensions (got %s)" % str(names))
	_check(Backdrop.scan_images(SANDBOX.path_join("nonexistent")).is_empty(), "absent folder => []")
	_check(Backdrop.scan_images("").is_empty(), "empty folder => []")

# --- 2. animation selection -----------------------------------------------------

func _test_pick_animation() -> void:
	_check(Backdrop.pick_animation("ken_burns") == "ken_burns", "ken_burns passes through")
	_check(Backdrop.pick_animation("drift") == "drift", "drift passes through")
	_check(Backdrop.pick_animation("still") == "still", "still passes through")
	_check(Backdrop.ANIMATIONS.has(Backdrop.pick_animation("auto")), "auto => a supported animation")
	_check(Backdrop.ANIMATIONS.has(Backdrop.pick_animation("bogus")), "unknown => a supported animation")
	_check(Backdrop.ANIMATIONS.has(Backdrop.pick_animation("")), "empty => a supported animation")

# --- 3. bundled config defaults ---------------------------------------------------

func _test_bundled_defaults() -> void:
	var f := FileAccess.open("res://defaults/default.json", FileAccess.READ)
	_check(f != null, "default.json readable")
	if f == null:
		return
	var doc: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	_check(doc is Dictionary, "default.json parses")
	if not (doc is Dictionary):
		return
	var settings: Variant = (doc as Dictionary).get("settings", {})
	_check(settings is Dictionary and bool((settings as Dictionary).get("backdrops", false)), "backdrops defaults on")
	_check(settings is Dictionary and String((settings as Dictionary).get("backdrop_animation", "")) == "auto", "backdrop_animation defaults to auto")
	var folders: Variant = (settings as Dictionary).get("folders", {}) if settings is Dictionary else {}
	_check(folders is Dictionary and String((folders as Dictionary).get("backdrops", "")) == "./Pictures", "folders.backdrops defaults to ./Pictures")