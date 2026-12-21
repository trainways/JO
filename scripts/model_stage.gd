extends Node
## The 3D model stage — a lightbox for GLB models.
##
## Opens by flying a stage card from its source rect (usually a model tile) to
## a centred 3D viewport. The model is softly lit and turns gently on its own
## until touched; from then on it orbits with mouse/finger drag, zooms with the
## wheel or a pinch, and the ◎ / － / ＋ buttons recentre and zoom. ✕ or ESC
## closes — a plain click deliberately does NOT (dragging is the main act, so a
## stray tap should never dismiss the stage).
##
## Dependency-injected like the image lightbox: the host supplies the tree
## (overlay parent) and an optional `on_closed` callback. Models load through
## GLTFDocument (glTF/GLB only — the engine has no FBX importer), so a folder
## without a GLB shows a friendly note on the card instead of the stage.

const GLTF_EXTS := ["glb", "gltf"]
const SPIN_SPEED := 0.35   # gentle idle turntable, rad/s
const PITCH_LIMIT := 1.35  # ~77°, keeps look_at away from straight up/down
const CAM_FOV := 38.0

var _host: Control = null
var _overlay: ColorRect = null
var _panel: Panel = null
var _container: SubViewportContainer = null
var _sub: SubViewport = null
var _source_rect := Rect2()
var _target := Rect2()
var _closing := false
var _on_closed: Callable = Callable()
var _close_btn: Button = null
var _fly_tween: Tween = null

# Orbit state: the camera swings around the model's bounding-box centre.
var _camera: Camera3D = null
var _yaw := 0.7
var _pitch := 0.32
var _distance := 3.0
var _fit_distance := 3.0
var _centre := Vector3.ZERO
var _auto_spin := true

# Touch state for one-finger orbit + two-finger pinch.
var _touch_positions := {}
var _pinch_prev := 0.0

func setup(host: Control) -> void:
	_host = host

func is_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)

## Open the stage on `model_path` (a .glb/.gltf file, or a folder containing
## one), titled `title`. Flies from `source_rect` (or centred if unknown);
## `on_closed` fires once when it closes.
func open(model_path: String, title: String, source_rect: Rect2 = Rect2(), on_closed: Callable = Callable()) -> void:
	if _host == null or is_open():
		return
	_on_closed = on_closed
	_closing = false
	_source_rect = source_rect
	_auto_spin = true
	_yaw = 0.7
	_pitch = 0.32
	_distance = 3.0
	_fit_distance = 3.0
	_centre = Vector3.ZERO
	_touch_positions.clear()
	_pinch_prev = 0.0
	_camera = null
	_close_btn = null
	_fly_tween = null

	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.85)
	overlay.modulate.a = 0.0
	overlay.z_index = 100
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay = overlay
	# Add the backdrop first so its size is the real coordinate space for the
	# card and close button (get_viewport_rect can differ under content scale).
	_host.add_child(overlay)
	# Re-centre whenever the backdrop resizes: the content scale settles shortly
	# after launch (and the window can move), so the card and ✕ must follow the
	# live rect rather than a one-shot target computed at open time.
	overlay.resized.connect(_on_overlay_resized)
	var vp := overlay.size

	# The stage card: a rounded panel that flies from the tile to centre.
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.z_index = 101
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.13, 0.94)
	sb.set_corner_radius_all(14)
	sb.set_border_width_all(1)
	sb.border_color = Color(1, 1, 1, 0.10)
	panel.add_theme_stylebox_override("panel", sb)
	_target = _stage_rect(vp)
	var start := source_rect
	if start.size.x < 4.0 or start.size.y < 4.0:
		start = Rect2((vp - Vector2(200, 160)) * 0.5, Vector2(200, 160))
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position = start.position
	panel.size = start.size
	_panel = panel

	# 3D viewport — or the friendly note when there is no GLB to show.
	var scene := _load_model_scene(_find_glb(model_path))
	if scene != null:
		_container = SubViewportContainer.new()
		_container.stretch = true
		_container.mouse_filter = Control.MOUSE_FILTER_STOP
		_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_sub = SubViewport.new()
		_sub.transparent_bg = true
		_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_sub.size = Vector2i(int(maxf(panel.size.x, 8.0)), int(maxf(panel.size.y, 8.0)))
		_container.add_child(_sub)
		panel.add_child(_container)
		_container.resized.connect(_on_container_resized)
		_container.gui_input.connect(_on_stage_input)
		_build_world(scene)
	else:
		var note := Label.new()
		note.text = _tr("models.unavailable")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.add_theme_font_size_override("font_size", 15)
		note.add_theme_color_override("font_color", Color(0.72, 0.74, 0.80))
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		note.offset_left = 24.0
		note.offset_right = -24.0
		note.offset_top = 48.0
		note.offset_bottom = -56.0
		panel.add_child(note)

	# Title across the top of the card.
	if not title.is_empty():
		var title_label := Label.new()
		title_label.text = title
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title_label.add_theme_font_size_override("font_size", 16)
		title_label.add_theme_color_override("font_color", Color(0.92, 0.93, 0.96))
		title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		title_label.offset_left = 16.0
		title_label.offset_right = -16.0
		title_label.offset_top = 8.0
		title_label.offset_bottom = 36.0
		panel.add_child(title_label)

	# View controls along the bottom of the card: recentre / zoom out / in.
	if scene != null:
		var controls := HBoxContainer.new()
		controls.alignment = BoxContainer.ALIGNMENT_CENTER
		controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		controls.offset_left = 0.0
		controls.offset_right = 0.0
		controls.offset_top = -52.0
		controls.offset_bottom = -10.0
		panel.add_child(controls)
		_add_control_button(controls, "◎", _tr("models.recentre"), _recentre)
		_add_control_button(controls, "－", _tr("models.zoom_out"), func() -> void: _zoom(1.25))
		_add_control_button(controls, "＋", _tr("models.zoom_in"), func() -> void: _zoom(0.8))

	overlay.add_child(panel)

	# On-screen close (✕), top-right of the window — alongside ESC.
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.tooltip_text = _tr("models.close")
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.position = Vector2(vp.x - 56, 12)
	close_btn.z_index = 102
	close_btn.pressed.connect(close)
	overlay.add_child(close_btn)
	_close_btn = close_btn

	# Fade the backdrop in, then fly the card from its source. The fade is its
	# own tween so a resize-driven re-centre never interrupts it.
	var fly := get_tree().create_timer(0.0)
	fly.timeout.connect(func() -> void:
		if not is_instance_valid(overlay):
			return
		var fade := overlay.create_tween()
		fade.tween_property(overlay, "modulate:a", 1.0, 0.4)
		_fly_tween = overlay.create_tween().set_parallel(true)
		_fly_tween.tween_property(panel, "position", _target.position, 0.5).set_ease(Tween.EASE_IN_OUT)
		_fly_tween.tween_property(panel, "size", _target.size, 0.5).set_ease(Tween.EASE_IN_OUT)
	)

