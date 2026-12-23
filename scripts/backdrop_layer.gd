extends RefCounted
## Backdrop appearance layer — a full-window image drawn BEHIND the app content
## at reduced opacity, with a slow ambient animation (ken burns / drift /
## still). The image source is the config's backdrops folder; "auto" picks an
## animation per display. Extracted from the UI god-script (splash_intro.gd
## pattern) so the pure decisions stay headlessly probeable.
##
## Settings (via config_manager):
##   backdrops          — enable/disable the layer (default true)
##   folders.backdrops  — folder reference (default "./Pictures")
##   backdrop_animation — auto | ken_burns | drift | still (default auto)

const IMG_EXTS := ["png", "jpg", "jpeg", "webp", "bmp"]
const BACKDROP_ALPHA := 0.25
const ANIMATIONS := ["ken_burns", "drift", "still"]
## Sits below every sibling (RootVBox is z_index 0), above the window clear
## colour — the app's background.
const Z_INDEX := -10
## The layer is oversized by this factor so ken-burns/drift can pan & zoom
## without ever exposing an edge.
const OVERSIZE := 1.18
const KEN_BURNS_S := 46.0
const DRIFT_S := 58.0

var _config: RefCounted = null
var _host: Control = null
var _layer: TextureRect = null
var _tween: Tween = null
var _base_pos := Vector2.ZERO
var _anim_kind := ""

func setup(config_mgr: RefCounted) -> void:
	_config = config_mgr

## (Re)build the backdrop on the host. Idempotent — tears down any previous
## layer first. Call at startup and after a config save so toggles/folder/
## animation changes land live.
func refresh(host: Control) -> void:
	_host = host
	_teardown()
	if _config == null:
		return
	if not bool(_config.get_setting("backdrops", true)):
		return
	var ref := "./Pictures"
	var folders: Variant = _config.get_setting("folders", {})
	if folders is Dictionary:
		ref = String((folders as Dictionary).get("backdrops", "./Pictures"))
	var folder := String(_config.resolve_folder(ref)) if _config.has_method("resolve_folder") else ref
	var images := scan_images(folder)
	if images.is_empty():
		return
	var tex := _load_texture(String(images[randi() % images.size()]))
	if tex == null:
		return
	_build_layer(tex)
	_animate(pick_animation(String(_config.get_setting("backdrop_animation", "auto"))))

## Pure: every image file directly in a folder (sorted, deterministic).
## Sub-folders are not recursed; unreadable/absent folders yield [].
static func scan_images(folder: String) -> Array:
	var out: Array = []
	if folder.is_empty():
		return out
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and IMG_EXTS.has(String(entry).get_extension().to_lower()):
			out.append(folder.path_join(String(entry)))
		entry = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out

## Pure: resolve the configured animation. "auto" (or anything unknown) picks
## one of the supported animations at random.
static func pick_animation(configured: String) -> String:
	var c := configured.strip_edges().to_lower()
	if ANIMATIONS.has(c):
		return c
	return ANIMATIONS[randi() % ANIMATIONS.size()]

# --- layer --------------------------------------------------------------------

func _build_layer(tex: Texture2D) -> void:
	_layer = TextureRect.new()
	_layer.texture = tex
	_layer.expand = true
	_layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.z_index = Z_INDEX
	_layer.modulate.a = BACKDROP_ALPHA
	_host.add_child(_layer)
	_fit_layer()
	var vp := _host.get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_resized):
		vp.size_changed.connect(_on_resized)

## Size the layer to cover the window (oversized + centred) and reset the
## animation transform so panning/zooming always has margin to work in.
func _fit_layer() -> void:
	if _layer == null or not is_instance_valid(_layer) or _host == null:
		return
	var vp := _host.get_viewport()
	if vp == null:
		return
	var s := vp.get_visible_rect().size
	_layer.size = s * OVERSIZE
	_base_pos = -(Vector2(s.x, s.y) * (OVERSIZE - 1.0)) * 0.5
	_layer.position = _base_pos
	_layer.scale = Vector2.ONE
	_layer.pivot_offset = _layer.size * 0.5

func _on_resized() -> void:
	_fit_layer()
	# Restart the animation from the new base so the framing stays correct.
	if _anim_kind != "" and _anim_kind != "still":
		_animate(_anim_kind)

func _animate(kind: String) -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	_anim_kind = kind
	if _tween != null and is_instance_valid(_tween):
		_tween.kill()
	_tween = _layer.create_tween()
	match kind:
		"ken_burns":
			var half := KEN_BURNS_S * 0.5
			var zoom := Vector2(1.07, 1.07)
			var pan := Vector2(_layer.size.x * 0.025, _layer.size.y * 0.025)
			_tween.set_loops()
			_tween.tween_property(_layer, "scale", zoom, half).set_ease(Tween.EASE_IN_OUT)
			_tween.parallel().tween_property(_layer, "position", _base_pos + pan, half).set_ease(Tween.EASE_IN_OUT)
			_tween.tween_property(_layer, "scale", Vector2.ONE, half).set_ease(Tween.EASE_IN_OUT)
			_tween.parallel().tween_property(_layer, "position", _base_pos, half).set_ease(Tween.EASE_IN_OUT)
		"drift":
			var half := DRIFT_S * 0.5
			var pan := Vector2(_layer.size.x * 0.03, _layer.size.y * 0.015)
			_tween.set_loops()
			_tween.tween_property(_layer, "position", _base_pos + pan, half).set_ease(Tween.EASE_IN_OUT)
			_tween.tween_property(_layer, "position", _base_pos, half).set_ease(Tween.EASE_IN_OUT)
		"still":
			pass

func _teardown() -> void:
	if _tween != null and is_instance_valid(_tween):
		_tween.kill()
	_tween = null
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_anim_kind = ""
	if _host != null:
		var vp := _host.get_viewport()
		if vp != null and vp.size_changed.is_connected(_on_resized):
			vp.size_changed.disconnect(_on_resized)

func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var im := Image.load_from_file(path)
	if im != null:
		return ImageTexture.create_from_image(im)
	return null