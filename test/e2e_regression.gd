extends Node

## JO end-to-end regression suite (test-only).
##
## Loads the REAL ui (scenes/ai_interface.tscn) as a child of this probe node and
## drives the flows that have silently regressed before — asserting outcomes, not
## screenshots, so a break fails loudly with a non-zero exit code.
##
## Run:
##   godot --headless --path . res://test/e2e_regression.tscn
##   godot --path .        res://test/e2e_regression.tscn   (with a display)
##
## NOTE on frame advancing: this harness must step the tree with `process_frame`
## loops (see _advance). `create_timer` alone does NOT drive tween / queue_free
## processing here, so deferred-state assertions would read stale values.
##
## Data tolerance: some checks need the real .jo content (model folders, a skill
## that declares models/audio). .jo is user/runtime data, so a bare checkout may
## lack it — those checks SKIP themselves (printed, not failed) rather than red
## herring the suite. The universal checks (resolution logic, bubble fade, error
## strip, thinking indicator) always run.
##
## Network / mic dependent flows (greeting replies, voice) are NOT asserted.

const UI_SCENE := "res://scenes/ai_interface.tscn"

var _checks := 0
var _failures := 0
var _ui: Control = null

func _ready() -> void:
	print("== JO e2e regression suite ==")
	_ui = load(UI_SCENE).instantiate()
	add_child(_ui)
	# Let _ready + the deferred init (config, skills, viewer) settle.
	await _advance(60)
	_test_model_resolution()
	await _test_skill_conditional_tabs()
	await _test_skill_change_refreshes_artifacts()
	await _test_message_bubble_fades_in()
	_test_error_strip_dismiss()
	await _test_busy_pole_shows_and_hides()
	await _test_autocomplete_floats()
	await _test_jump_to_bottom()
	await _test_composer_trays_float()
	print("== JO e2e regression suite: %d checks, %d failures ==" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

## Step the scene tree N frames. queue_free and tweens only advance on real
## frames in this harness, so every state check that depends on them must step.
func _advance(frames: int) -> void:
	for _i in frames:
		await get_tree().process_frame

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _skip(label: String) -> void:
	print("  skip ", label)

# --- helpers ---------------------------------------------------------------

func _switch_skill(skill_id: String) -> void:
	# Mirror _bootstrap_skill_change's media half (no greeting/about network).
	_ui.call("_drop_skill_media")
	_ui.call("_reset_viewer_artifacts")
	var sm = _ui.get("skills_manager")
	if sm != null:
		sm.set_active_skill(skill_id)
	_ui.call("_apply_skill_media")
	_ui.call("_setup_web_links")
	_ui.call("_refresh_viewer")
	# Step so the cleared tiles' queue_free lands before we read the grid.
	await _advance(15)

func _grid_child_count(grid_name: String) -> int:
	var g = _ui.get(grid_name)
	if g == null:
		return -1
	return g.get_child_count()

func _first_non_trains_skill() -> String:
	var sm = _ui.get("skills_manager")
	if sm == null:
		return ""
	for id in sm.get_skill_ids():
		if String(id) != "trains":
			return String(id)
	return ""

## Does the currently active skill declare a non-empty frontmatter list?
func _active_declares(field: String) -> bool:
	var front = _ui.call("_active_skill_front")
	if front is Dictionary:
		var v = (front as Dictionary).get(field, [])
		return v is Array and not (v as Array).is_empty()
	return false

# --- tests -----------------------------------------------------------------

## Frontmatter model uris must resolve under .jo/Models (they once came back
## unresolved, so every model tile read "model unavailable"). The path logic is
## universal; the on-disk checks run only when the model data is present.
func _test_model_resolution() -> void:
	# Resolution is only assertable when the model data is present — a bare CI
	# checkout has no .jo/Models (user data), and _resolve_media_uri then returns
	# the raw uri. Gate on the actual folder so a real regression still fails.
	var base := String(_ui.call("_model_base"))
	var r: String = _ui.call("_resolve_media_uri", "train_steam", "model")
	if not base.is_empty() and DirAccess.dir_exists_absolute(base.path_join("train_steam")):
		_check(r.contains("Models"), "model uri resolves under .jo/Models")
		_check(DirAccess.dir_exists_absolute(r), "resolved model folder exists on disk")
	else:
		_skip("model uri resolution (.jo/Models not in this checkout)")
	var r2: String = _ui.call("_resolve_media_uri", "wagon_freight", "model")
	if not base.is_empty() and DirAccess.dir_exists_absolute(base.path_join("wagon_freight")):
		_check(DirAccess.dir_exists_absolute(r2), "second model folder resolves")
	else:
		_skip("second model folder (.jo/Models not in this checkout)")

## Tabs appear only when the active skill has that content (About is universal).
func _test_skill_conditional_tabs() -> void:
	await _switch_skill("trains")
	if _active_declares("models"):
		_check(bool(_ui.call("_has_tab_data", "models")), "trains: Models tab present (declares models)")
	else:
		_skip("trains Models tab (skill declares no models in this checkout)")
	if _active_declares("audio"):
		_check(bool(_ui.call("_has_tab_data", "jukebox")), "trains: Jukebox tab present (declares audio)")
	else:
		_skip("trains Jukebox tab (skill declares no audio)")
	# A skill that declares no models must hide the tab.
	var other := _first_non_trains_skill()
	if other.is_empty():
		_skip("no other skill to test")
		return
	await _switch_skill(other)
	_check(not bool(_ui.call("_has_tab_data", "models")), "'%s': Models tab hidden (declares no models)" % other)

## Switching skills must clear the previous skill's artefacts (stale model tiles
## / bookmarks once survived a switch).
func _test_skill_change_refreshes_artifacts() -> void:
	await _switch_skill("trains")
	if not _active_declares("models"):
		_skip("model-grid refresh (trains declares no models in this checkout)")
		return
	var trains_models := _grid_child_count("models_grid")
	_check(trains_models > 0, "trains: model tiles built (%d)" % trains_models)
	var other := _first_non_trains_skill()
	if other.is_empty():
		_skip("no second skill to test")
		return
	await _switch_skill(other)
	var after := _grid_child_count("models_grid")
	_check(after != trains_models, "skill switch rebuilds the model grid (%d -> %d)" % [trains_models, after])

## The regression that broke chat: bubbles stuck at modulate 0 (invisible).
func _test_message_bubble_fades_in() -> void:
	var mc = _ui.get("messages_container")
	if mc == null:
		_check(false, "messages_container resolved")
		return
	var before: int = mc.get_child_count()
	_ui.call("_append_user_message", "e2e bubble check", [], false)
	# Step well past the ~0.22s fade-in tween.
	await _advance(40)
	var after: int = mc.get_child_count()
	_check(after > before, "user message added to the conversation")
	if after > before:
		var last_row = mc.get_child(after - 1)
		var panel: Control = null
		if last_row is HBoxContainer and (last_row as HBoxContainer).get_child_count() >= 2:
			panel = (last_row as HBoxContainer).get_child(1)
		var mod_a := 0.0
		if panel != null:
			mod_a = panel.modulate.a
		_check(mod_a > 0.9, "new message bubble fades in to visible (modulate %.2f)" % mod_a)

## The error strip's OK button was once unwired (errors couldn't be dismissed).
func _test_error_strip_dismiss() -> void:
	_ui.call("_show_composer_error", "e2e_test_code")
	var es = _ui.get("error_strip")
	_check(es != null and bool(es.visible), "error strip shows on failure")
	_ui.call("_hide_composer_error")
	_check(es != null and not bool(es.visible), "error strip hides on dismiss")

## The busy pole (a thin bar inside the prompt field) is now the ONLY busy cue —
## the old Thinking strip is gone. It must live inside the text area, show while
## a reply is in flight, and clear once the reply finishes.
func _test_busy_pole_shows_and_hides() -> void:
	var pole = _ui.get("busy_pole")
	var prompt = _ui.get("prompt_text_edit")
	if pole == null or prompt == null:
		_check(false, "busy_pole / prompt_text_edit resolved")
		return
	_check(pole.get_parent() == prompt, "busy pole lives inside the prompt field")
	_ui.call("_set_request_busy", true)
	await _advance(3)
	_check(bool(pole.visible), "busy pole shows while a reply is in flight")
	_ui.call("_set_request_busy", false)
	await _advance(3)
	_check(not bool(pole.visible), "busy pole clears when the reply finishes")
	# Positioning sanity: the pole and the (now idle/empty → visible) attach
	# icons must sit inside the prompt field's bounds, not adrift.
	var prompt_rect: Rect2 = prompt.get_global_rect()
	var pole_rect: Rect2 = pole.get_global_rect()
	_check(prompt_rect.has_point(pole_rect.position + pole_rect.size / 2.0),
		"busy pole sits inside the prompt field")
	var img_btn = _ui.get("attach_image_button")
	if img_btn != null:
		# Guard the DOCK, not a bounding-box coincidence: the icon must be a child
		# of the prompt field, hugging its right edge and vertically centred. (The
		# old "icon centre lies inside the field" check was flaky — a headless pane
		# can be squeezed narrower than the 44px icon by the viewer, which has
		# nothing to do with the dock itself.)
		_check(img_btn.get_parent() == prompt, "attach icon is docked inside the prompt field")
		var img_rect: Rect2 = img_btn.get_global_rect()
		_check(absf(img_rect.end.x - (prompt_rect.end.x - 8.0)) < 1.5,
			"attach icon hugs the prompt's right edge")
		_check(absf((img_rect.position.y + img_rect.size.y / 2.0)
			- (prompt_rect.position.y + prompt_rect.size.y / 2.0)) < 1.5,
			"attach icon is vertically centred in the prompt")

## The @ / autocomplete popup must float above the composer (reparented to the
## scene root) so showing it never reflows the composer or the message list.
func _test_autocomplete_floats() -> void:
	var ac = _ui.get("autocomplete_panel")
	if ac == null:
		_check(false, "autocomplete_panel resolved")
		return
	_check(ac.get_parent() == _ui, "autocomplete floats on the scene root (out of the composer flow)")
	var composer = _ui.get("composer_panel")
	if composer == null:
		_check(false, "composer_panel resolved")
		return
	var before_rect: Rect2 = composer.get_global_rect()
	_ui.set("_autocomplete_items", [
		{"category": "trains", "title": "Test item", "description": "a suggestion", "insert": "@test"},
		{"category": "trains", "title": "Second", "description": "another", "insert": "@second"}
	])
	_ui.call("_render_autocomplete_items")
	await _advance(3)
	_check(bool(ac.visible), "autocomplete shows with items")
	var after_rect: Rect2 = composer.get_global_rect()
	_check(after_rect == before_rect, "showing the autocomplete does not shift the composer")
	var ac_rect: Rect2 = ac.get_global_rect()
	_check(ac_rect.end.y <= before_rect.position.y + 1.0,
		"autocomplete floats above the composer (bottom %.0f <= composer top %.0f)" % [ac_rect.end.y, before_rect.position.y])
	_ui.call("_hide_autocomplete")

## The floating jump-to-bottom button lives on the scene root (never inside a
## layout, so it cannot reflow the panes) and its visibility tracks the scroll
## position: hidden at the bottom, shown once the chat is scrolled up.
func _test_jump_to_bottom() -> void:
	var btn = _ui.get("_jump_button")
	_check(btn != null, "jump-to-bottom button created")
	if btn == null:
		return
	_check(btn.get_parent() == _ui, "jump-to-bottom floats on the scene root")
	_ui.call("_update_jump_button")
	await _advance(3)
	var at_bottom: bool = bool(_ui.call("_is_scrolled_to_bottom"))
	_check(bool(btn.visible) == (not at_bottom),
		"jump-to-bottom visibility tracks scroll position (at_bottom=%s)" % at_bottom)

## The attachment tray + error strip float above the composer (scene-root
## overlays stacked over the autocomplete) so showing them never grows the
## composer or reflows the panes — the composer height stays fixed.
func _test_composer_trays_float() -> void:
	var composer = _ui.get("composer_panel")
	var att = _ui.get("attachments_panel")
	var es = _ui.get("error_strip")
	_check(att != null and att.get_parent() == _ui, "attachment tray floats on the scene root")
	_check(es != null and es.get_parent() == _ui, "error strip floats on the scene root")
	if composer == null or att == null or es == null:
		return

	# --- attachment tray: a chip shows, the composer does not move ---
	var before: Rect2 = composer.get_global_rect()
	var pending = _ui.get("_pending_attachments")
	pending.append({"kind": "file", "name": "e2e.txt", "path": "res://e2e.txt"})
	_ui.call("_refresh_attachments_ui")
	await _advance(3)
	_check(bool(att.visible), "attachment tray shows with a chip")
	_check(composer.get_global_rect() == before, "showing attachments does not shift the composer")
	var att_rect: Rect2 = att.get_global_rect()
	_check(att_rect.end.y <= before.position.y + 1.0,
		"attachment tray floats above the composer (bottom %.0f <= top %.0f)" % [att_rect.end.y, before.position.y])
	pending.clear()
	_ui.call("_refresh_attachments_ui")
	await _advance(2)

	# --- error strip: shows above the composer, composer does not move ---
	var before2: Rect2 = composer.get_global_rect()
	_ui.call("_show_composer_error", "e2e_test_code")
	await _advance(3)
	_check(bool(es.visible), "error strip shows")
	_check(composer.get_global_rect() == before2, "showing the error strip does not shift the composer")
	var es_rect: Rect2 = es.get_global_rect()
	_check(es_rect.end.y <= before2.position.y + 1.0,
		"error strip floats above the composer (bottom %.0f <= top %.0f)" % [es_rect.end.y, before2.position.y])
	_ui.call("_hide_composer_error")
	await _advance(2)