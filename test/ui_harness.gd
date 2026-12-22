extends Node
# Test-only UI harness — NOT part of the production app.
#
# Instantiates the same plugin UI as the standalone entry point (scenes/main.tscn)
# and runs optional screenshot / history-load automation driven by environment
# variables. This gives UI-testing a dedicated home so test hooks never have to be
# injected into scripts/main_script.gd.
#
# Run:
#   godot --path . res://test/ui_harness.tscn
#
# Environment:
#   JO_LOAD=<session-id | latest>   Activate a conversation (and show the about pane)
#                                    before shooting. "latest" picks the most recent.
#   JO_TAB=<gallery|models|jukebox|links|actions|markdown>
#                                    Select an artefact tab before shooting.
#   JO_MODEL=<path>                  Open the 3D model stage on a model folder
#                                    or .glb/.gltf file (alongside JO_TAB).
#   JO_SHOT=<milliseconds>           After this delay, save a screenshot and quit.
#   JO_SHOT_PATH=<file.png>          Screenshot output path (default: /tmp/jo_shot.png).
#
# With no environment set, it simply opens the UI for manual inspection.

func _ready() -> void:
	# Keep rendering frames enabled so harness screenshots/tweens behave like
	# the standalone app (no low_processor_usage_mode sleep).
	var win := get_window()
	if win != null:
		# JO_LAUNCH_ANIM=1 exercises the real launch path (small window +
		# grow-to-fullscreen animation) instead of forcing maximised.
		if OS.get_environment("JO_LAUNCH_ANIM").strip_edges().is_empty():
			win.mode = Window.MODE_MAXIMIZED
		else:
			win.content_scale_factor = 1.0
		win.title = "JO — UI harness"
		# Match the standalone app so harness screenshots are representative.
		if OS.get_environment("JO_LAUNCH_ANIM").strip_edges().is_empty():
			win.content_scale_factor = 2.5
	var scene := load("res://scenes/ai_interface.tscn")
	if scene == null:
		push_error("JO harness: failed to load ai_interface.tscn")
		return
	var ui: Control = scene.instantiate()
	add_child(ui)
	_setup_load_automation(ui)
	_setup_tab_automation(ui)
	_setup_shot_automation()

func _setup_load_automation(ui: Node) -> void:
	var load_target := OS.get_environment("JO_LOAD").strip_edges()
	if load_target.is_empty():
		return
	var load_timer := get_tree().create_timer(1.5)
	load_timer.timeout.connect(func() -> void:
		if load_target == "latest":
			ui.call("_activate_latest_conversation")
		else:
			# Treat JO_LOAD as a session id and activate that conversation.
			ui.call("_activate_session", load_target)
		ui.call("_select_tab", "markdown")
	)

func _setup_tab_automation(ui: Node) -> void:
	var tab := OS.get_environment("JO_TAB").strip_edges()
	var url := OS.get_environment("JO_URL").strip_edges()
	var model := OS.get_environment("JO_MODEL").strip_edges()
	if tab.is_empty() and url.is_empty() and model.is_empty():
		return
	# Runs after the load hook (if any) so JO_TAB wins over the about pane.
	var delay := 2.0 if not OS.get_environment("JO_LOAD").strip_edges().is_empty() else 0.5
	var tab_timer := get_tree().create_timer(delay)
	tab_timer.timeout.connect(func() -> void:
		if not tab.is_empty():
			ui.call("_select_tab", tab)
		if not url.is_empty():
			# Exercise the in-app browser (fetch + render) for screenshots.
			ui.call("_web_open", url)
		if not model.is_empty():
			# Exercise the 3D model stage for screenshots.
			ui.call("_open_model_stage", model, String(model).get_file(), Rect2())
	)

func _setup_shot_automation() -> void:
	var shot_ms := OS.get_environment("JO_SHOT").strip_edges()
	if shot_ms.is_empty() or not shot_ms.is_valid_float():
		return
	var out_path := OS.get_environment("JO_SHOT_PATH").strip_edges()
	if out_path.is_empty():
		out_path = "/tmp/jo_shot.png"
	var shot_timer := get_tree().create_timer(float(shot_ms) / 1000.0)
	shot_timer.timeout.connect(func() -> void:
		if OS.get_environment("JO_DUMP") != "":
			_dump_state()
		var img: Image = null
		var viewport := get_viewport()
		if viewport != null:
			img = viewport.get_texture().get_image()
		if img != null:
			var err := img.save_png(out_path)
			if err != OK:
				push_error("JO harness: could not save screenshot to %s (err %d)" % [out_path, err])
		else:
			push_warning("JO harness: no render surface for screenshot (headless?)")
		# Always quit so an automation run never hangs, even if the shot failed.
		get_tree().quit()
	)

