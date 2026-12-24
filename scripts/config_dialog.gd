extends Window

# Configuration dialog for providers and assistant settings.

signal configuration_saved
signal skill_installed(skill_id: String)
signal check_updates_requested()

const COLOR_BG := Color(0.05, 0.05, 0.06, 1.0)
const COLOR_PANEL := Color(0.08, 0.08, 0.09, 1.0)
const COLOR_PANEL_INNER := Color(0.07, 0.07, 0.08, 1.0)
const COLOR_BORDER := Color(0.16, 0.16, 0.19, 1.0)
const COLOR_TEXT := Color(0.88, 0.88, 0.9, 1.0)
const COLOR_MUTED := Color(0.58, 0.58, 0.62, 1.0)
const COLOR_PRIMARY := Color(0.28, 0.45, 0.95, 1.0)
const COLOR_PRIMARY_HOVER := Color(0.34, 0.52, 1.0, 1.0)
const COLOR_BUTTON := Color(0.12, 0.12, 0.14, 1.0)
const COLOR_BUTTON_HOVER := Color(0.16, 0.16, 0.19, 1.0)
const COLOR_INPUT := Color(0.06, 0.06, 0.07, 1.0)

# Organism-level widget factories (shared form-row layout + field labels).
const Organisms := preload("res://scripts/ui_organisms.gd")

var config_manager: RefCounted = null
var model_catalog: RefCounted = null
var locale_manager: RefCounted = null
var skills_manager: RefCounted = null
var skills_catalog: RefCounted = null
var project_index: RefCounted = null
var provider_sections: Dictionary = {}
var _skills_list_vbox: VBoxContainer = null
var _skills_installed_vbox: VBoxContainer = null
var _skills_status_label: Label = null
var _skills_search_edit: LineEdit = null
var _skills_search_button: Button = null
var _remote_skill_results: Array = []
var _index_status_label: Label = null
var _index_progress_bar: ProgressBar = null
var _index_sync_button: Button = null
var _index_delete_button: Button = null
var _index_section_grid: GridContainer = null
var _update_status_label: Label = null

func setup(
	config_mgr: RefCounted,
	catalog: RefCounted = null,
	locale_mgr: RefCounted = null,
	skills_mgr: RefCounted = null,
	index_svc: RefCounted = null
) -> void:
	config_manager = config_mgr
	model_catalog = catalog
	locale_manager = locale_mgr
	skills_manager = skills_mgr
	project_index = index_svc
	if project_index:
		if not project_index.sync_started.is_connected(_on_index_sync_started):
			project_index.sync_started.connect(_on_index_sync_started)
		if not project_index.sync_progress.is_connected(_on_index_sync_progress):
			project_index.sync_progress.connect(_on_index_sync_progress)
		if not project_index.sync_finished.is_connected(_on_index_sync_finished):
			project_index.sync_finished.connect(_on_index_sync_finished)
		if not project_index.index_deleted.is_connected(_on_index_deleted):
			project_index.index_deleted.connect(_on_index_deleted)
	if skills_catalog == null:
		skills_catalog = preload("res://scripts/skills_catalog_client.gd").new()
		skills_catalog.setup(self)
		skills_catalog.search_completed.connect(_on_skills_search_completed)
		skills_catalog.search_failed.connect(_on_skills_search_failed)
		skills_catalog.download_completed.connect(_on_skill_download_completed)
		skills_catalog.download_failed.connect(_on_skill_download_failed)
	title = _tr("config.title")
	min_size = Vector2i(800, 720)
	size = Vector2i(900, 820)
	unresizable = false
	close_requested.connect(hide)
	# UI is built lazily on first open (open_dialog) — avoids the 4.7 editor layout bug at startup

func _build_ui() -> void:
	for child in get_children():
		if child is HTTPRequest:
			continue
		child.queue_free()
	provider_sections.clear()
	
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 12)
	root.add_theme_constant_override("margin_right", 12)
	root.add_theme_constant_override("margin_top", 12)
	root.add_theme_constant_override("margin_bottom", 12)
	add_child(root)
	
	# Single dark backdrop instead of nested panel backgrounds.
	# Parented to the Window (not the margin) so it covers the whole dialog.
	var backdrop := ColorRect.new()
	backdrop.color = COLOR_BG
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.z_index = -1
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	
	var shell := VBoxContainer.new()
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_theme_constant_override("separation", 12)
	root.add_child(shell)
	
	shell.add_child(_make_header())
	
	var tabs := TabContainer.new()
	tabs.name = "ConfigTabs"
	tabs.clip_contents = true
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(tabs)
	
	var general_scroll := _make_scroll_tab()
	var general_content: VBoxContainer = general_scroll.get_child(0) as VBoxContainer
	# Simple, user-facing settings only by default (tab label is the title).
	var sections := _make_settings_section()
	general_content.add_child(sections[0])
	tabs.add_child(general_scroll)
	tabs.set_tab_title(general_scroll.get_index(), _tr("config.general"))
	
	tabs.add_child(_make_messages_tab())
	tabs.set_tab_title(tabs.get_tab_count() - 1, _tr("config.messages"))
	
	tabs.add_child(_make_splash_tab())
	tabs.set_tab_title(tabs.get_tab_count() - 1, _tr("config.splash"))
	
	tabs.add_child(_make_voice_tab())
	tabs.set_tab_title(tabs.get_tab_count() - 1, _tr("config.voice"))
	
	tabs.add_child(_make_providers_tab())
	tabs.set_tab_title(tabs.get_tab_count() - 1, _tr("config.providers"))
	
	# Technical settings live in their own tab, hidden until advanced is on.
	var tech_scroll := _make_scroll_tab()
	var tech_content: VBoxContainer = tech_scroll.get_child(0) as VBoxContainer
	tech_content.add_child(sections[1])
	tabs.add_child(tech_scroll)
	tabs.set_tab_title(tech_scroll.get_index(), _tr("config.technical"))
	_adv_indices.append(tabs.get_tab_count() - 1)
	
	tabs.add_child(_make_skills_tab())
	tabs.set_tab_title(tabs.get_tab_count() - 1, _tr("config.skills"))
	_adv_indices.append(tabs.get_tab_count() - 1)
	
	tabs.add_child(_make_indexing_tab())
	tabs.set_tab_title(tabs.get_tab_count() - 1, _tr("config.indexing"))
	_adv_indices.append(tabs.get_tab_count() - 1)
	
	_config_tabs = tabs
	_set_advanced_tabs(false)
	
	var footer := _make_footer()
	footer.size_flags_vertical = Control.SIZE_SHRINK_END
	shell.add_child(footer)
	call_deferred("_finalize_scroll_tabs", tabs)

func _make_scroll_tab() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# RESERVE avoids the 4.7 layout feedback loop (gutter oscillation) in hidden windows
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	# Don't let inner content height become the window min height.
	scroll.custom_minimum_size = Vector2(0, 240)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	scroll.resized.connect(_sync_scroll_content_width.bind(scroll, content))
	return scroll

func _sync_scroll_content_width(scroll: ScrollContainer, content: Control) -> void:
	if scroll == null or content == null:
		return
	var inner_w: int = maxi(scroll.size.x - 16, 320)
	if content.custom_minimum_size.x != inner_w:
		content.custom_minimum_size.x = inner_w

func _finalize_scroll_tabs(tabs: TabContainer) -> void:
	for child in tabs.get_children():
		if child is ScrollContainer:
			_sync_scroll_content_width(child as ScrollContainer, (child as ScrollContainer).get_child(0) as Control)

func _make_header() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _make_flat_style(10))
	
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	
	var title := Label.new()
	title.text = _tr("config.title")
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(title)
	
	var subtitle := Label.new()
	subtitle.text = _tr("config.subtitle")
	subtitle.add_theme_font_size_override("font_size", 12)
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	box.add_child(subtitle)
	
	# Advanced settings stay hidden until this is checked (decluttered
	# default view for novice users).
	var advanced_toggle := CheckBox.new()
	advanced_toggle.name = "AdvancedToggle"
	advanced_toggle.text = _tr("config.advanced")
	_style_checkbox(advanced_toggle)
	advanced_toggle.toggled.connect(_set_advanced_tabs.bind())
	box.add_child(advanced_toggle)
	
	return panel