## Close (idempotent): reverse the fly-in toward the source, then free.
func close() -> void:
	if not is_open() or _closing:
		return
	_closing = true
	if _fly_tween != null and is_instance_valid(_fly_tween):
		_fly_tween.kill()
	var overlay := _overlay
	var panel := _panel
	_overlay = null
	_panel = null
	_container = null
	_sub = null
	_camera = null
	_close_btn = null
	_fly_tween = null
	if _on_closed.is_valid():
		_on_closed.call()
	_on_closed = Callable()
	var back := _source_rect if _source_rect.size.x > 4.0 and _source_rect.size.y > 4.0 else _target
	var out := overlay.create_tween().set_parallel(true)
	out.tween_property(overlay, "modulate:a", 0.0, 0.25)
	out.tween_property(panel, "position", back.position, 0.25).set_ease(Tween.EASE_IN)
	out.tween_property(panel, "size", back.size, 0.25).set_ease(Tween.EASE_IN)
	out.chain().tween_callback(overlay.queue_free)

## Re-centre the card and ✕ when the backdrop resizes. The content scale
## settles shortly after launch and the window can be moved, so the card must
## follow the live rect. The initial layout resize is ignored (it must not
## preempt the fly-from-tile animation); once the fly tween exists — or has
## finished — the card snaps to the current target.
func _on_overlay_resized() -> void:
	if _overlay == null or not is_instance_valid(_overlay) or _closing:
		return
	var vp := _overlay.size
	_target = _stage_rect(vp)
	if _close_btn != null and is_instance_valid(_close_btn):
		_close_btn.position = Vector2(vp.x - 56, 12)
	if _panel == null or not is_instance_valid(_panel):
		return
	if _fly_tween == null or not is_instance_valid(_fly_tween):
		return
	_fly_tween.kill()
	_panel.position = _target.position
	_panel.size = _target.size

func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not _closing and event.is_action_pressed("ui_cancel"):
		close()

# --- 3D world ---------------------------------------------------------------

## Light, environment and camera for the model; the scene itself is fitted on
## the next frame so its world transforms have settled.
func _build_world(scene: Node) -> void:
	var world := Node3D.new()
	_sub.add_child(world)

	# Soft ambient so PBR materials read without a sky, plus key + fill light.
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.92)
	env.ambient_light_energy = 0.55
	# All ambient from our colour — the sky contribution would override it.
	env.ambient_light_sky_contribution = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, 35, 0)
	key.light_energy = 1.15
	key.shadow_enabled = true
	world.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_energy = 0.35
	world.add_child(fill)

	_camera = Camera3D.new()
	_camera.fov = CAM_FOV
	_camera.current = true
	_camera.near = 0.02
	_camera.far = 500.0
	world.add_child(_camera)

	world.add_child(scene)
	var settle := get_tree().create_timer(0.0)
	settle.timeout.connect(func() -> void:
		if is_instance_valid(scene) and is_instance_valid(_camera):
			_fit_model(scene)
	)