func _dump_state() -> void:
	# JO_DUMP=1 diagnostics: print runtime state at shot time (test-only).
	var ui := get_child(0)
	if ui == null:
		print("DUMP: no ui child")
		return
	var hdr_old := ui.get_node_or_null("RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader")
	var hdr_new := ui.get_node_or_null("RootVBox/ConversationHeader")
	print("DUMP hdr_old=", hdr_old.get_parent().name if hdr_old else "gone", " hdr_new=", hdr_new.get_parent().name if hdr_new else "missing", " root_children=", ui.get_node("RootVBox").get_child_count())
	var h: Variant = ui.get("ai_handler")
	print("DUMP busy=", h.is_busy() if h else "n/a",
		" processing=", h.get("_is_processing") if h else "n/a",
		" http=", h.get("_http_in_flight") if h else "n/a",
		" agent_active=", h.get("_agent_active") if h else "n/a",
		" plain=", h.get("_agent_plain_mode") if h else "n/a",
		" queue=", ui.get("_bootstrap_queue"),
		" greeting=", ui.get("_greeting_active"),
		" about=", ui.get("_about_active"),
		" panel=", ui.get("_active_assistant_panel") != null,
		" err_strip=", ui.get("error_strip") != null and ui.get("error_strip").visible,
		" err_text=", ui.get("error_label").text if ui.get("error_label") else "?",
		" err_code=", ui.get("_last_error_code"),
		" status=", ui.get("status_label").text if ui.get("status_label") else "?",
		" plain_text=", String(h.get("_agent_plain_text")).left(80) if h else "?")
	var pc: Variant = h.get("_active_provider_cfg") if h else null
	print("DUMP cfg=", pc if pc == null else str(pc.keys()),
		" enabled=", pc.get("enabled") if pc else "?",
		" has_key=", (not String(pc.get("api_key", "")).is_empty()) if pc else "?",
		" auth=", pc.get("api_auth") if pc else "?",
		" model=", pc.get("model") if pc else "?",
		" last_req=", (not (h.get("_last_request") is Dictionary and h.get("_last_request").is_empty())) if h else "?",
		" auth_capture=", h.get("_auth_capture") != null if h else "?",
		" prompt_len=", String(h.get("_active_user_prompt")).length() if h else "?",
		" sys_prompt_len=", String(h.get("_agent_system_prompt")).length() if h else "?",
		" about_len=", String(ui.get("_stored_about")).length(),
		" md_children=", ui.get("markdown_pane").get_child_count() if ui.get("markdown_pane") else "?",
		" md_pane_vis=", ui.get("markdown_pane").visible if ui.get("markdown_pane") else "?",
		" md_pane_size=", str(ui.get("markdown_pane").size) if ui.get("markdown_pane") else "?",
		" md_text_vis=", ui.get("markdown_text").visible if ui.get("markdown_text") else "?",
		" md_text_size=", str(ui.get("markdown_text").size) if ui.get("markdown_text") else "?",
		" md_parsed=", ui.get("markdown_text").get_parsed_text().length() if ui.get("markdown_text") else "?",
		" splash_active=", ui.get("splash_intro").get("active") if ui.get("splash_intro") else "none",
		" splash_rect_valid=", (ui.get("splash_intro").get("_rect") != null) if ui.get("splash_intro") else "?",
		" msg_children=", ui.get("messages_container").get_child_count() if ui.get("messages_container") else "?",
		" conv_log=", ui.get("_conversation_log").size() if ui.get("_conversation_log") is Array else "?",
		" sel=", str(ui.get("config_manager").get_active_model_selection()) if ui.get("config_manager") else "?",
		" def_prov=", str(ui.get("config_manager").get_default_provider()) if ui.get("config_manager") else "?",
		" cfg_loaded=", (ui.get("config_manager").get("config") is Dictionary and ui.get("config_manager").get("config").has("ai_models")) if ui.get("config_manager") else "?")