# Flat, background-less panel style: keeps padding without visual nesting.
func _make_flat_style(margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb

func _make_section_header(title_text: String, subtitle_text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(title)
	
	var subtitle := Label.new()
	subtitle.text = subtitle_text
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	box.add_child(subtitle)
	
	return box

func _make_settings_section() -> Array:
	# Simple, user-facing settings (General tab, visible by default).
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	panel.add_child(grid)
	
	var ui_language := OptionButton.new()
	ui_language.name = "UiLanguage"
	var language_options: Array = [
		["auto", "config.lang_auto"],
		["en", "config.lang_en"]
	]
	var current_language: String = String(config_manager.get_setting("ui_language", "auto"))
	for language_option in language_options:
		ui_language.add_item(_tr(String(language_option[1])))
		ui_language.set_item_metadata(ui_language.item_count - 1, String(language_option[0]))
		if String(language_option[0]) == current_language:
			ui_language.select(ui_language.item_count - 1)
	_style_option_button(ui_language)
	Organisms.form_row(grid, _make_field_label(_tr("config.ui_language")), ui_language)

	var request_timeout := SpinBox.new()
	request_timeout.name = "RequestTimeout"
	request_timeout.min_value = 1.0
	request_timeout.max_value = 60.0
	request_timeout.step = 0.5
	request_timeout.value = float(config_manager.get_setting("request_timeout", 5.0))
	request_timeout.custom_minimum_size = Vector2(120, 28)
	_style_spin_box(request_timeout)
	Organisms.form_row(grid, _make_field_label(_tr("config.request_timeout")), request_timeout)

	var theme_kind := OptionButton.new()
	theme_kind.name = "ThemeKind"
	theme_kind.add_item(_tr("config.theme_dark"), 0)
	theme_kind.add_item(_tr("config.theme_light"), 1)
	theme_kind.selected = 1 if String(config_manager.get_setting("theme", "dark")) == "light" else 0
	_style_option_button(theme_kind)
	Organisms.form_row(grid, _make_field_label(_tr("config.theme")), theme_kind)
	var palette_kind := OptionButton.new()
	palette_kind.name = "PaletteKind"
	var themes_dict: Dictionary = {}
	if config_manager.config is Dictionary:
		themes_dict = config_manager.config.get("themes", {})
	var pal_keys: Array = []
	for k in themes_dict.keys():
		if String(k) in ["dark", "light"]:
			continue
		pal_keys.append(String(k))
	pal_keys.sort()
	for k in pal_keys:
		palette_kind.add_item(String(k).replace("_", " ").capitalize())
		palette_kind.set_item_metadata(palette_kind.item_count - 1, k)
	var cur_pal := String(config_manager.get_setting("palette", "night_time"))
	for i in palette_kind.item_count:
		if String(palette_kind.get_item_metadata(i)) == cur_pal:
			palette_kind.select(i)
			break
	_style_option_button(palette_kind)
	Organisms.form_row(grid, _make_field_label(_tr("config.palette")), palette_kind)

	# Backdrops — a soft animated image behind the app (appearance).
	Organisms.form_row(grid, _make_field_label(_tr("config.backdrops")), _make_checkbox_cell(
		"Backdrops",
		bool(config_manager.get_setting("backdrops", true)),
		_tr("config.backdrops_hint")
	))
	var bd_ref := "./Pictures"
	var bd_folders: Variant = config_manager.get_setting("folders", {})
	if bd_folders is Dictionary:
		bd_ref = String((bd_folders as Dictionary).get("backdrops", "./Pictures"))
	var bd_row := HBoxContainer.new()
	bd_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bd_row.add_theme_constant_override("separation", 6)
	var bd_edit := LineEdit.new()
	bd_edit.name = "BackdropsFolder"
	bd_edit.text = bd_ref
	bd_edit.placeholder_text = _tr("config.backdrops_folder_hint")
	bd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(bd_edit)
	bd_row.add_child(bd_edit)
	var bd_browse := Button.new()
	bd_browse.text = _tr("config.browse")
	bd_browse.pressed.connect(func() -> void:
		_browse_folder(bd_edit, _tr("config.backdrops_folder"))
	)
	bd_row.add_child(bd_browse)
	Organisms.form_row(grid, _make_field_label(_tr("config.backdrops_folder")), bd_row)
	var bd_anim := OptionButton.new()
	bd_anim.name = "BackdropAnimation"
	var anim_options: Array = [
		["auto", "config.anim_auto"],
		["ken_burns", "config.anim_ken_burns"],
		["drift", "config.anim_drift"],
		["still", "config.anim_still"]
	]
	var cur_anim := String(config_manager.get_setting("backdrop_animation", "auto"))
	for anim_option in anim_options:
		bd_anim.add_item(_tr(String(anim_option[1])))
		bd_anim.set_item_metadata(bd_anim.item_count - 1, String(anim_option[0]))
		if String(anim_option[0]) == cur_anim:
			bd_anim.select(bd_anim.item_count - 1)
	_style_option_button(bd_anim)
	Organisms.form_row(grid, _make_field_label(_tr("config.backdrop_animation")), bd_anim)

	# Keyboard: which keyboard JO types with — the device's, or JO's own
	# kid-friendly on-screen one (chosen here; see on_screen_keyboard.gd).
	var keyboard_kind := OptionButton.new()
	keyboard_kind.name = "Keyboard"
	var keyboard_options: Array = [
		["device", "config.kb_device"],
		["onscreen", "config.kb_onscreen"]
	]
	var cur_keyboard := String(config_manager.get_setting("keyboard", "device"))
	for keyboard_option in keyboard_options:
		keyboard_kind.add_item(_tr(String(keyboard_option[1])))
		keyboard_kind.set_item_metadata(keyboard_kind.item_count - 1, String(keyboard_option[0]))
		if String(keyboard_option[0]) == cur_keyboard:
			keyboard_kind.select(keyboard_kind.item_count - 1)
	_style_option_button(keyboard_kind)
	Organisms.form_row(grid, _make_field_label(_tr("config.keyboard")), keyboard_kind)

	# Manual update check: the automatic check stays quiet on failure, so give
	# the operator a way to ask explicitly and see the answer right here.
	var update_box := HBoxContainer.new()
	update_box.add_theme_constant_override("separation", 10)
	var check_updates_button := Button.new()
	check_updates_button.text = _tr("config.check_updates")
	check_updates_button.pressed.connect(func() -> void:
		if _update_status_label != null:
			_update_status_label.text = _tr("update.checking")
		check_updates_requested.emit())
	update_box.add_child(check_updates_button)
	_update_status_label = Label.new()
	_update_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_status_label.add_theme_font_size_override("font_size", 12)
	_update_status_label.add_theme_color_override("font_color", Color(0.65, 0.65, 0.68, 1.0))
	update_box.add_child(_update_status_label)
	Organisms.form_row(grid, _make_field_label(_tr("config.updates")), update_box)
	
	# Technical settings (Technical tab, hidden behind the advanced toggle).
	var simple_grid := grid
	var tech_panel := PanelContainer.new()
	tech_panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	var tech_grid := GridContainer.new()
	tech_grid.columns = 2
	tech_grid.add_theme_constant_override("h_separation", 12)
	tech_grid.add_theme_constant_override("v_separation", 10)
	tech_panel.add_child(tech_grid)
	grid = tech_grid
	
	var context_depth := SpinBox.new()
	context_depth.name = "ContextDepth"
	context_depth.min_value = 0
	context_depth.max_value = 200
	context_depth.step = 1
	var cur_depth := int(config_manager.get_setting("context_depth", 16))
	context_depth.value = float(cur_depth if cur_depth >= 0 else 16)
	context_depth.custom_minimum_size = Vector2(120, 28)
	context_depth.tooltip_text = _tr("config.context_depth_tooltip")
	_style_spin_box(context_depth)
	Organisms.form_row(grid, _make_field_label(_tr("config.context_depth")), context_depth)

	var temperature := SpinBox.new()
	temperature.name = "Temperature"
	temperature.min_value = 0.0
	temperature.max_value = 2.0
	temperature.step = 0.1
	temperature.value = float(config_manager.get_setting("temperature", 0.7))
	temperature.custom_minimum_size = Vector2(120, 28)
	_style_spin_box(temperature)
	Organisms.form_row(grid, _make_field_label(_tr("config.temperature")), temperature)

	var max_tokens := SpinBox.new()
	max_tokens.name = "MaxTokens"
	max_tokens.min_value = 256
	max_tokens.max_value = 32768
	max_tokens.step = 256
	max_tokens.value = float(config_manager.get_setting("max_tokens", 4096))
	max_tokens.custom_minimum_size = Vector2(120, 28)
	_style_spin_box(max_tokens)
	Organisms.form_row(grid, _make_field_label(_tr("config.max_tokens")), max_tokens)

	Organisms.form_row(grid, _make_field_label(_tr("config.enable_native_tools")), _make_checkbox_cell(
		"EnableNativeToolCalling",
		bool(config_manager.get_setting("enable_native_tool_calling", true)),
		_tr("config.enable_native_tools_hint")
	))

	var agent_steps := SpinBox.new()
	agent_steps.name = "AgentMaxSteps"
	agent_steps.min_value = 1
	agent_steps.max_value = 64
	agent_steps.step = 1
	agent_steps.value = float(config_manager.get_setting("agent_max_steps", 24))
	agent_steps.custom_minimum_size = Vector2(120, 28)
	_style_spin_box(agent_steps)
	Organisms.form_row(grid, _make_field_label(_tr("config.AI_max_steps")), agent_steps)
	
	var web_search_hint := Label.new()
	web_search_hint.text = _tr("config.web_search_hint")
	web_search_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	web_search_hint.add_theme_font_size_override("font_size", 11)
	web_search_hint.add_theme_color_override("font_color", COLOR_MUTED)
	Organisms.form_row(grid, _make_field_label(_tr("config.web_search")), web_search_hint)
	Organisms.form_row(grid, _make_field_label(_tr("config.enable_web_search")), _make_checkbox_cell(
		"EnableWebSearch",
		bool(config_manager.get_setting("enable_web_search", true)),
		_tr("config.enable_web_search_hint")
	))
	var web_provider := OptionButton.new()
	web_provider.name = "WebSearchProvider"
	web_provider.add_item("Serper (serper.dev)")
	web_provider.set_item_metadata(web_provider.item_count - 1, "serper")
	web_provider.add_item("Brave Search")
	web_provider.set_item_metadata(web_provider.item_count - 1, "brave")
	var current_web_provider: String = String(config_manager.get_setting("web_search_provider", "serper"))
	for i in web_provider.item_count:
		if String(web_provider.get_item_metadata(i)) == current_web_provider:
			web_provider.select(i)
			break
	_style_option_button(web_provider)
	Organisms.form_row(grid, _make_field_label(_tr("config.web_search_provider")), web_provider)
	var serper_key := _make_web_search_key_edit("serper", "SerperApiKey")
	Organisms.form_row(grid, _make_field_label(_tr("config.serper_api_key")), serper_key)
	var brave_key := _make_web_search_key_edit("brave", "BraveApiKey")
	Organisms.form_row(grid, _make_field_label(_tr("config.brave_api_key")), brave_key)
	
	provider_sections["_settings"] = simple_grid
	provider_sections["_settings_tech"] = tech_grid
	return [panel, tech_panel]

# Advanced-only tabs (Skills, Indexing, Technical) hidden by default.
var _config_tabs: TabContainer = null
var _adv_indices: Array = []

func _set_advanced_tabs(on: bool) -> void:
	if _config_tabs == null:
		return
	for idx in _adv_indices:
		_config_tabs.set_tab_hidden(int(idx), not on)

# Model providers as a collapsed section: enabled providers on top, disabled
# ones greyed out underneath a faint dotted line. Collapsed by default.
# --- Providers tab ----------------------------------------------------------
# The active provider sits on top, fully expanded. Enabled alternatives are
# accordion rows (the ▸ reveals their configuration). Disabled providers are
# just a title + checkbox underneath. Every field is a label+input composite
# with the same padding / design as the rest of the settings.

## Real provider ids: entries under config.providers that have provider shape
## (strays like a nested "prompts" key are skipped), plus the schema ids.
func _list_provider_ids() -> Array:
	var ids: Array = []
	var providers: Variant = config_manager.config.get("providers", {}) if config_manager != null else {}
	if providers is Dictionary:
		for key in providers.keys():
			var v: Variant = providers.get(key)
			if v is Dictionary and (v.has("enabled") or v.has("api_endpoint") or v.has("model")):
				ids.append(String(key))
	if config_manager != null:
		for pid in config_manager.PROVIDER_IDS:
			if not ids.has(pid):
				ids.append(pid)
		for pid in config_manager.get_enabled_providers():
			if not ids.has(String(pid)):
				ids.append(String(pid))
	return ids

func _active_provider_id() -> String:
	if config_manager == null:
		return ""
	var sel: Dictionary = config_manager.get_active_model_selection()
	var pid := String(sel.get("provider_id", ""))
	if pid.is_empty():
		pid = String(config_manager.get_setting("active_provider", ""))
	return pid

func _make_providers_tab() -> Control:
	var scroll := _make_scroll_tab()
	var content: VBoxContainer = scroll.get_child(0) as VBoxContainer
	content.add_theme_constant_override("separation", 12)
	var ids := _list_provider_ids()
	var active_id := _active_provider_id()
	var enabled: Array = config_manager.get_enabled_providers() if config_manager != null else []
	# Top section: the active provider (expanded) + enabled alternatives (accordion).
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var placed_active := false
	for pid in ids:
		if pid == active_id:
			top.add_child(_make_provider_card(pid, true))
			placed_active = true
	if not placed_active and not active_id.is_empty() and not ids.has(active_id):
		top.add_child(_make_provider_card(active_id, true))
	for pid in ids:
		if pid == active_id or not enabled.has(pid):
			continue
		top.add_child(_make_provider_card(pid, false))
	content.add_child(top)
	# Underneath: disabled providers — title + checkbox only.
	var disabled := []
	for pid in ids:
		if pid != active_id and not enabled.has(pid):
			disabled.append(pid)
	if not disabled.is_empty():
		var dotted := preload("res://scripts/dotted_line.gd").new()
		dotted.custom_minimum_size = Vector2(0, 3)
		dotted.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dotted.line_color = Color(1, 1, 1, 0.14)
		content.add_child(dotted)
		var dis_box := VBoxContainer.new()
		dis_box.add_theme_constant_override("separation", 6)
		for pid in disabled:
			dis_box.add_child(_make_provider_disabled_row(pid))
		content.add_child(dis_box)
	return scroll

## A provider card: header (title + state badge, optional ▸ accordion toggle)
## over the composite configuration fields. `expanded` shows the fields inline
## (the active provider); otherwise they fold behind the toggle.
func _make_provider_card(provider_id: String, expanded: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_flat_style(10))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	box.add_child(header)
	var title := Label.new()
	title.text = config_manager.get_provider_label(provider_id)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", COLOR_TEXT)
	header.add_child(title)
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id)
	var is_enabled := bool(provider_cfg.get("enabled", false))
	var badge := Label.new()
	badge.text = _tr("config.enabled") if is_enabled else _tr("config.disabled")
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", Color(0.45, 0.85, 0.55, 1.0) if is_enabled else COLOR_MUTED)
	header.add_child(badge)
	var grid := _make_provider_config_grid(provider_id)
	if expanded:
		box.add_child(grid)
	else:
		var toggle := Button.new()
		toggle.flat = true
		toggle.text = "▸"
		toggle.custom_minimum_size = Vector2(26, 26)
		toggle.tooltip_text = _tr("config.configure")
		toggle.add_theme_font_size_override("font_size", 13)
		header.add_child(toggle)
		grid.visible = false
		box.add_child(grid)
		toggle.toggled.connect(func(on: bool) -> void:
			grid.visible = on
			toggle.text = "▾" if on else "▸"
		)
	return panel

## The composite configuration fields for one provider — label + input pairs in
## the same 2-column rhythm as the rest of the settings. Stored in
## provider_sections so the save pass can read them by name.
func _make_provider_config_grid(provider_id: String) -> GridContainer:
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	var enabled := CheckBox.new()
	enabled.name = "Enabled"
	enabled.button_pressed = bool(provider_cfg.get("enabled", false))
	enabled.text = _tr("config.use_provider")
	_style_checkbox(enabled)
	Organisms.form_row(grid, _make_field_label(_tr("config.enabled")), enabled)
	var endpoint := LineEdit.new()
	endpoint.name = "Endpoint"
	endpoint.text = String(provider_cfg.get("api_endpoint", ""))
	endpoint.placeholder_text = _tr("config.endpoint_placeholder")
	endpoint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	endpoint.custom_minimum_size = Vector2(260, 28)
	_style_line_edit(endpoint)
	Organisms.form_row(grid, _make_field_label(_tr("config.endpoint")), endpoint, {"min_height": 28.0})
	var model_row := HBoxContainer.new()
	model_row.add_theme_constant_override("separation", 6)
	var model_option := OptionButton.new()
	model_option.name = "ModelOption"
	model_option.custom_minimum_size = Vector2(220, 28)
	model_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_option_button(model_option)
	_populate_provider_models(provider_id, model_option, String(provider_cfg.get("model", "")))
	var refresh := Button.new()
	refresh.text = "↻"
	refresh.custom_minimum_size = Vector2(32, 28)
	_style_button(refresh, false)
	refresh.pressed.connect(func() -> void:
		_refresh_provider_models(provider_id, model_option)
	)
	model_row.add_child(model_option)
	model_row.add_child(refresh)
	Organisms.form_row(grid, _make_field_label(_tr("config.default_model")), model_row)
	provider_sections[provider_id] = grid
	return grid

## A disabled provider, reduced to its title + an enable checkbox (no fields
## until it is enabled and folded into the top section).
func _make_provider_disabled_row(provider_id: String) -> HBoxContainer:
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = config_manager.get_provider_label(provider_id)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", COLOR_MUTED)
	row.add_child(title)
	var enabled := CheckBox.new()
	enabled.name = "Enabled"
	enabled.button_pressed = bool(provider_cfg.get("enabled", false))
	_style_checkbox(enabled)
	row.add_child(enabled)
	provider_sections[provider_id] = row
	return row

# Setting controls live in two grids (simple / technical); look them up by
# name across both so save logic stays grid-agnostic.
func _find_setting(node_name: String) -> Node:
	for key in ["_settings", "_settings_tech", "_settings_messages"]:
		var g: GridContainer = provider_sections.get(key)
		if g == null:
			continue
		var n := g.get_node_or_null(node_name)
		if n != null:
			return n
	return null

func _checkbox(node_name: String) -> CheckBox:
	return _find_setting(node_name) as CheckBox

func _has_setting(node_name: String) -> bool:
	return _find_setting(node_name) != null


# Messages tab: user message alignment + name/bubble toggles.
func _make_splash_tab() -> Control:
	var scroll := _make_scroll_tab()
	var content: VBoxContainer = scroll.get_child(0) as VBoxContainer
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	content.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	panel.add_child(grid)
	var img_row := HBoxContainer.new()
	img_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	img_row.add_theme_constant_override("separation", 6)
	var img_edit := LineEdit.new()
	img_edit.name = "SplashImage"
	img_edit.text = String(config_manager.get_setting("splash_image", ""))
	img_edit.placeholder_text = _tr("config.splash_image_hint")
	img_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(img_edit)
	img_row.add_child(img_edit)
	var img_browse := Button.new()
	img_browse.text = _tr("config.browse")
	img_browse.pressed.connect(func() -> void:
		_browse_file(img_edit, "*.png, *.jpg, *.jpeg, *.webp, *.gif", _tr("config.splash_image"))
	)
	img_row.add_child(img_browse)
	Organisms.form_row(grid, _make_field_label(_tr("config.splash_image")), img_row)
	var audio_row := HBoxContainer.new()
	audio_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_row.add_theme_constant_override("separation", 6)
	var audio_edit := LineEdit.new()
	audio_edit.name = "SplashAudio"
	audio_edit.text = String(config_manager.get_setting("splash_audio", ""))
	audio_edit.placeholder_text = _tr("config.splash_audio_hint")
	audio_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(audio_edit)
	audio_row.add_child(audio_edit)
	var audio_browse := Button.new()
	audio_browse.text = _tr("config.browse")
	audio_browse.pressed.connect(func() -> void:
		_browse_file(audio_edit, "*.mp3, *.ogg, *.wav", _tr("config.splash_audio"))
	)
	audio_row.add_child(audio_browse)
	Organisms.form_row(grid, _make_field_label(_tr("config.splash_audio")), audio_row)
	Organisms.form_row(grid, _make_field_label(_tr("config.splash_mute")), _make_checkbox_cell(
		"SplashMute",
		bool(config_manager.get_setting("splash_mute", false)),
		_tr("config.splash_mute_hint")
	))
	return scroll

# --- Voice tab: microphone, wake word, detection, transcription -------------

var _mic_test_capture: AudioEffectCapture = null
var _mic_test_bus := -1
var _mic_test_timer: Timer = null
var _mic_test_bar: ProgressBar = null
var _mic_test_player: AudioStreamPlayer = null

func _make_voice_tab() -> Control:
	var scroll := _make_scroll_tab()
	var content: VBoxContainer = scroll.get_child(0) as VBoxContainer
	# Permission note — JO only listens while you ask it to.
	var perm := PanelContainer.new()
	perm.add_theme_stylebox_override("panel", _make_flat_style(8))
	content.add_child(perm)
	var perm_label := Label.new()
	perm_label.text = _tr("config.voice_permission_hint")
	perm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perm_label.add_theme_color_override("font_color", Color(0.7, 0.74, 0.82, 1.0))
	perm.add_child(perm_label)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	content.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	panel.add_child(grid)
	# Microphone device + test.
	var dev_row := HBoxContainer.new()
	dev_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev_row.add_theme_constant_override("separation", 6)
	var dev_opt := OptionButton.new()
	dev_opt.name = "VoiceMicDevice"
	dev_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var devices := AudioServer.get_input_device_list()
	if devices.is_empty():
		dev_opt.add_item(_tr("oops.voice_no_device"))
		dev_opt.disabled = true
	else:
		for d in devices:
			dev_opt.add_item(String(d))
	dev_row.add_child(dev_opt)
	var test_btn := Button.new()
	test_btn.name = "VoiceMicTest"
	test_btn.text = _tr("config.voice_mic_test")
	test_btn.toggle_mode = true
	test_btn.toggled.connect(_on_mic_test_toggled)
	dev_row.add_child(test_btn)
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_mic_device")), dev_row)
	# Level meter (the mic test's feedback).
	var meter := ProgressBar.new()
	meter.name = "VoiceMicLevel"
	meter.min_value = 0.0
	meter.max_value = 1.0
	meter.show_percentage = false
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.custom_minimum_size = Vector2(0, 10)
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_mic_level")), meter)
	# Wake word.
	var wake_edit := LineEdit.new()
	wake_edit.name = "VoiceWakeWord"
	wake_edit.text = String(config_manager.get_setting("voice_wake_word", "hey"))
	wake_edit.placeholder_text = _tr("config.voice_wake_hint")
	_style_line_edit(wake_edit)
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_wake_word")), wake_edit)
	# Voice-detection thresholds.
	var open_slider := HSlider.new()
	open_slider.name = "VoiceVadOpen"
	open_slider.min_value = 0.01
	open_slider.max_value = 1.0
	open_slider.step = 0.01
	open_slider.value = float(config_manager.get_setting("voice_vad_open", 0.12))
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_vad_open")), open_slider)
	var close_slider := HSlider.new()
	close_slider.name = "VoiceVadClose"
	close_slider.min_value = 0.01
	close_slider.max_value = 1.0
	close_slider.step = 0.01
	close_slider.value = float(config_manager.get_setting("voice_vad_close", 0.06))
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_vad_close")), close_slider)
	# Barge-in + speak replies.
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_barge_in")), _make_checkbox_cell("VoiceBargeIn",
		bool(config_manager.get_setting("voice_barge_in", true)),
		_tr("config.voice_barge_in_hint")))
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_speak")), _make_checkbox_cell("VoiceSpeak",
		bool(config_manager.get_setting("voice_speak", false)),
		_tr("config.voice_speak_hint")))
	# OpenAI-compatible transcription door.
	var model_edit := LineEdit.new()
	model_edit.name = "VoiceSttModel"
	model_edit.text = String(config_manager.get_setting("voice_stt_model", "whisper-1"))
	_style_line_edit(model_edit)
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_stt_model")), model_edit)
	var ep_edit := LineEdit.new()
	ep_edit.name = "VoiceSttEndpoint"
	ep_edit.text = String(config_manager.get_setting("voice_stt_endpoint", ""))
	ep_edit.placeholder_text = _tr("config.voice_stt_endpoint_hint")
	_style_line_edit(ep_edit)
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_stt_endpoint")), ep_edit)
	var key_edit := LineEdit.new()
	key_edit.name = "VoiceSttApiKey"
	key_edit.text = String(config_manager.get_setting("voice_stt_api_key", ""))
	_style_line_edit(key_edit)
	Organisms.form_row(grid, _make_field_label(_tr("config.voice_stt_api_key")), key_edit)
	return scroll