## Frame the model: orbit around its world AABB centre at a fitting distance.
func _fit_model(scene: Node) -> void:
	var aabb := AABB()
	var any := false
	for mi in _meshes_under(scene):
		var mesh := mi as MeshInstance3D
		var local := mesh.get_aabb()
		if local.size == Vector3.ZERO:
			continue
		var xform: Transform3D = mesh.global_transform
		for sx in [0.0, 1.0]:
			for sy in [0.0, 1.0]:
				for sz in [0.0, 1.0]:
					var p := xform * Vector3(
						local.position.x + local.size.x * float(sx),
						local.position.y + local.size.y * float(sy),
						local.position.z + local.size.z * float(sz))
					if not any:
						aabb = AABB(p, Vector3.ZERO)
						any = true
					else:
						aabb = aabb.merge(AABB(p, Vector3.ZERO))
	if not any:
		return
	_centre = aabb.position + aabb.size * 0.5
	var radius := maxf(aabb.size.length() * 0.5, 0.05)
	_fit_distance = clampf(radius / tan(deg_to_rad(CAM_FOV * 0.5)) * 1.2, 0.4, 400.0)
	_distance = _fit_distance
	_camera.near = clampf(_fit_distance * 0.01, 0.01, 1.0)
	_camera.far = _fit_distance * 10.0 + radius * 8.0 + 20.0
	_update_camera()

func _meshes_under(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_meshes_under(child))
	return out

func _load_model_scene(glb: String) -> Node:
	if glb.is_empty():
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(glb, state) != OK:
		return null
	return doc.generate_scene(state)

## The GLB/GTF to show: the path itself when it is one, else the first model
## file inside the folder (sorted, so the same folder always shows the same).
func _find_glb(path: String) -> String:
	var ext := path.get_extension().to_lower()
	if ext in GLTF_EXTS and FileAccess.file_exists(path):
		return path
	if DirAccess.dir_exists_absolute(path):
		var da := DirAccess.open(path)
		if da == null:
			return ""
		var names: Array = []
		da.list_dir_begin()
		var entry := da.get_next()
		while entry != "":
			if not da.current_is_dir():
				names.append(String(entry))
			entry = da.get_next()
		da.list_dir_end()
		names.sort()
		for n in names:
			if String(n).get_extension().to_lower() in GLTF_EXTS:
				return path.path_join(String(n))
	return ""

# --- orbit input --------------------------------------------------------------

func _on_container_resized() -> void:
	if _sub != null and is_instance_valid(_sub) and _container != null:
		_sub.size = Vector2i(int(maxf(_container.size.x, 8.0)), int(maxf(_container.size.y, 8.0)))

func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_orbit(mm.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(0.88)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.14)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touch_positions[st.index] = st.position
		else:
			_touch_positions.erase(st.index)
			_pinch_prev = 0.0
		_check_pinch()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touch_positions.size() == 1:
			_orbit(sd.relative)
			_touch_positions[sd.index] = sd.position
		elif _touch_positions.size() == 2:
			_touch_positions[sd.index] = sd.position
			_check_pinch()

func _check_pinch() -> void:
	if _touch_positions.size() != 2:
		_pinch_prev = 0.0
		return
	var pts: Array = _touch_positions.values()
	var span := (pts[0] as Vector2).distance_to(pts[1] as Vector2)
	if _pinch_prev > 1.0 and span > 1.0:
		_zoom(clampf(_pinch_prev / span, 0.9, 1.1))
	_pinch_prev = span

func _orbit(rel: Vector2) -> void:
	_auto_spin = false
	_yaw += rel.x * 0.008
	_pitch = clampf(_pitch - rel.y * 0.008, -PITCH_LIMIT, PITCH_LIMIT)
	_update_camera()

func _zoom(factor: float) -> void:
	_auto_spin = false
	_distance = clampf(_distance * factor, _fit_distance * 0.25, _fit_distance * 4.0)
	_update_camera()

func _recentre() -> void:
	_auto_spin = true
	_yaw = 0.7
	_pitch = 0.32
	_distance = _fit_distance
	_update_camera()

func _update_camera() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var dir := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw))
	_camera.position = _centre + dir * _distance
	_camera.look_at(_centre, Vector3.UP)

func _process(delta: float) -> void:
	if not is_open() or _closing or not _auto_spin or _camera == null:
		return
	_yaw += delta * SPIN_SPEED
	_update_camera()

# --- card helpers -------------------------------------------------------------

func _add_control_button(parent: Control, glyph: String, tip: String, handler: Callable) -> void:
	var b := Button.new()
	b.text = glyph
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size = Vector2(44, 36)
	b.pressed.connect(handler)
	parent.add_child(b)

## The centred stage footprint within the window: generous, but never edge-to-
## edge, so the ✕ and the dim backdrop stay visible around it.
func _stage_rect(vp: Vector2) -> Rect2:
	var w := minf(vp.x * 0.85, 980.0)
	var h := minf(vp.y * 0.78, w * 0.62)
	if h < 260.0:
		h = minf(vp.y * 0.78, 260.0)
		w = minf(vp.x * 0.85, h / 0.62)
	return Rect2((vp - Vector2(w, h)) * 0.5, Vector2(w, h))

func _tr(key: String) -> String:
	return TranslationServer.translate(key)