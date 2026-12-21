extends RefCounted
## Startup intro overlay, extracted from the UI god-script.
##
## Shows a circular splash image that fades in to PEAK_ALPHA and fades out
## once the view settles (greeting appears / bootstrap drains / query fails),
## with optional splash music that fades alongside. It never sticks: a
## safety-net timer settles the intro even if no trigger fires.
##
## Settings (via config_manager):
##   splash_image — explicit image path (overrides the splash/ folder scan)
##   splash_audio — explicit mp3 path (overrides <audio>/splash.mp3)
##   splash_mute  — skip the music entirely

signal settled
signal reveal_started

const START_ALPHA := 0.25
const PEAK_ALPHA := 1.0
const REST_ALPHA := 0.5
const FADE_IN_S := 0.7
const HOLD_S := 1.0
const DIM_S := 0.8
const FADE_OUT_S := 0.9
const MUSIC_FADE_S := 2.0
const SAFETY_NET_S := 8.0
const Z_INDEX := 150
const IMG_EXTS := ["png", "jpg", "jpeg", "webp", "gif"]
# Splash diameter as a fraction of the window's smaller side.
const SIZE_FACTOR := 0.8

## True while the overlay is up (between play() and settle()).
var active := false

var _host: Control = null
var _config: RefCounted = null
var _image_base := ""
var _audio_base := ""

var _rect: TextureRect = null
var _center: CenterContainer = null
var _player: AudioStreamPlayer = null
var _intro_tween: Tween = null

func setup(host: Control, config_mgr: RefCounted) -> void:
	_host = host
	_config = config_mgr

func set_media_folders(image_base: String, audio_base: String) -> void:
	_image_base = image_base.trim_suffix("/")
	_audio_base = audio_base.trim_suffix("/")

func _setting(key: String, default: Variant) -> Variant:
	if _config != null:
		return _config.get_setting(key, default)
	return default

# Build + show the overlay. parent: where the overlay lives; area_rect: the
# message area to centre within (global coords; empty = centre on parent).
func play(parent: Control, area_rect: Rect2) -> void:
	if active or parent == null:
		return
	var img_path := _pick_image_path()
	if img_path.is_empty():
		return
	var tex := _load_texture(img_path)
	if tex == null:
		return
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.z_index = Z_INDEX
	# Centre within the given area (below the header), not the whole window.
	if area_rect.size.x > 4.0 and area_rect.size.y > 4.0:
		var pr := parent.get_global_rect()
		center.offset_left += area_rect.position.x - pr.position.x
		center.offset_top += area_rect.position.y - pr.position.y
		center.offset_right -= pr.end.x - area_rect.end.x
		center.offset_bottom -= pr.end.y - area_rect.end.y
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand = true
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rect = rect
	_apply_rect_size()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/splash_circle.gdshader")
	rect.material = mat
	rect.modulate.a = START_ALPHA
	center.add_child(rect)
	parent.add_child(center)
	_center = center
	# Choreography: ramp 25%→100%, hold 1s, then dim to 50% while the app
	# chrome fades in (reveal_started fires as the dim begins). settle() then
	# fades the remainder out once the view is ready.
	_intro_tween = rect.create_tween()
	_intro_tween.tween_property(rect, "modulate:a", PEAK_ALPHA, FADE_IN_S)
	_intro_tween.tween_interval(HOLD_S)
	_intro_tween.tween_callback(func() -> void: reveal_started.emit())
	_intro_tween.tween_property(rect, "modulate:a", REST_ALPHA, DIM_S)
	active = true
	# Keep the logo sized to the window as it resizes (e.g. it maximises after
	# the app loads), so it never sits small in a corner.
	var vp := _host.get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	_play_music()
	# Safety net: if no trigger ever lands, settle anyway so nothing sticks.
	if _host.get_tree() != null:
		_host.get_tree().create_timer(SAFETY_NET_S).timeout.connect(settle)

func _apply_rect_size() -> void:
	if _rect == null or not is_instance_valid(_rect) or _host == null:
		return
	var vp := _host.get_viewport()
	if vp == null:
		return
	var win_size := vp.get_visible_rect().size
	var d := minf(win_size.x, win_size.y) * SIZE_FACTOR
	_rect.custom_minimum_size = Vector2(d, d)

func _on_viewport_resized() -> void:
	_apply_rect_size()

func _play_music() -> void:
	if bool(_setting("splash_mute", false)):
		return
	var mp3_path := String(_setting("splash_audio", ""))
	if mp3_path.is_empty():
		mp3_path = _audio_base + "/splash.mp3"
	var stream: AudioStream = null
	if ResourceLoader.exists(mp3_path):
		stream = load(mp3_path)
	elif FileAccess.file_exists(mp3_path):
		stream = AudioStreamMP3.load_from_file(mp3_path)
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	_host.add_child(player)
	player.play()
	_player = player

# Fade the image + music out and free the overlay. Idempotent.
func settle() -> void:
	if not active:
		return
	active = false
	if _rect != null and is_instance_valid(_rect):
		if _intro_tween != null:
			_intro_tween.kill()
		var tw := _rect.create_tween()
		tw.tween_property(_rect, "modulate:a", 0.0, FADE_OUT_S)
		if _center != null and is_instance_valid(_center):
			tw.tween_callback(_center.queue_free)
	_rect = null
	_center = null
	_intro_tween = null
	if _player != null and is_instance_valid(_player):
		var atw := _player.create_tween()
		atw.tween_property(_player, "volume_db", -80.0, MUSIC_FADE_S)
		atw.tween_callback(_player.queue_free)
	_player = null
	settled.emit()

# Explicit setting wins; otherwise scan <image>/splash and res://splash for a
# random image, then fall back to legacy single splash.* files.
func _pick_image_path() -> String:
	var configured := String(_setting("splash_image", ""))
	if not configured.is_empty() and (ResourceLoader.exists(configured) or FileAccess.file_exists(configured)):
		return configured
	var dirs: Array = []
	if not _image_base.is_empty():
		dirs.append(_image_base + "/splash")
	dirs.append("res://splash")
	for d in dirs:
		var ids: Array = []
		var dir := DirAccess.open(String(d))
		if dir != null:
			dir.list_dir_begin()
			var entry := dir.get_next()
			while entry != "":
				if not dir.current_is_dir() and IMG_EXTS.has(String(entry).get_extension().to_lower()):
					ids.append(String(d) + "/" + entry)
				entry = dir.get_next()
			dir.list_dir_end()
		if not ids.is_empty():
			return String(ids[randi() % ids.size()])
	if not _image_base.is_empty():
		for cand in ["splash.png", "splash.jpg", "splash.webp"]:
			var p: String = _image_base + "/" + cand
			if ResourceLoader.exists(p) or FileAccess.file_exists(p):
				return p
	return ""

func _load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var im := Image.load_from_file(path)
	if im != null:
		return ImageTexture.create_from_image(im)
	return null