func _on_mic_test_toggled(on: bool) -> void:
	if on:
		_mic_test_bar = _find_setting("VoiceMicLevel") as ProgressBar
		if AudioServer.get_input_device_list().is_empty():
			# No mic at all — surface it rather than a dead meter.
			if _mic_test_bar != null:
				_mic_test_bar.value = 0.0
			var btn := _find_setting("VoiceMicTest") as Button
			if btn != null:
				btn.set_pressed_no_signal(false)
				btn.tooltip_text = _tr("oops.voice_no_device")
			return
		AudioServer.set_input_device_active(true)
		# Reuse a single muted bus by name (avoid leaking buses on re-test).
		_mic_test_bus = AudioServer.get_bus_index("JOMicTest")
		if _mic_test_bus < 0:
			_mic_test_bus = AudioServer.get_bus_count()
			AudioServer.add_bus(_mic_test_bus)
			AudioServer.set_bus_name(_mic_test_bus, "JOMicTest")
		AudioServer.set_bus_mute(_mic_test_bus, true)
		_mic_test_capture = AudioEffectCapture.new()
		_mic_test_capture.set_buffer_length(1.0)
		AudioServer.add_bus_effect(_mic_test_bus, _mic_test_capture)
		# Pipe the mic into the bus — without this player the capture is silent.
		_mic_test_player = AudioStreamPlayer.new()
		_mic_test_player.stream = AudioStreamMicrophone.new()
		_mic_test_player.bus = AudioServer.get_bus_name(_mic_test_bus)
		add_child(_mic_test_player)
		_mic_test_player.play()
		_mic_test_timer = Timer.new()
		_mic_test_timer.wait_time = 0.05
		_mic_test_timer.timeout.connect(_mic_test_tick)
		add_child(_mic_test_timer)
		_mic_test_timer.start()
	else:
		if _mic_test_timer != null:
			_mic_test_timer.stop()
			_mic_test_timer.queue_free()
			_mic_test_timer = null
		if _mic_test_player != null:
			_mic_test_player.stop()
			_mic_test_player.queue_free()
			_mic_test_player = null
		if _mic_test_capture != null and _mic_test_bus >= 0:
			var idx := AudioServer.get_bus_effect_count(_mic_test_bus) - 1
			if idx >= 0:
				AudioServer.remove_bus_effect(_mic_test_bus, idx)
		_mic_test_capture = null
		AudioServer.set_input_device_active(false)
		if _mic_test_bar != null:
			_mic_test_bar.value = 0.0

