extends Node

# JO standalone entry point — the app's main scene (run/main_scene).
# JO is a standalone AI interface; the UI self-initializes its services
# in ai_interface.gd's _ready().

const AppPaths := preload("res://scripts/app_paths.gd")
const AdminTools := preload("res://scripts/admin_tools.gd")
const Onboarding := preload("res://scripts/onboarding.gd")
const OnboardingWizard := preload("res://scripts/onboarding_wizard.gd")
const ToolingCatalog := preload("res://scripts/tooling/tooling_catalog.gd")

var _tool_queue: Array = []

func _ready() -> void:
	# Choose the home (--home / --name) before anything reads a path; a home
	# that does not exist yet is onboarded by the first-run trigger below.
	_apply_home_args()
	# Session mode flags (--admin): runtime-only state, never persisted
	# (TOOLING.md §5). Latched before anything else can consume it.
	ToolingCatalog.read_session_mode()
	# NOTE: low_processor_usage_mode is intentionally NOT enabled — it puts the
	# engine to sleep when idle, which stalls tweens (the splash fade-in/out and
	# the intro gradient would never animate).
	# Window setup (title, launch size, centring, grow-to-fullscreen) is owned
	# by the UI (ai_interface.gd _apply_launch_window) — not here.
	#
	# Admin-tool door — every defaults/tools/<name>.md runs as --<name>
	# (optional hint: --<name> X / --<name>=X). Requests are collected BEFORE
	# anything can create the .jo home (the UI's member initialisers call
	# AppPaths.data_root(), which would defeat the first-run trigger) and run
	# as sequential modals. hello doubles as the gate: no .jo home yet => it
	# joins the queue whether asked or not. Cancelling a tool skips the rest.
	var reqs := AdminTools.startup_requests()
	if reqs.has("hello") or Onboarding.jo_home_missing():
		_tool_queue.append({"id": "hello", "arg": String(reqs.get("hello", ""))})
		reqs.erase("hello")
	for id in reqs.keys():
		_tool_queue.append({"id": String(id), "arg": String(reqs[id])})
	if _tool_queue.is_empty():
		_load_ui()
	else:
		_run_next_tool()

## Point AppPaths at a --home / --name chosen home before anything reads a path.
func _apply_home_args() -> void:
	var args: Array = []
	args.append_array(OS.get_cmdline_user_args())
	args.append_array(OS.get_cmdline_args())
	var h := AppPaths.home_from_args(args)
	if not h.is_empty():
		AppPaths.set_explicit_home(h)

func _run_next_tool() -> void:
	if _tool_queue.is_empty():
		_load_ui()
		return
	var step: Dictionary = _tool_queue.pop_front()
	var wizard := OnboardingWizard.new()
	wizard.setup(String(step.get("id", "hello")), String(step.get("arg", "")))
	wizard.completed.connect(_run_next_tool)
	wizard.cancelled.connect(_skip_remaining_tools)
	add_child(wizard)

func _skip_remaining_tools() -> void:
	_tool_queue.clear()
	_load_ui()

func _load_ui() -> void:
	var scene := load("res://scenes/ai_interface.tscn")
	if scene == null:
		push_error("failed to load ai_interface.tscn")
		return
	var ui: Control = scene.instantiate()
	add_child(ui)
	call_deferred("_start_intro")

func _start_intro() -> void:
	# Subtle gradient fade revealing the UI. The splash (image + optional
	# splash.mp3) is owned by the UI so it can respect the working agent.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([
		Color(0.04, 0.04, 0.05, 1.0),
		Color(0.04, 0.04, 0.05, 0.0),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_LINEAR
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	var overlay := TextureRect.new()
	overlay.texture = gt
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.stretch_mode = TextureRect.STRETCH_SCALE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.z_index = 200
	add_child(overlay)
	var tw := create_tween()
	tw.tween_property(overlay, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_callback(overlay.queue_free)