func _mic_test_tick() -> void:
	if _mic_test_capture == null or _mic_test_bar == null:
		return
	var avail := _mic_test_capture.get_frames_available()
	if avail <= 0:
		_mic_test_bar.value = 0.0
		return
	var frames := _mic_test_capture.get_buffer(avail)
	var sum := 0.0
	for i in frames.size():
		var f := frames[i]
		var mono := (f.x + f.y) * 0.5
		sum += mono * mono
	var rms := sqrt(sum / maxf(1.0, float(frames.size())))
	_mic_test_bar.value = clampf(rms * 3.0, 0.0, 1.0)

# One-shot filesystem picker that writes the chosen path into a LineEdit.
func _browse_file(target_edit: LineEdit, filter: String, title: String) -> void:
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.title = title
	dlg.clear_filters()
	dlg.add_filter(filter)
	dlg.file_selected.connect(func(path: String) -> void:
		target_edit.text = path
		dlg.queue_free()
	)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(760, 480))

func _browse_folder(target_edit: LineEdit, title: String) -> void:
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.title = title
	dlg.dir_selected.connect(func(path: String) -> void:
		target_edit.text = path
		dlg.queue_free()
	)
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(760, 480))

func _make_messages_tab() -> Control:
	var scroll := _make_scroll_tab()
	var content: VBoxContainer = scroll.get_child(0) as VBoxContainer
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	content.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	panel.add_child(grid)
	var alignment := OptionButton.new()
	alignment.name = "MessageAlignment"
	alignment.add_item(_tr("config.align_left"), 0)
	alignment.add_item(_tr("config.align_right"), 1)
	alignment.selected = 1 if String(config_manager.get_setting("message_alignment", "left")) == "right" else 0
	_style_option_button(alignment)
	Organisms.form_row(grid, _make_field_label(_tr("config.user_alignment")), alignment, {"min_height": 28.0})
	Organisms.form_row(grid, _make_field_label(_tr("config.show_names")), _make_checkbox_cell(
		"ShowMessageNames",
		bool(config_manager.get_setting("show_message_names", false)),
		_tr("config.show_names_hint")
	))
	Organisms.form_row(grid, _make_field_label(_tr("config.bubble_backgrounds")), _make_checkbox_cell(
		"BubbleBackgrounds",
		bool(config_manager.get_setting("bubble_backgrounds", false)),
		_tr("config.bubble_backgrounds_hint")
	))
	Organisms.form_row(grid, _make_field_label(_tr("config.bubble_light_assistant")), _make_checkbox_cell(
		"BubbleLightAssistant",
		bool(config_manager.get_setting("bubble_light_assistant", true)),
		_tr("config.bubble_light_assistant_hint")
	))
	var page_size := SpinBox.new()
	page_size.name = "MessageHistoryPage"
	page_size.min_value = 4
	page_size.max_value = 50
	page_size.step = 1
	page_size.value = float(config_manager.get_setting("message_history_page", 10))
	page_size.custom_minimum_size = Vector2(120, 28)
	_style_spin_box(page_size)
	Organisms.form_row(grid, _make_field_label(_tr("config.message_history_page")), page_size, {"min_height": 28.0})
	# Message text line/paragraph spacing (selections).
	var line_spacing := _make_preset_option(
		"MessageLineSpacing",
		["tight", "normal", "relaxed", "airy"],
		String(config_manager.get_setting("message_line_spacing", "normal"))
	)
	Organisms.form_row(grid, _make_field_label(_tr("config.line_spacing")), line_spacing, {"min_height": 28.0})
	var para_spacing := _make_preset_option(
		"MessageParagraphSpacing",
		["tight", "normal", "relaxed", "airy"],
		String(config_manager.get_setting("message_paragraph_spacing", "normal"))
	)
	Organisms.form_row(grid, _make_field_label(_tr("config.paragraph_spacing")), para_spacing, {"min_height": 28.0})
	provider_sections["_settings_messages"] = grid
	return scroll

func _make_indexing_tab() -> Control:
	var tab_root := VBoxContainer.new()
	tab_root.name = "IndexingTab"
	tab_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_root.add_theme_constant_override("separation", 10)
	
	var scroll := ScrollContainer.new()
	scroll.name = "IndexingScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	
	var scroll_content := VBoxContainer.new()
	scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_content.add_theme_constant_override("separation", 10)
	scroll.add_child(scroll_content)
	
	var header := _make_section_header(_tr("config.indexing"), _tr("config.indexing_hint"))
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_content.add_child(header)
	
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	if grid.has_method("set_column_stretch_ratio"):
		grid.set_column_stretch_ratio(0, 0.38)
		grid.set_column_stretch_ratio(1, 0.62)
	panel.add_child(grid)
	_index_section_grid = grid
	
	_add_index_checkbox_row(
		grid,
		_tr("config.enable_project_index"),
		"EnableProjectIndex",
		_tr("config.enable_project_index_hint"),
		bool(config_manager.get_setting("enable_project_index", true))
	)
	_add_index_checkbox_row(
		grid,
		_tr("config.index_on_startup"),
		"IndexOnStartup",
		_tr("config.index_on_startup_hint"),
		bool(config_manager.get_setting("index_on_startup", true))
	)
	_add_index_checkbox_row(
		grid,
		_tr("config.index_auto_sync"),
		"IndexAutoSync",
		_tr("config.index_auto_sync_hint"),
		bool(config_manager.get_setting("index_auto_sync", true))
	)
	_add_index_spin_row(
		grid,
		_tr("config.index_max_age_hours"),
		"IndexMaxAgeHours",
		0,
		720,
		1,
		float(config_manager.get_setting("index_max_age_hours", 24))
	)
	_add_index_checkbox_row(
		grid,
		_tr("config.enable_semantic_index"),
		"EnableSemanticIndex",
		_tr("config.enable_semantic_index_hint"),
		bool(config_manager.get_setting("enable_semantic_index", true))
	)
	_add_index_line_row(
		grid,
		_tr("config.embedding_model"),
		"EmbeddingModel",
		String(config_manager.get_setting("embedding_model", "nomic-embed-text")),
		"nomic-embed-text"
	)
	_add_index_option_row(grid, _tr("config.embedding_provider"), "EmbeddingProvider")
	_add_index_spin_row(
		grid,
		_tr("config.semantic_max_chunks"),
		"SemanticMaxChunks",
		32,
		2000,
		32,
		float(config_manager.get_setting("semantic_max_chunks", 400))
	)
	_add_index_checkbox_row(
		grid,
		_tr("config.enable_docs_index"),
		"EnableDocsIndex",
		_tr("config.enable_docs_index_hint"),
		bool(config_manager.get_setting("enable_docs_index", true))
	)
	
	scroll_content.add_child(panel)
	tab_root.add_child(scroll)
	
	_index_status_label = Label.new()
	_index_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_index_status_label.add_theme_font_size_override("font_size", 11)
	_index_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	tab_root.add_child(_index_status_label)
	
	_index_progress_bar = ProgressBar.new()
	_index_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index_progress_bar.custom_minimum_size = Vector2(0, 8)
	_index_progress_bar.show_percentage = false
	_index_progress_bar.value = 0
	tab_root.add_child(_index_progress_bar)
	
	var button_row := HBoxContainer.new()
	button_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button_row.add_theme_constant_override("separation", 8)
	_index_sync_button = Button.new()
	_index_sync_button.text = _tr("config.index_sync_now")
	_index_sync_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index_sync_button.custom_minimum_size = Vector2(0, 32)
	_style_button(_index_sync_button, true)
	_index_sync_button.pressed.connect(_on_index_sync_pressed)
	button_row.add_child(_index_sync_button)
	_index_delete_button = Button.new()
	_index_delete_button.text = _tr("config.index_delete")
	_index_delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index_delete_button.custom_minimum_size = Vector2(0, 32)
	_style_button(_index_delete_button, false)
	_index_delete_button.pressed.connect(_on_index_delete_pressed)
	button_row.add_child(_index_delete_button)
	tab_root.add_child(button_row)
	
	_refresh_index_status_label()
	return tab_root

func _make_index_field_label(text: String) -> Label:
	return Organisms.field_label(text, {
		"color": COLOR_MUTED, "align_right": true, "autowrap": true,
	})

func _add_index_checkbox_row(
	grid: GridContainer,
	field_label: String,
	node_name: String,
	hint: String,
	pressed: bool
) -> void:
	var checkbox := CheckBox.new()
	checkbox.name = node_name
	checkbox.button_pressed = pressed
	checkbox.text = hint
	checkbox.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_checkbox(checkbox)
	Organisms.form_row(grid, _make_index_field_label(field_label), checkbox)

func _add_index_spin_row(
	grid: GridContainer,
	field_label: String,
	node_name: String,
	min_value: float,
	max_value: float,
	step: float,
	value: float
) -> void:
	var spin := SpinBox.new()
	spin.name = node_name
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	spin.value = value
	_style_spin_box(spin)
	Organisms.form_row(grid, _make_index_field_label(field_label), spin, {"min_height": 28.0})

func _add_index_line_row(
	grid: GridContainer,
	field_label: String,
	node_name: String,
	text: String,
	placeholder: String
) -> void:
	var line := LineEdit.new()
	line.name = node_name
	line.text = text
	line.placeholder_text = placeholder
	_style_line_edit(line)
	Organisms.form_row(grid, _make_index_field_label(field_label), line, {"min_height": 28.0})

func _add_index_option_row(grid: GridContainer, field_label: String, node_name: String) -> void:
	var option := OptionButton.new()
	option.name = node_name
	for provider_option in [["ollama", "Ollama"], ["lmstudio", "LM Studio"]]:
		option.add_item(String(provider_option[1]))
		option.set_item_metadata(option.item_count - 1, String(provider_option[0]))
		if String(provider_option[0]) == String(config_manager.get_setting("embedding_provider", "ollama")):
			option.select(option.item_count - 1)
	_style_option_button(option)
	Organisms.form_row(grid, _make_index_field_label(field_label), option, {"min_height": 28.0})

func _refresh_index_status_label() -> void:
	if _index_status_label == null:
		return
	if project_index == null:
		_index_status_label.text = _tr("config.index_unavailable")
		return
	var status: Dictionary = project_index.get_status()
	if project_index.is_syncing():
		_index_status_label.text = _tr("config.index_syncing")
		return
	if bool(status.get("ready", false)):
		var semantic_line: String = ""
		if bool(status.get("semantic_ready", false)):
			semantic_line = _tr("config.index_semantic_ready", [int(status.get("embedding_chunks", 0))])
		else:
			semantic_line = _tr("config.index_semantic_pending")
		_index_status_label.text = "%s\n%s" % [
			_tr("config.index_status_ready", [
				int(status.get("indexed_files", 0)),
				int(status.get("scenebuilder_items", 0)),
				int(status.get("scene_summaries", 0)),
				int(status.get("symbols", 0)),
			]) + " · " + _tr("config.index_docs_count", [int(status.get("docs", 0))]) + " · " + _tr("config.index_bounds_count", [int(status.get("scene_bounds", 0))]),
			semantic_line,
		]
	else:
		_index_status_label.text = _tr("config.index_status_empty")

func _on_index_sync_pressed() -> void:
	if project_index == null:
		return
	if _index_sync_button:
		_index_sync_button.disabled = true
	if _index_delete_button:
		_index_delete_button.disabled = true
	project_index.sync_index()

func _on_index_delete_pressed() -> void:
	if project_index == null:
		return
	project_index.delete_index()

func _on_index_sync_started() -> void:
	if _index_progress_bar:
		_index_progress_bar.value = 0
	if _index_status_label:
		_index_status_label.text = _tr("config.index_syncing")

func _on_index_sync_progress(ratio: float, _message: String) -> void:
	if _index_progress_bar:
		_index_progress_bar.value = clampf(ratio * 100.0, 0.0, 100.0)

func _on_index_sync_finished(_success: bool, _summary: Dictionary) -> void:
	if _index_sync_button:
		_index_sync_button.disabled = false
	if _index_delete_button:
		_index_delete_button.disabled = false
	if _index_progress_bar:
		_index_progress_bar.value = 100.0
	_refresh_index_status_label()

func _on_index_deleted() -> void:
	if _index_progress_bar:
		_index_progress_bar.value = 0
	_refresh_index_status_label()

func _make_skills_tab() -> Control:
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	
	root.add_child(_make_section_header(_tr("config.skills"), _tr("config.skills_hint")))
	
	var installed_panel := PanelContainer.new()
	installed_panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	var installed_box := VBoxContainer.new()
	installed_box.add_theme_constant_override("separation", 6)
	installed_panel.add_child(installed_box)
	var installed_title := Label.new()
	installed_title.text = _tr("config.skills_installed")
	installed_title.add_theme_font_size_override("font_size", 13)
	installed_title.add_theme_color_override("font_color", COLOR_TEXT)
	installed_box.add_child(installed_title)
	_skills_installed_vbox = VBoxContainer.new()
	_skills_installed_vbox.add_theme_constant_override("separation", 4)
	installed_box.add_child(_skills_installed_vbox)
	root.add_child(installed_panel)
	
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 8)
	_skills_search_edit = LineEdit.new()
	_skills_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_search_edit.custom_minimum_size = Vector2(0, 30)
	_skills_search_edit.placeholder_text = _tr("config.skills_search_placeholder")
	_style_line_edit(_skills_search_edit)
	_skills_search_edit.text_submitted.connect(func(_text: String) -> void: _run_skills_search())
	search_row.add_child(_skills_search_edit)
	_skills_search_button = Button.new()
	_skills_search_button.text = _tr("config.skills_search")
	_skills_search_button.custom_minimum_size = Vector2(96, 30)
	_style_button(_skills_search_button, true)
	_skills_search_button.pressed.connect(_run_skills_search)
	search_row.add_child(_skills_search_button)
	root.add_child(search_row)
	
	_skills_status_label = Label.new()
	_skills_status_label.text = _tr("config.skills_search_hint")
	_skills_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skills_status_label.add_theme_font_size_override("font_size", 11)
	_skills_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	root.add_child(_skills_status_label)
	
	var catalog_scroll := ScrollContainer.new()
	catalog_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	catalog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	catalog_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_skills_list_vbox = VBoxContainer.new()
	_skills_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_list_vbox.add_theme_constant_override("separation", 6)
	catalog_scroll.add_child(_skills_list_vbox)
	root.add_child(catalog_scroll)
	
	_refresh_installed_skills_list()
	call_deferred("_run_skills_search")
	return root

func _get_skills_path() -> String:
	if config_manager:
		return config_manager.get_skills_path()
	return "./skills"

func _refresh_installed_skills_list() -> void:
	if _skills_installed_vbox == null or skills_manager == null:
		return
	var skills_path: String = _get_skills_path()
	skills_manager.load_skills(skills_path, skills_manager.active_skill_id)
	for child in _skills_installed_vbox.get_children():
		child.queue_free()
	var installed_ids: Array = skills_manager.get_installed_skill_ids(_get_skills_path())
	if installed_ids.is_empty():
		var empty := Label.new()
		empty.text = _tr("config.skills_installed_empty")
		empty.add_theme_font_size_override("font_size", 11)
		empty.add_theme_color_override("font_color", COLOR_MUTED)
		_skills_installed_vbox.add_child(empty)
		return
	for skill_id in installed_ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var label := Label.new()
		label.text = skills_manager.get_skill_label(String(skill_id))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", COLOR_TEXT)
		row.add_child(label)
		if String(skill_id) == skills_manager.active_skill_id:
			var active_badge := Label.new()
			active_badge.text = _tr("config.skills_active")
			active_badge.add_theme_font_size_override("font_size", 11)
			active_badge.add_theme_color_override("font_color", Color(0.45, 0.85, 0.55, 1.0))
			row.add_child(active_badge)
		_skills_installed_vbox.add_child(row)

func _run_skills_search() -> void:
	if skills_catalog == null or _skills_search_edit == null:
		return
	var query: String = _skills_search_edit.text.strip_edges()
	if query.length() < 2:
		_skills_status_label.text = _tr("config.skills_query_short")
		return
	_skills_status_label.text = _tr("config.skills_searching")
	_skills_search_button.disabled = true
	skills_catalog.search(query, 40)

func _render_remote_skills(results: Array) -> void:
	if _skills_list_vbox == null:
		return
	for child in _skills_list_vbox.get_children():
		child.queue_free()
	_remote_skill_results = results
	if results.is_empty():
		var empty := Label.new()
		empty.text = _tr("config.skills_no_results")
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", COLOR_MUTED)
		_skills_list_vbox.add_child(empty)
		return
	var skills_path: String = _get_skills_path()
	for index in results.size():
		var skill: Dictionary = results[index] if results[index] is Dictionary else {}
		if skill.is_empty():
			continue
		var skill_id: String = String(skill.get("skillId", skill.get("slug", skill.get("name", ""))))
		var source: String = String(skill.get("source", ""))
		var installs: int = int(skill.get("installs", 0))
		var display_name: String = String(skill.get("name", skill_id))
		var installed: bool = skills_manager.is_skill_installed(skills_path, skill_id)
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", _make_flat_style(6))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row_panel.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)
		var title := Label.new()
		title.text = display_name
		title.add_theme_font_size_override("font_size", 13)
		title.add_theme_color_override("font_color", COLOR_TEXT)
		info.add_child(title)
		var meta := Label.new()
		meta.text = "%s · %s" % [source, _tr("config.skills_installs", [installs])]
		meta.add_theme_font_size_override("font_size", 11)
		meta.add_theme_color_override("font_color", COLOR_MUTED)
		info.add_child(meta)
		if installed:
			var badge := Label.new()
			badge.text = _tr("config.skills_installed_badge")
			badge.add_theme_font_size_override("font_size", 11)
			badge.add_theme_color_override("font_color", Color(0.45, 0.85, 0.55, 1.0))
			row.add_child(badge)
		else:
			var install_btn := Button.new()
			install_btn.text = _tr("config.skills_install")
			install_btn.custom_minimum_size = Vector2(88, 28)
			_style_button(install_btn, true)
			install_btn.pressed.connect(_on_install_skill_pressed.bind(index))
			row.add_child(install_btn)
		_skills_list_vbox.add_child(row_panel)

func _on_install_skill_pressed(result_index: int) -> void:
	if skills_catalog == null or skills_manager == null:
		return
	if result_index < 0 or result_index >= _remote_skill_results.size():
		return
	var skill: Dictionary = _remote_skill_results[result_index]
	var skill_id: String = String(skill.get("skillId", skill.get("slug", skill.get("name", ""))))
	var source: String = String(skill.get("source", ""))
	if skill_id.is_empty() or source.is_empty():
		return
	_skills_status_label.text = _tr("config.skills_downloading", [skill_id])
	skills_catalog.download_skill(source, skill_id)

func _on_skills_search_completed(results: Array, _query: String) -> void:
	if _skills_search_button:
		_skills_search_button.disabled = false
	if _skills_status_label:
		_skills_status_label.text = _tr("config.skills_results", [results.size()])
	_render_remote_skills(results)

func _on_skills_search_failed(error_message: String) -> void:
	if _skills_search_button:
		_skills_search_button.disabled = false
	if _skills_status_label:
		if error_message == "query_too_short":
			_skills_status_label.text = _tr("config.skills_query_short")
		elif error_message == "busy":
			_skills_status_label.text = _tr("config.skills_busy")
		else:
			_skills_status_label.text = _tr("config.skills_search_failed", [error_message])

func _on_skill_download_completed(skill_id: String, content: String, _metadata: Dictionary) -> void:
	if skills_manager == null:
		return
	var skills_path: String = _get_skills_path()
	if skills_manager.install_skill_file(skills_path, skill_id, content, true):
		config_manager.set_setting("active_skill", skills_manager.active_skill_id)
		config_manager.set_setting("skills_path", skills_path)
		config_manager.save_config()
		_refresh_installed_skills_list()
		_render_remote_skills(_remote_skill_results)
		_skills_status_label.text = _tr("config.skills_installed_ok", [skill_id])
		skill_installed.emit(skills_manager.active_skill_id)
	else:
		_skills_status_label.text = _tr("config.skills_install_failed", [skill_id])

func _on_skill_download_failed(skill_id: String, error_message: String) -> void:
	if _skills_status_label:
		_skills_status_label.text = _tr("config.skills_download_failed", [skill_id, error_message])

func _make_web_search_key_edit(provider_id: String, node_name: String) -> LineEdit:
	var api_key := LineEdit.new()
	api_key.name = node_name
	var from_env: bool = config_manager.is_web_search_api_key_from_env(provider_id)
	if from_env:
		api_key.text = "••••••••"
		api_key.editable = false
		api_key.placeholder_text = config_manager.get_web_search_api_key_env_var(provider_id)
	else:
		api_key.text = config_manager.get_web_search_api_key(provider_id)
		api_key.placeholder_text = _tr("config.api_key_placeholder")
	api_key.secret = not from_env
	api_key.custom_minimum_size = Vector2(260, 28)
	_style_line_edit(api_key)
	return api_key

func _make_footer() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_flat_style(8))
	
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	
	var cancel_button := Button.new()
	cancel_button.text = _tr("config.cancel")
	cancel_button.custom_minimum_size = Vector2(88, 32)
	cancel_button.pressed.connect(hide)
	_style_button(cancel_button, false)
	row.add_child(cancel_button)
	
	var save_button := Button.new()
	save_button.text = _tr("config.save")
	save_button.custom_minimum_size = Vector2(96, 32)
	save_button.pressed.connect(_on_save_pressed)
	# Fallback: even if a save step errors midway, still refresh + close
	# (settings that did apply stay applied; the dialog never gets stuck).
	save_button.pressed.connect(func() -> void:
		configuration_saved.emit()
		hide()
	)
	_style_button(save_button, true)
	row.add_child(save_button)
	
	return panel

func _make_checkbox_cell(node_name: String, pressed: bool, hint_text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	var checkbox := CheckBox.new()
	checkbox.name = node_name
	checkbox.button_pressed = pressed
	checkbox.text = ""
	_style_checkbox(checkbox)
	box.add_child(checkbox)
	var hint := Label.new()
	hint.text = hint_text
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", COLOR_MUTED)
	box.add_child(hint)
	return box

func _make_field_label(text: String) -> Label:
	return Organisms.field_label(text, {"color": COLOR_MUTED})

# OptionButton over a fixed list of preset keys; the current value is selected
# (falls back to the first preset if unknown).
func _make_preset_option(node_name: String, presets: Array, current: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = node_name
	var selected := 0
	for i in presets.size():
		var key := String(presets[i])
		option.add_item(key.capitalize(), i)
		if key == current:
			selected = i
	option.selected = selected
	_style_option_button(option)
	return option

func _style_line_edit(line_edit: LineEdit) -> void:
	line_edit.add_theme_font_size_override("font_size", 12)
	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_INPUT
	normal.border_color = COLOR_BORDER
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	line_edit.add_theme_stylebox_override("normal", normal)
	line_edit.add_theme_stylebox_override("focus", normal.duplicate())
	line_edit.add_theme_color_override("font_color", COLOR_TEXT)
	line_edit.add_theme_color_override("font_placeholder_color", COLOR_MUTED)

func _style_spin_box(spin_box: SpinBox) -> void:
	var line_edit := spin_box.get_line_edit()
	if line_edit:
		line_edit.text_submitted.connect(func(text: String) -> void:
			_commit_spin_box(spin_box, text)
		)
	spin_box.add_theme_font_size_override("font_size", 12)
	if spin_box.get_line_edit():
		_style_line_edit(spin_box.get_line_edit())

func _style_option_button(option: OptionButton) -> void:
	option.custom_minimum_size = Vector2(180, 28)
	option.focus_mode = Control.FOCUS_NONE
	option.add_theme_font_size_override("font_size", 12)
	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_INPUT
	normal.border_color = COLOR_BORDER
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(14)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	option.add_theme_stylebox_override("normal", normal)
	option.add_theme_color_override("font_color", COLOR_TEXT)

func _style_checkbox(checkbox: CheckBox) -> void:
	checkbox.add_theme_font_size_override("font_size", 12)
	checkbox.add_theme_color_override("font_color", COLOR_TEXT)
	checkbox.add_theme_color_override("font_hover_color", COLOR_TEXT)

func _style_button(button: Button, primary: bool) -> void:
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 13)
	
	var normal := StyleBoxFlat.new()
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	
	if primary:
		normal.bg_color = COLOR_PRIMARY
		button.add_theme_color_override("font_color", Color.WHITE)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
	else:
		normal.bg_color = COLOR_BUTTON
		button.add_theme_color_override("font_color", COLOR_TEXT)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
	
	var hover := normal.duplicate()
	hover.bg_color = COLOR_PRIMARY_HOVER if primary else COLOR_BUTTON_HOVER
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", normal)

func _commit_spin_box(spin_box: SpinBox, text_override: String = "") -> void:
	# SpinBox.value is not updated until focus leaves the LineEdit; apply typed text on save.
	var line_edit := spin_box.get_line_edit()
	var text := text_override.strip_edges()
	if text.is_empty() and line_edit != null:
		text = line_edit.text.strip_edges()
	if text.is_empty():
		return
	if not text.is_valid_float():
		return
	spin_box.value = clampf(float(text), spin_box.min_value, spin_box.max_value)

func _on_save_pressed() -> void:
	var settings_grid: GridContainer = provider_sections.get("_settings")
	if settings_grid:
		for spin_name in ["Temperature", "MaxTokens", "AgentMaxSteps"]:
			var spin_node := _find_setting(spin_name)
			if spin_node is SpinBox:
				_commit_spin_box(spin_node as SpinBox)
		if _index_section_grid:
			var age_spin := _index_section_grid.get_node_or_null("IndexMaxAgeHours")
			if age_spin is SpinBox:
				_commit_spin_box(age_spin as SpinBox)
			var chunks_spin := _index_section_grid.get_node_or_null("SemanticMaxChunks")
			if chunks_spin is SpinBox:
				_commit_spin_box(chunks_spin as SpinBox)
		var context_depth_node: Node = _find_setting("ContextDepth")
		var ui_language_node: OptionButton = _find_setting("UiLanguage") as OptionButton
		config_manager.set_setting("ui_language", String(ui_language_node.get_item_metadata(ui_language_node.selected)))
		var keyboard_node := _find_setting("Keyboard") as OptionButton
		if keyboard_node != null:
			config_manager.set_setting("keyboard", String(keyboard_node.get_item_metadata(keyboard_node.selected)))
		var req_timeout_node := _find_setting("RequestTimeout")
		if req_timeout_node is SpinBox:
			config_manager.set_setting("request_timeout", float((req_timeout_node as SpinBox).value))
		var smn_node := _checkbox("ShowMessageNames")
		if smn_node != null:
			config_manager.set_setting("show_message_names", smn_node.button_pressed)
		var bb_node := _checkbox("BubbleBackgrounds")
		if bb_node != null:
			config_manager.set_setting("bubble_backgrounds", bb_node.button_pressed)
		var align_node := _find_setting("MessageAlignment") as OptionButton
		if align_node != null:
			config_manager.set_setting("message_alignment", "right" if align_node.selected == 1 else "left")
		var la_node := _checkbox("BubbleLightAssistant")
		if la_node != null:
			config_manager.set_setting("bubble_light_assistant", la_node.button_pressed)
		var page_node := _find_setting("MessageHistoryPage")
		if page_node is SpinBox:
			config_manager.set_setting("message_history_page", int((page_node as SpinBox).value))
		var line_spacing_node := _find_setting("MessageLineSpacing") as OptionButton
		if line_spacing_node != null and line_spacing_node.selected >= 0:
			config_manager.set_setting("message_line_spacing", String(["tight", "normal", "relaxed", "airy"][line_spacing_node.selected]))
		var para_spacing_node := _find_setting("MessageParagraphSpacing") as OptionButton
		if para_spacing_node != null and para_spacing_node.selected >= 0:
			config_manager.set_setting("message_paragraph_spacing", String(["tight", "normal", "relaxed", "airy"][para_spacing_node.selected]))
		var splash_image_node := _find_setting("SplashImage")
		if splash_image_node is LineEdit:
			config_manager.set_setting("splash_image", String((splash_image_node as LineEdit).text.strip_edges()))
		var splash_audio_node := _find_setting("SplashAudio")
		if splash_audio_node is LineEdit:
			config_manager.set_setting("splash_audio", String((splash_audio_node as LineEdit).text.strip_edges()))
		var splash_mute_cb := _checkbox("SplashMute")
		if splash_mute_cb != null:
			config_manager.set_setting("splash_mute", splash_mute_cb.button_pressed)
		# Backdrops: toggle, folder, animation.
		var backdrops_cb := _checkbox("Backdrops")
		if backdrops_cb != null:
			config_manager.set_setting("backdrops", backdrops_cb.button_pressed)
		var bd_folder_node := _find_setting("BackdropsFolder")
		if bd_folder_node is LineEdit:
			var bd_folders: Variant = config_manager.get_setting("folders", {})
			var fdict: Dictionary = {}
			if bd_folders is Dictionary:
				fdict = (bd_folders as Dictionary).duplicate()
			fdict["backdrops"] = String((bd_folder_node as LineEdit).text.strip_edges())
			config_manager.set_setting("folders", fdict)
		var bd_anim_node := _find_setting("BackdropAnimation") as OptionButton
		if bd_anim_node != null and bd_anim_node.selected >= 0:
			config_manager.set_setting("backdrop_animation", String(bd_anim_node.get_item_metadata(bd_anim_node.selected)))
		# Voice: device, wake word, detection thresholds, barge-in, speak, STT door.
		var voice_dev := _find_setting("VoiceMicDevice") as OptionButton
		if voice_dev != null and voice_dev.selected >= 0 and not voice_dev.disabled:
			config_manager.set_setting("voice_mic_device", String(voice_dev.get_item_text(voice_dev.selected)))
		var voice_wake := _find_setting("VoiceWakeWord")
		if voice_wake is LineEdit:
			config_manager.set_setting("voice_wake_word", String((voice_wake as LineEdit).text.strip_edges()))
		var voice_open := _find_setting("VoiceVadOpen")
		if voice_open is HSlider:
			config_manager.set_setting("voice_vad_open", float((voice_open as HSlider).value))
		var voice_close := _find_setting("VoiceVadClose")
		if voice_close is HSlider:
			config_manager.set_setting("voice_vad_close", float((voice_close as HSlider).value))
		var voice_barge := _checkbox("VoiceBargeIn")
		if voice_barge != null:
			config_manager.set_setting("voice_barge_in", voice_barge.button_pressed)
		var voice_speak := _checkbox("VoiceSpeak")
		if voice_speak != null:
			config_manager.set_setting("voice_speak", voice_speak.button_pressed)
		var voice_model := _find_setting("VoiceSttModel")
		if voice_model is LineEdit:
			config_manager.set_setting("voice_stt_model", String((voice_model as LineEdit).text.strip_edges()))
		var voice_ep := _find_setting("VoiceSttEndpoint")
		if voice_ep is LineEdit:
			config_manager.set_setting("voice_stt_endpoint", String((voice_ep as LineEdit).text.strip_edges()))
		var voice_key := _find_setting("VoiceSttApiKey")
		if voice_key is LineEdit:
			config_manager.set_setting("voice_stt_api_key", String((voice_key as LineEdit).text.strip_edges()))
		var theme_node := _find_setting("ThemeKind") as OptionButton
		if theme_node != null:
			config_manager.set_setting("theme", "light" if theme_node.selected == 1 else "dark")
		var pal_node := _find_setting("PaletteKind") as OptionButton
		if pal_node != null and pal_node.selected >= 0:
			config_manager.set_setting("palette", String(pal_node.get_item_metadata(pal_node.selected)))
		if context_depth_node is SpinBox:
			config_manager.set_setting("context_depth", int((context_depth_node as SpinBox).value))
		config_manager.set_setting("temperature", float(_find_setting("Temperature").value))
		config_manager.set_setting("max_tokens", int(_find_setting("MaxTokens").value))
		var native_cb := _checkbox("EnableNativeToolCalling")
		if native_cb:
			config_manager.set_setting("enable_native_tool_calling", native_cb.button_pressed)
		config_manager.set_setting("agent_max_steps", int(_find_setting("AgentMaxSteps").value))
		var web_cb := _checkbox("EnableWebSearch")
		if web_cb:
			config_manager.set_setting("enable_web_search", web_cb.button_pressed)
		var web_provider_node := _find_setting("WebSearchProvider") as OptionButton
		if web_provider_node:
			config_manager.set_setting(
				"web_search_provider",
				String(web_provider_node.get_item_metadata(web_provider_node.selected))
			)
		if _has_setting("SerperApiKey") and not config_manager.is_web_search_api_key_from_env("serper"):
			config_manager.set_web_search_api_key("serper", _find_setting("SerperApiKey").text)
		if _has_setting("BraveApiKey") and not config_manager.is_web_search_api_key_from_env("brave"):
			config_manager.set_web_search_api_key("brave", _find_setting("BraveApiKey").text)
	
	if _index_section_grid:
		config_manager.set_setting(
			"enable_project_index",
			_index_checkbox_pressed("EnableProjectIndex", true)
		)
		config_manager.set_setting(
			"index_on_startup",
			_index_checkbox_pressed("IndexOnStartup", true)
		)
		config_manager.set_setting(
			"index_auto_sync",
			_index_checkbox_pressed("IndexAutoSync", true)
		)
		var age_spin := _index_section_grid.get_node_or_null("IndexMaxAgeHours")
		if age_spin is SpinBox:
			config_manager.set_setting("index_max_age_hours", int((age_spin as SpinBox).value))
		config_manager.set_setting(
			"enable_semantic_index",
			_index_checkbox_pressed("EnableSemanticIndex", true)
		)
		var model_edit := _index_section_grid.get_node_or_null("EmbeddingModel")
		if model_edit is LineEdit:
			config_manager.set_setting("embedding_model", (model_edit as LineEdit).text.strip_edges())
		var embed_provider := _index_section_grid.get_node_or_null("EmbeddingProvider") as OptionButton
		if embed_provider:
			config_manager.set_setting(
				"embedding_provider",
				String(embed_provider.get_item_metadata(embed_provider.selected))
			)
		var chunks_spin := _index_section_grid.get_node_or_null("SemanticMaxChunks")
		if chunks_spin is SpinBox:
			config_manager.set_setting("semantic_max_chunks", int((chunks_spin as SpinBox).value))
		config_manager.set_setting(
			"enable_docs_index",
			_index_checkbox_pressed("EnableDocsIndex", true)
		)
		config_manager.set_setting("semantic_index_on_sync", true)
	
	for provider_id in _list_provider_ids():
		var section: Container = provider_sections.get(provider_id)
		if section == null:
			continue
		var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id).duplicate(true)
		# Defensive: a disabled provider only carries the Enabled checkbox; an
		# expanded card carries all three. Update only what is present.
		var enabled_node := section.get_node_or_null("Enabled")
		if enabled_node is CheckBox:
			provider_cfg["enabled"] = (enabled_node as CheckBox).button_pressed
		var endpoint_node := section.get_node_or_null("Endpoint")
		if endpoint_node is LineEdit:
			provider_cfg["api_endpoint"] = (endpoint_node as LineEdit).text.strip_edges()
		var model_node := section.get_node_or_null("ModelOption")
		if model_node is OptionButton:
			var model_option := model_node as OptionButton
			if model_option.item_count > 0:
				var model_meta: Variant = model_option.get_item_metadata(model_option.selected)
				if model_meta is Dictionary:
					provider_cfg["model"] = String(model_meta.get("model_id", ""))
				else:
					provider_cfg["model"] = model_option.get_item_text(model_option.selected)
		config_manager.set_provider_config(provider_id, provider_cfg)
	
	configuration_saved.emit()
	hide()

var _ui_built := false

## Update the inline "Check for updates" result line (driven by the host).
func set_update_check_status(text: String) -> void:
	if _update_status_label != null:
		_update_status_label.text = text

func open_dialog() -> void:
	if config_manager:
		if not _ui_built:
			_build_ui()
			_ui_built = true
		if model_catalog:
			model_catalog.refresh_all()
		_refresh_index_status_label()
	var fitted := _fit_dialog_size()
	size = fitted
	min_size = Vector2i(mini(fitted.x, 800), mini(fitted.y, 720))
	# Centre through the engine — it owns the display-scale math — then verify
	# via a deferred check (a manual position calc here mis-landed the dialog
	# on 150%-scaled displays).
	popup_centered(fitted)
	call_deferred("_recenter_if_outside_parent")

## ~80% of the owning window's rectangle, never above the design size: the old
## fixed 900×820 ran the bottom off a 150%-scaled display.
func _fit_dialog_size() -> Vector2i:
	var target := Vector2i(900, 820)
	var parent_win := _parent_window()
	if parent_win == null:
		return target
	var avail := parent_win.get_size()
	return Vector2i(
		mini(target.x, maxi(320, int(avail.x * 0.8))),
		mini(target.y, maxi(240, int(avail.y * 0.8))))

func _parent_window() -> Window:
	# The owning (main) window by walking up — a subwindow carries no direct
	# parent-window reference.
	var p := get_parent()
	while p != null:
		if p is Window:
			return p
		p = p.get_parent()
	return null

## Safety net: if the popup landed outside the owning window (odd display
## scales), re-centre it within that rectangle.
func _recenter_if_outside_parent() -> void:
	var parent_win := _parent_window()
	if parent_win == null:
		return
	var p_pos := parent_win.get_position()
	var p_size := parent_win.get_size()
	var my_pos := get_position()
	var my_size := get_size()
	if my_pos.x >= p_pos.x and my_pos.y >= p_pos.y \
			and my_pos.x + my_size.x <= p_pos.x + p_size.x \
			and my_pos.y + my_size.y <= p_pos.y + p_size.y:
		return  # inside the parent — leave the engine's centring alone
	var off := Vector2i(
		maxi(0, int((p_size.x - my_size.x) * 0.5)),
		maxi(0, int((p_size.y - my_size.y) * 0.5)))
	position = p_pos + off

func _populate_provider_models(provider_id: String, option: OptionButton, selected_model: String) -> void:
	option.clear()
	var entries: Array = []
	if model_catalog:
		entries = model_catalog.get_entries_for_provider(provider_id)
	
	if entries.is_empty():
		var fallback: String = selected_model if not selected_model.is_empty() else "default"
		option.add_item(fallback)
		option.set_item_metadata(0, {"provider_id": provider_id, "model_id": fallback})
		return
	
	var selected_index: int = 0
	for entry in entries:
		if entry is Dictionary:
			option.add_item(String(entry.get("label", entry.get("model_id", "model"))))
			var index: int = option.item_count - 1
			option.set_item_metadata(index, entry)
			if String(entry.get("model_id", "")) == selected_model:
				selected_index = index
	option.select(selected_index)

func _refresh_provider_models(provider_id: String, option: OptionButton) -> void:
	if model_catalog == null:
		return
	var selected_model: String = ""
	if option.item_count > 0:
		var meta: Variant = option.get_item_metadata(option.selected)
		if meta is Dictionary:
			selected_model = String(meta.get("model_id", ""))
	var on_models_updated := func(updated_provider_id: String, _entries: Array) -> void:
		if updated_provider_id == provider_id:
			_populate_provider_models(provider_id, option, selected_model)
	model_catalog.provider_models_updated.connect(on_models_updated, CONNECT_ONE_SHOT)
	model_catalog.refresh_provider(provider_id)

func _index_find_control(name: String) -> Node:
	if _index_section_grid == null:
		return null
	return _index_section_grid.find_child(name, true, false)

func _index_checkbox_pressed(name: String, default_value: bool = false) -> bool:
	var node := _index_find_control(name)
	if node is CheckBox:
		return (node as CheckBox).button_pressed
	return default_value

func _tr(key: String, args: Array = []) -> String:
	if locale_manager:
		return locale_manager.get_text(key, args)
	return key
