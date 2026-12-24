@tool
extends Control

# JO plugin UI (standalone window + editor dock share this scene).

# Theme-driven colours: defaults here, overridden from config "themes"
# by _apply_theme() (see theme_manager.gd).
var COLOR_USER_ACCENT := Color(0.42, 0.62, 1.0, 1.0)
var COLOR_ASSISTANT_ACCENT := Color(0.62, 0.56, 0.95, 1.0)
var COLOR_ERROR_ACCENT := Color(0.95, 0.42, 0.42, 1.0)
var COLOR_MUTED_TEXT := Color(0.62, 0.64, 0.7, 1.0)
var COLOR_BODY_TEXT := Color(0.9, 0.91, 0.94, 1.0)

const AppPaths := preload("res://scripts/app_paths.gd")
const Onboarding := preload("res://scripts/onboarding.gd")
const OnboardingWizard := preload("res://scripts/onboarding_wizard.gd")

@onready var prompt_text_edit: TextEdit = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerRow/PromptTextEdit
@onready var conversation_title: Button = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/ConversationTitle
@onready var conversation_scroll: ScrollContainer = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationScroll
@onready var messages_container: VBoxContainer = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationScroll/MessagesVBox
@onready var send_button: Button = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerRow/SendButton
@onready var config_button: Button = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/ConfigButton
@onready var main_split: HSplitContainer = $RootVBox/MainSplit
@onready var viewer_panel: PanelContainer = $RootVBox/MainSplit/ViewerPanel
@onready var viewer_tabs: HBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ViewerTabsRow/ViewerTabs
@onready var gallery_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/GalleryPane
@onready var jukebox_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/JukeboxPane
@onready var links_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/LinksPane
@onready var markdown_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/MarkdownPane
@onready var markdown_text: RichTextLabel = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/MarkdownPane/MarkdownScroll/MarkdownMargin/MarkdownText
@onready var actions_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ActionsPane
@onready var actions_text: RichTextLabel = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ActionsPane/ActionsScroll/ActionsMargin/ActionsText
@onready var gallery_list: HBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/GalleryPane/GalleryScroll/GalleryList
@onready var models_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ModelsPane
@onready var models_grid: GridContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ModelsPane/ModelsScroll/ModelsGrid
@onready var recent_pane: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/RecentPane
@onready var recent_list: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/RecentPane/RecentScroll/RecentList
@onready var jukebox_host: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/JukeboxPane/JukeboxHost
@onready var track_list: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/JukeboxPane/TrackScroll/TrackList
@onready var links_row: VBoxContainer = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/LinksPane/LinksRow
@onready var viewer_toggle: Button = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ViewerTabsRow/ViewerToggle
@onready var error_strip: HBoxContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ErrorStrip
@onready var error_label: Label = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ErrorStrip/ErrorLabel
@onready var error_ok_button: Button = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ErrorStrip/ErrorOkButton
@onready var composer_icons: HBoxContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerIcons
@onready var busy_pole: Control = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerIcons/BusyPole
@onready var context_name_label: Label = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/ContextNameLabel
@onready var description_row: HBoxContainer = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/DescriptionRow
@onready var description_label: Label = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/DescriptionRow/DescriptionLabel
@onready var new_agent_button: Button = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/HeaderActions/NewAgentButton
@onready var history_button: Button = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/HistoryButton
@onready var artefacts_button: Button = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/ArtefactsButton
@onready var delete_button: Button = $RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox/ConversationHeader/HeaderActions/DeleteButton
@onready var history_popup: PopupPanel = $HistoryPopup
@onready var history_search: LineEdit = $HistoryPopup/HistoryMargin/HistoryVBox/HistorySearch
@onready var history_bulk_bar: HBoxContainer = $HistoryPopup/HistoryMargin/HistoryVBox/HistoryBulkBar
@onready var history_select_all_checkbox: CheckBox = $HistoryPopup/HistoryMargin/HistoryVBox/HistoryBulkBar/HistorySelectAllCheckBox
@onready var history_selection_label: Label = $HistoryPopup/HistoryMargin/HistoryVBox/HistoryBulkBar/HistorySelectionLabel
@onready var history_bulk_archive_button: Button = $HistoryPopup/HistoryMargin/HistoryVBox/HistoryBulkBar/HistoryBulkArchiveButton
@onready var history_bulk_delete_button: Button = $HistoryPopup/HistoryMargin/HistoryVBox/HistoryBulkBar/HistoryBulkDeleteButton
@onready var history_list_vbox: VBoxContainer = $HistoryPopup/HistoryMargin/HistoryVBox/HistoryScroll/HistoryListVBox
@onready var archived_toggle: Button = $HistoryPopup/HistoryMargin/HistoryVBox/ArchivedToggle
@onready var archived_section: VBoxContainer = $HistoryPopup/HistoryMargin/HistoryVBox/ArchivedSection
@onready var more_menu: PopupMenu = $MoreMenu
@onready var autocomplete_panel: PanelContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/AutocompletePanel
@onready var suggestions_vbox: VBoxContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/AutocompletePanel/AutocompleteScroll/SuggestionsVBox
@onready var skills_dropdown: OptionButton = $RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/ViewerHeader/SkillsDropdown
@onready var attachments_panel: HBoxContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/AttachmentsPanel
@onready var attachments_vbox: HBoxContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/AttachmentsPanel/AttachmentsVBox
@onready var attach_file_button: Button = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerIcons/AttachFileButton
@onready var attach_image_button: Button = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerIcons/AttachImageButton
@onready var attach_file_dialog: FileDialog = $AttachFileDialog
@onready var attach_image_dialog: FileDialog = $AttachImageDialog
@onready var conversation_panel: PanelContainer = $RootVBox/MainSplit/ChatVBox/ConversationPanel
@onready var composer_panel: PanelContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel
@onready var autocomplete_scroll: ScrollContainer = $RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/AutocompletePanel/AutocompleteScroll

var config_manager: RefCounted = null
var project_context: RefCounted = null
var skills_manager: RefCounted = null
var ai_handler: RefCounted = null
var model_catalog: RefCounted = null
var config_dialog: Window = null
var chat_history: RefCounted = null
var mention_resolver: RefCounted = null
var composer_commands: RefCounted = null
var composer_autocomplete: RefCounted = null
var locale_manager: RefCounted = null
var project_index: RefCounted = null
var _styles: RefCounted = null
var _widgets: RefCounted = null

var _active_assistant_panel: PanelContainer = null
var _last_error_code: String = ""
var _active_content_body: VBoxContainer = null
var _autocomplete_trigger: Dictionary = {}
var _autocomplete_items: Array = []
var _autocomplete_buttons: Array = []
var _autocomplete_selected: int = 0
# The composer placeholder IS the message area (the footer status bar is gone):
# statuses, hints and errors all surface here. Empty restores the default hint.
var _status_text := ""

func _set_status(text: String) -> void:
	_status_text = text
	if prompt_text_edit != null:
		prompt_text_edit.placeholder_text = text if not text.is_empty() else _tr("ui.composer_placeholder")
var _history_session_menu: PopupMenu = null
var _history_menu_session_id: String = ""
var _history_archived_open: bool = false
var _delete_confirm_dialog: ConfirmationDialog = null
var _pending_delete_session_ids: Array = []
var _history_selected_ids: Dictionary = {}
var _history_visible_session_ids: Array = []
var _history_ignore_select_all: bool = false
var _request_busy: bool = false
var _scroll_pending: bool = false
var _scroll_retry_count: int = 0
var _scroll_retry_timer: Timer = null
var _follow_chat_scroll: bool = true
var _scroll_programmatic: bool = false
var _jump_button: Button = null
var _current_agent_log_text: String = ""
var _active_copy_source: String = ""
var _active_role_row: HBoxContainer = null
var _last_request_payload: Dictionary = {}
var _pending_attachments: Array = []

const AUTOCOMPLETE_MAX_HEIGHT := 120
const ModelCapabilities := preload("res://scripts/model_capabilities.gd")
const ComposerAttachments := preload("res://scripts/composer_attachments.gd")
const MessageModel := preload("res://scripts/message_model.gd")
const CompletionSegments := preload("res://scripts/completion_segments.gd")
const ContextVars := preload("res://scripts/context_vars.gd")
const ID3Reader := preload("res://scripts/id3_reader.gd")

func _ready() -> void:
	_apply_launch_window()
	# Hide the chrome while the splash ramps; it fades in as the splash dims.
	_begin_intro_hide()
	# Safety net: the reveal is normally driven by the splash ramping or the
	# bootstrap greeting settling, but a launch that skips both — splash off,
	# or an onboarding phase that supplies its own first message — would
	# otherwise strand the chrome hidden. Reveal it regardless after a short
	# beat; _reveal_ui is idempotent, so a working splash wins the race.
	get_tree().create_timer(REVEAL_BACKSTOP_S).timeout.connect(_reveal_ui)
	# Grow to full screen shortly after startup — "loaded" means the UI is up,
	# not that the greeting network round-trip finished (that can hang the
	# window small indefinitely). _settle_intro also calls this as a no-op-safe
	# backstop.
	get_tree().create_timer(0.6).timeout.connect(_animate_to_fullscreen)
	if config_manager == null:
		config_manager = preload("res://scripts/plugin_config_manager.gd").new()
	# Seed the packaged starter content (skills, music, pictures) into the home
	# before anything reads it — a fresh install arrives populated, and homes
	# onboarded before the content was packaged get repaired here. Idempotent.
	Onboarding.seed_bundled_content(AppPaths.data_root(), config_manager)
	if project_context == null:
		project_context = preload("res://scripts/project_context.gd").new()
	if skills_manager == null:
		skills_manager = preload("res://scripts/skills_manager.gd").new()
		skills_manager.load_skills(
			config_manager.get_skills_path(),
			String(_context_doc.get("context", {}).get("active_skill", config_manager.get_setting("active_skill", "")))
		)
	
	# Media folders come from the config's relative folder references
	# (settings.folders), resolved against the .jo home.
	var cfg_folders: Variant = config_manager.get_setting("folders", {})
	if cfg_folders is Dictionary:
		_set_media_folders_from(cfg_folders)
	
	ai_handler = preload("res://scripts/ai_model_handler.gd").new()
	ai_handler.setup(self, config_manager, project_context, skills_manager, project_index)
	ai_handler.query_started.connect(_on_query_started)
	ai_handler.query_completed.connect(_on_query_completed)
	ai_handler.query_meta.connect(_on_query_meta)
	ai_handler.query_failed.connect(_on_query_failed)
	ai_handler.query_cancelled.connect(_on_query_cancelled)
	ai_handler.queue_updated.connect(_on_queue_updated)
	ai_handler.request_dequeued.connect(_on_request_dequeued)
	ai_handler.agent_step_update.connect(_on_agent_step_update)
	ai_handler.agent_log_updated.connect(_on_agent_log_updated)
	ai_handler.agent_paused_for_user.connect(_on_agent_paused_for_user)
	ai_handler.response_retry_attempt.connect(_on_response_retry_attempt)
	
	model_catalog = preload("res://scripts/model_catalog.gd").new()
	model_catalog.setup(self, config_manager)
	model_catalog.catalog_updated.connect(_on_model_catalog_updated)
	model_catalog.refresh_started.connect(_on_model_refresh_started)
	model_catalog.refresh_finished.connect(_on_model_refresh_finished)
	
	composer_commands = preload("res://scripts/composer_commands.gd").new()
	composer_autocomplete = preload("res://scripts/composer_autocomplete.gd").new()
	if locale_manager == null:
		locale_manager = preload("res://scripts/locale_manager.gd").new()
		locale_manager.setup(config_manager)
	
	# The update modal needs the locale manager for its text, so it is wired
	# up here (after locale_manager exists), not earlier in _ready.
	_start_auto_updater()
	
	config_dialog = preload("res://scripts/config_dialog.gd").new()
	config_dialog.setup(config_manager, model_catalog, locale_manager, skills_manager, project_index)
	config_dialog.configuration_saved.connect(_on_configuration_saved)
	config_dialog.skill_installed.connect(_on_skill_installed_from_catalog)
	config_dialog.check_updates_requested.connect(_on_check_updates_requested)
	# Config dialog is added lazily on first open (see _on_config_button_pressed)
	# so it never paints as a grey embedded/extra window at startup.
	
	chat_history = preload("res://scripts/chat_history.gd").new()
	chat_history.set_history_dir(_history_store_dir())
	# New sessions and the startup recall are filed under the active skill.
	chat_history.current_skill = skills_manager.active_skill_id if skills_manager != null else ""
	chat_history.load_history()
	mention_resolver = preload("res://scripts/mention_resolver.gd").new()
	mention_resolver.setup(project_context, skills_manager, project_index)
	
	_apply_theme()
	_apply_composer_styles()
	_configure_dock_layout()
	_setup_conversation_scroll()
	_promote_top_bar()
	initialize_ui()
	_apply_locale()
	_prime_agent_identity()
	_restore_chat_from_history()
	_refresh_history_ui()
	# After the history UI so the working agent's context title wins over the
	# default session title.
	_load_working_agent()
	_setup_history_ui()
	# Skill-driven viewer content (bookmarks + frontmatter media) applies once
	# the working agent's active skill is known.
	_setup_web_links()
	_apply_skill_media()
	_setup_backdrop()
	_apply_keyboard_setting()
	_refresh_viewer()
	# The active skill's frontmatter "model" drives the provider/model selection.
	_apply_skill_model()
	# Onboarding gate (config-first, one flow): a home that has not finished
	# setup takes the simpler path — the setup wizard supplies the first
	# message, then chat-only introductions; the normal greeting bootstrap is
	# skipped for them. --hello re-runs the setup wizard on an established
	# home through this same gate (the AI-name hint rides along, but the
	# setup list owns the pages).
	var setup_state := Onboarding.get_setup_state()
	var onboarded := bool(setup_state.get("onboarded", false))
	if Onboarding.setup_wizard_needed(onboarded, bool(Onboarding.hello_request().get("requested", false))):
		call_deferred("_launch_setup_wizard")
	elif bool(setup_state.get("introductions", true)):
		call_deferred("_enter_introductions")
	# About pane: generate if missing (kept otherwise). Greeting: only when the
	# chat is empty, so it is never empty. Judge "empty" by the actual messages
	# on screen — the restored history is log-suppressed, so _conversation_log
	# alone reads empty even when a conversation is showing.
	elif _active_messages_count() == 0:
		call_deferred("_bootstrap_chat", false)
	else:
		call_deferred("_bootstrap_about_only")
	# Viewer starts open: hide chat media (it lives in the artefact panes) and
	# keep the restore icon hidden until the viewer is closed.
	_update_artefacts_button()
	_apply_media_visibility()
	call_deferred("_focus_composer")
	if project_index:
		project_index.start_auto_sync()
		_connect_index_status_signals()

func _unhandled_input(event: InputEvent) -> void:
	if prompt_text_edit == null or not prompt_text_edit.has_focus():
		return
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if not _is_paste_shortcut(key_event):
		return
	if _try_paste_clipboard_image():
		get_viewport().set_input_as_handled()

func _is_paste_shortcut(key_event: InputEventKey) -> bool:
	if key_event.is_action("ui_paste"):
		return true
	return key_event.keycode == KEY_V and (key_event.ctrl_pressed or key_event.meta_pressed)

func _apply_composer_styles() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.12, 0.12, 0.13, 1.0)
	panel_style.border_color = Color(0.24, 0.24, 0.27, 1.0)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 10
	panel_style.content_margin_right = 10
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	# Conversation panel surface is owned by _apply_theme (palette-driven).
	
	var composer_style := panel_style.duplicate()
	composer_style.bg_color = Color(0.1, 0.1, 0.11, 1.0)
	composer_panel.add_theme_stylebox_override("panel", composer_style)
	
	# The build version floats in the bottom-right corner as a watermark: an
	# overlay that never affects layout and never eats clicks (MOUSE_FILTER_IGNORE).
	var version_label := Label.new()
	version_label.name = "FloatingVersion"
	version_label.text = "v" + String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	version_label.add_theme_font_size_override("font_size", 12)
	version_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.78, 1.0))
	version_label.modulate.a = 0.5
	version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	version_label.z_index = 50
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	version_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	version_label.offset_left = -96.0
	version_label.offset_right = -12.0
	version_label.offset_top = -30.0
	version_label.offset_bottom = -10.0
	add_child(version_label)
	
	prompt_text_edit.add_theme_constant_override("line_spacing", 4)
	messages_container.add_theme_constant_override("separation", 10)
	
	_style_toolbar_button(config_button, false)
	_style_toolbar_button(send_button, true)
	_style_toolbar_button(attach_file_button, false)
	_style_toolbar_button(attach_image_button, false)
	_style_header_icon_button(new_agent_button)
	_apply_hover_fade(new_agent_button)
	_style_header_icon_button(history_button)
	_apply_hover_fade(history_button)
	_style_header_icon_button(artefacts_button)
	# Artefacts document button: 2x the height of the other header icons.
	artefacts_button.add_theme_font_size_override("font_size", 44)
	_style_header_icon_button(delete_button)
	_apply_hover_fade(delete_button)
	_style_toolbar_option(skills_dropdown)
	# Slim the top-bar skills dropdown: compact height, snug to its (truncated)
	# label, light styling.
	skills_dropdown.custom_minimum_size = Vector2(0, 26)
	skills_dropdown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Composer attach icons: 50% until hover (shared icon-hover, R8.1).
	_apply_hover_fade(attach_file_button)
	_apply_hover_fade(attach_image_button)
	# Round send button, bigger icon, hover feedback.
	send_button.add_theme_font_size_override("font_size", 20)
	send_button.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	send_button.flat = false
	send_button.custom_minimum_size = Vector2(56, 56)
	# True circle: shrink vertically so the 48px square stays square.
	send_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var send_style := StyleBoxFlat.new()
	send_style.bg_color = Color(0, 0, 0, 0)
	send_style.set_corner_radius_all(24)
	send_button.add_theme_stylebox_override("normal", send_style)
	send_button.add_theme_stylebox_override("hover", send_style)
	send_button.add_theme_stylebox_override("pressed", send_style)
	send_button.add_theme_stylebox_override("focus", send_style)
	_send_style = send_style
	# The send button IS the avatar: stardust face instead of an arrow icon.
	send_button.text = ""
	if _send_avatar == null:
		_send_avatar = preload("res://scripts/stardust_avatar.gd").new()
		send_button.add_child(_send_avatar)
	_send_avatar.custom_minimum_size = Vector2(48, 48)
	_send_avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_send_avatar.set_mood("idle")
	# Dark composer field to match the panels (default theme is light).
	var prompt_style := StyleBoxFlat.new()
	prompt_style.bg_color = _pal_col("composer", Color(0.13, 0.13, 0.15, 1.0))
	prompt_style.set_corner_radius_all(6)
	prompt_style.content_margin_left = 10.0
	prompt_style.content_margin_right = 10.0
	prompt_style.content_margin_top = 8.0
	prompt_style.content_margin_bottom = 8.0
	prompt_text_edit.add_theme_stylebox_override("normal", prompt_style)
	prompt_text_edit.add_theme_stylebox_override("read_only", prompt_style)
	prompt_text_edit.add_theme_color_override("font_color", COLOR_BODY_TEXT)
	prompt_text_edit.add_theme_color_override("font_placeholder_color", Color(0.55, 0.57, 0.62, 1.0))
	prompt_text_edit.add_theme_color_override("caret_color", Color(0.8, 0.82, 0.88, 1.0))
	# Subtle composer focus ring.
	var prompt_focus := StyleBoxFlat.new()
	prompt_focus.bg_color = _pal_col("composer", Color(0.13, 0.13, 0.15, 1.0))
	prompt_focus.border_color = Color(0.4, 0.5, 0.7, 0.25)
	prompt_focus.set_border_width_all(1)
	prompt_focus.set_corner_radius_all(6)
	prompt_focus.content_margin_left = 10.0
	prompt_focus.content_margin_right = 10.0
	prompt_focus.content_margin_top = 8.0
	prompt_focus.content_margin_bottom = 8.0
	prompt_text_edit.add_theme_stylebox_override("focus", prompt_focus)
	autocomplete_panel.visible = false
	_make_autocomplete_floating()
	_make_composer_action_bar_floating()
	_make_composer_overlays_floating()
	_update_history_popup_styles()

# Errors live in the composer strip (replacing the action icons / pole),
# never in the message list. The OK button dismisses them.
func _show_composer_error(code: String) -> void:
	_last_error_code = code
	var key := code if code.begins_with("oops.") else "oops." + code
	var text := _tr(key)
	if text == key:
		text = _tr("oops.error")
	if error_label != null:
		error_label.text = text
	if error_strip != null:
		error_strip.visible = true
	call_deferred("_position_composer_trays")
	_update_action_bar_state()

func _hide_composer_error() -> void:
	if error_strip != null:
		error_strip.visible = false
	call_deferred("_position_composer_trays")
	_update_action_bar_state()

# --- query error UX (friendly modal + composer error state) --------------------

var _error_modal: Node = null
var _query_error_active := false
var _query_error_message := ""

## A model/network request failed: show the friendly modal and put the composer
## into its error state (red border, input disabled, send -> warning glyph).
## Flow-agnostic, so it reads the same in the introductions flow and normal chat.
func _show_query_error(_detail: String) -> void:
	if _error_modal == null:
		_error_modal = preload("res://scripts/error_modal.gd").new()
		_error_modal.setup(self, locale_manager)
		_error_modal.retry_requested.connect(_on_error_retry)
		_error_modal.dismissed.connect(_on_error_dismissed)
	_query_error_active = true
	_query_error_message = _tr("error.network_message")
	_error_modal.show_error(_query_error_message)
	_set_composer_error_state(true)

func _clear_query_error() -> void:
	if not _query_error_active:
		return
	_query_error_active = false
	if _error_modal != null and _error_modal.is_open():
		_error_modal.dismiss()
	_set_composer_error_state(false)
	_update_request_ui_state()

func _on_error_retry() -> void:
	if _last_request_payload.is_empty():
		_clear_query_error()
		return
	_clear_query_error()
	_retry_request(_last_request_payload)

func _on_error_dismissed() -> void:
	_clear_query_error()

## The composer's error look: a red border, a disabled field, and the send
## button swapped for a warning glyph carrying the modal's text.
func _set_composer_error_state(active: bool) -> void:
	if composer_panel != null:
		if active:
			var base := composer_panel.get_theme_stylebox("panel")
			if base != null:
				var s := base.duplicate()
				if s is StyleBoxFlat:
					(s as StyleBoxFlat).border_color = Color(0.85, 0.32, 0.32)
					(s as StyleBoxFlat).set_border_width_all(2)
				composer_panel.add_theme_stylebox_override("panel", s)
		else:
			composer_panel.add_theme_stylebox_override("panel", _pane_style(_pal_col("composer", Color(0.12, 0.13, 0.15, 1.0))))
	if prompt_text_edit != null:
		prompt_text_edit.editable = not active
	if send_button != null:
		if active:
			if _send_avatar != null:
				_send_avatar.visible = false
			send_button.text = "⚠"
			send_button.add_theme_font_size_override("font_size", 24)
			send_button.add_theme_color_override("font_color", Color(0.95, 0.72, 0.35))
		else:
			send_button.text = ""
			send_button.add_theme_font_size_override("font_size", 20)
			send_button.remove_theme_color_override("font_color")
			if _send_avatar != null:
				_send_avatar.visible = true

func _focus_composer() -> void:
	if prompt_text_edit:
		prompt_text_edit.grab_focus()

# Clicking the title reveals (or hides) the description line — the first
# row of the advanced toolbar. It stays until clicked again.
func _configure_dock_layout() -> void:
	# Keep the dock UI inside its panel bounds / Mantener la UI dentro del dock
	clip_contents = true
	custom_minimum_size = Vector2.ZERO
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE)
	resized.connect(_on_dock_resized)
	call_deferred("_on_dock_resized")

func _setup_conversation_scroll() -> void:
	# Content height = messages only; avoid empty filler below last bubble / Solo altura real del contenido
	messages_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	messages_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	# Bottom-anchor the chat: a spacer as the first child pushes the messages
	# down when the conversation is shorter than the pane (a real chat sticks
	# to the bottom). It collapses to zero height when messages overflow, so
	# scrolling stays normal.
	if messages_container.get_node_or_null("TopSpacer") == null:
		var spacer := Control.new()
		spacer.name = "TopSpacer"
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.visible = false
		messages_container.add_child(spacer)
		messages_container.move_child(spacer, 0)
	conversation_scroll.follow_focus = false
	if not messages_container.resized.is_connected(_on_messages_container_resized):
		messages_container.resized.connect(_on_messages_container_resized)
	if not conversation_scroll.resized.is_connected(_update_chat_anchor):
		conversation_scroll.resized.connect(_update_chat_anchor)
	var scroll_bar: VScrollBar = conversation_scroll.get_v_scroll_bar()
	if scroll_bar and not scroll_bar.value_changed.is_connected(_on_conversation_scroll_changed):
		scroll_bar.value_changed.connect(_on_conversation_scroll_changed)
	if _scroll_retry_timer == null:
		_scroll_retry_timer = Timer.new()
		_scroll_retry_timer.wait_time = 0.05
		_scroll_retry_timer.timeout.connect(_on_scroll_retry_tick)
		add_child(_scroll_retry_timer)
	call_deferred("_update_chat_anchor")
	_setup_jump_to_bottom()
	call_deferred("_update_jump_button")

# Bottom-anchor: when the messages are shorter than the scroll pane, the
# TopSpacer fills the gap so the chat sticks to the bottom (like a real chat);
# it collapses when messages overflow so scrolling is normal.
func _update_chat_anchor() -> void:
	if messages_container == null or conversation_scroll == null:
		return
	call_deferred("_apply_chat_anchor")

func _apply_chat_anchor() -> void:
	if messages_container == null or conversation_scroll == null:
		return
	# The spacer can be freed by history replay / new-chat clears, which wipe
	# every child. Re-create it if missing so the chat stays bottom-anchored.
	var spacer := messages_container.get_node_or_null("TopSpacer") as Control
	if spacer == null:
		spacer = Control.new()
		spacer.name = "TopSpacer"
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.visible = false
		messages_container.add_child(spacer)
		messages_container.move_child(spacer, 0)
	var pane_h := conversation_scroll.size.y
	# Content height excluding the spacer itself (it would feed back into it).
	# The empty-state hint alone doesn't anchor — the hint stays at the top.
	var content_h := 0.0
	var parts := 0
	var real := 0
	for c in messages_container.get_children():
		if c == spacer:
			continue
		content_h += c.get_combined_minimum_size().y
		parts += 1
		if c.name != "EmptyStateHint":
			real += 1
	var sep := messages_container.get_theme_constant("separation")
	if parts > 1:
		content_h += sep * float(parts - 1)
	var anchor := maxf(0.0, pane_h - content_h - sep)
	if real == 0:
		anchor = 0.0
	if anchor > 0.0:
		spacer.visible = true
		spacer.custom_minimum_size.y = anchor
	else:
		spacer.visible = false
		spacer.custom_minimum_size.y = 0.0
	_update_jump_button()

func _on_dock_resized() -> void:
	var compact: bool = size.x < 360
	prompt_text_edit.custom_minimum_size.y = 56 if compact else 64
	_update_autocomplete_height()
	_position_autocomplete()
	call_deferred("_position_composer_trays")

func _update_autocomplete_height() -> void:
	if not autocomplete_panel.visible:
		autocomplete_scroll.custom_minimum_size = Vector2.ZERO
		return
	var max_h: float = mini(float(AUTOCOMPLETE_MAX_HEIGHT), maxf(size.y * 0.28, 72.0))
	autocomplete_scroll.custom_minimum_size = Vector2(0, max_h)

## The @ / autocomplete popup floats above the composer (reparented to the scene
## root) so showing it never reflows the composer or the message list.
func _make_autocomplete_floating() -> void:
	if autocomplete_panel == null:
		return
	autocomplete_panel.reparent(self)
	autocomplete_panel.z_index = 100

## Park the floating autocomplete directly above the composer, spanning its
## width. Height mirrors _update_autocomplete_height (capped scroll + margins).
func _position_autocomplete() -> void:
	if autocomplete_panel == null or not autocomplete_panel.visible:
		return
	if composer_panel == null:
		return
	var composer_rect := composer_panel.get_global_rect()
	if composer_rect.size == Vector2.ZERO:
		return
	var max_h: float = mini(float(AUTOCOMPLETE_MAX_HEIGHT), maxf(size.y * 0.28, 72.0))
	var panel_h: float = max_h + 12.0
	autocomplete_panel.size = Vector2(composer_rect.size.x, panel_h)
	autocomplete_panel.global_position = Vector2(
		composer_rect.position.x,
		composer_rect.position.y - panel_h - 6.0
	)

## The attachment tray + error strip float above the composer too (reparented to
## the scene root), stacked over one another and over the autocomplete — so none
## of them ever grows the composer or reflows the panes.
func _make_composer_overlays_floating() -> void:
	for panel in [attachments_panel, error_strip]:
		if panel == null:
			continue
		panel.reparent(self)
		panel.z_index = 98

## Stack the visible trays (attachments, then error) directly above the composer,
## skipping the autocomplete's slot when the popup is up. Heights are measured
## from content (chips / wrapped error text), so callers invoke this deferred —
## after the frame's layout has settled.
func _position_composer_trays() -> void:
	if composer_panel == null:
		return
	var composer_rect := composer_panel.get_global_rect()
	if composer_rect.size == Vector2.ZERO:
		return
	var gap := 6.0
	var bottom := composer_rect.position.y - gap
	if autocomplete_panel != null and autocomplete_panel.visible:
		var max_h: float = mini(float(AUTOCOMPLETE_MAX_HEIGHT), maxf(size.y * 0.28, 72.0))
		bottom -= (max_h + 12.0) + gap
	if attachments_panel != null and attachments_panel.visible:
		var ah := _tray_height(attachments_panel, 64.0)
		attachments_panel.size = Vector2(composer_rect.size.x, ah)
		attachments_panel.global_position = Vector2(composer_rect.position.x, bottom - ah)
		bottom -= ah + gap
	if error_strip != null and error_strip.visible:
		var eh := _tray_height(error_strip, 44.0)
		error_strip.size = Vector2(composer_rect.size.x, eh)
		error_strip.global_position = Vector2(composer_rect.position.x, bottom - eh)
		bottom -= eh + gap

func _tray_height(panel: Control, fallback: float) -> float:
	var h := panel.get_combined_minimum_size().y
	return h if h > 1.0 else fallback

## The attach icons + busy pole live INSIDE the prompt field — the icons docked
## to its right edge, the pole a thin bar along its bottom — so the textarea
## doubles as the action bar. The old ComposerIcons row is retired.
func _make_composer_action_bar_floating() -> void:
	if prompt_text_edit == null:
		return
	_dock_button_into_textarea(attach_file_button, -100.0, -56.0)
	_dock_button_into_textarea(attach_image_button, -52.0, -8.0)
	if busy_pole != null:
		busy_pole.reparent(prompt_text_edit)
		busy_pole.anchor_left = 0.0
		busy_pole.anchor_right = 1.0
		busy_pole.anchor_top = 1.0
		busy_pole.anchor_bottom = 1.0
		busy_pole.offset_left = 10.0
		busy_pole.offset_right = -10.0
		busy_pole.offset_top = -10.0
		busy_pole.offset_bottom = -2.0
		busy_pole.visible = false
	_update_action_bar_state()

## Reparent an attach button into the prompt field, pinned to its right edge and
## vertically centered. off_left/off_right are offsets from that right edge.
func _dock_button_into_textarea(button: Button, off_left: float, off_right: float) -> void:
	if button == null or prompt_text_edit == null:
		return
	button.reparent(prompt_text_edit)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 0.5
	button.anchor_bottom = 0.5
	button.offset_left = off_left
	button.offset_right = off_right
	button.offset_top = -22.0
	button.offset_bottom = 22.0
	button.visible = false

func _tr(key: String, args: Array = []) -> String:
	if locale_manager:
		return locale_manager.get_text(key, args)
	return key

func _apply_locale() -> void:
	if locale_manager == null:
		return
	# Conversation header actions.
	new_agent_button.tooltip_text = _tr("ui.new_chat_session")
	history_button.tooltip_text = _tr("ui.history_tooltip")
	delete_button.tooltip_text = _tr("ui.delete_conversation")
	artefacts_button.tooltip_text = _tr("ui.artefacts_tooltip")
	config_button.tooltip_text = _tr("ui.config")
	# Composer.
	send_button.tooltip_text = _tr("ui.send_tooltip")
	prompt_text_edit.placeholder_text = _tr("ui.composer_placeholder")
	attach_file_button.tooltip_text = _tr("ui.attach_file_tooltip")
	attach_image_button.tooltip_text = _tr("ui.attach_image_tooltip")
	attach_file_dialog.title = _tr("ui.attach_file_tooltip")
	attach_image_dialog.title = _tr("ui.attach_image_tooltip")
	error_ok_button.text = _tr("ui.ok")
	error_ok_button.pressed.connect(_hide_composer_error)
	# Viewer header (pane titles come from the tabs — no per-pane eyebrows).
	skills_dropdown.tooltip_text = _tr("ui.skill_tooltip")
	viewer_toggle.tooltip_text = _tr("ui.artefacts_hide")
	# History popup.
	history_search.placeholder_text = _tr("ui.history_search_placeholder")
	history_select_all_checkbox.text = _tr("ui.history_select_all")
	history_bulk_archive_button.text = _tr("ui.history_bulk_archive")
	history_bulk_delete_button.text = _tr("ui.history_bulk_delete")
	# Bulk selection is gone — rows are single-select (click to open), so hide
	# the select-all / bulk bar and keep the picker a simple list.
	history_bulk_bar.visible = false
	archived_toggle.text = _tr("ui.history_archived_closed")
	_refresh_history_menus()
	_update_delete_confirm_dialog_locale()
	_update_capability_toggles()

# --- style wrappers (logic lives in bubble_styles.gd) -----------------------

func _bubble_style(bg: Color, accent: Color) -> StyleBox:
	return _styles.bubble_style(bg, accent)

func _assistant_bubble_bg() -> Color:
	return _styles.assistant_bubble_bg()

func _user_panel_style() -> StyleBox:
	# User bubbles carry the dark background by default; assistant stays black.
	if _styles != null and _styles.user_backgrounds():
		return _styles.user_bubble_style()
	return StyleBoxEmpty.new()

func _style_role_label(label: Label, accent: Color, role_text: String) -> void:
	_styles.style_role_label(label, accent, role_text)

func _style_body_rich_text(label: RichTextLabel) -> void:
	_styles.style_body_rich_text(label)

func _pane_style(c: Color) -> StyleBoxFlat:
	return _styles.pane_style(c)

func _style_toolbar_button(button: Button, primary: bool) -> void:
	_styles.style_toolbar_button(button, primary)

func _style_toolbar_option(option: OptionButton) -> void:
	_styles.style_toolbar_option(option)

func _style_header_icon_button(button: Button) -> void:
	_styles.style_header_icon_button(button)

# --- message rendering -------------------------------------------------------

func _make_copy_button(get_text: Callable) -> Button:
	var button := Button.new()
	button.text = _tr("ui.copy")
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = _tr("ui.copy_tooltip")
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", COLOR_MUTED_TEXT)
	button.add_theme_color_override("font_hover_color", Color(0.9, 0.92, 0.96, 1.0))
	button.pressed.connect(func() -> void:
		var text: String = String(get_text.call())
		if not text.is_empty():
			DisplayServer.clipboard_set(text)
			button.text = _tr("ui.copied")
			# Same freed-capture guard as the bubble rise: a one-shot Timer
			# parented to the button dies with it if the bubble goes away.
			var t := Timer.new()
			t.one_shot = true
			t.wait_time = 1.2
			button.add_child(t)
			t.timeout.connect(func() -> void:
				if is_instance_valid(button):
					button.text = _tr("ui.copy")
			)
	)
	return button

func _make_options_button(get_text: Callable, panel: Control = null, log_id: String = "") -> Button:
	var button := Button.new()
	button.text = "⋮"
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(36, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	button.tooltip_text = _tr("ui.more_tooltip")
	var menu := PopupMenu.new()
	menu.add_item(_tr("ui.copy"), 0)
	menu.add_item("Delete", 1)
	menu.add_item("👍 Good", 2)
	menu.add_item("👎 Bad", 3)
	menu.id_pressed.connect(func(id: int) -> void:
		match id:
			0:
				var text: String = String(get_text.call())
				if not text.is_empty():
					DisplayServer.clipboard_set(text)
			1:
				_delete_message(panel, log_id)
			2, 3:
				_set_message_feedback(log_id, "up" if id == 2 else "down")
	)
	button.add_child(menu)
	button.pressed.connect(func() -> void:
		menu.position = Vector2i(int(button.get_global_position().x), int(button.get_global_position().y) + int(button.size.y))
		menu.popup()
	)
	return button

func _make_assistant_left_col(copy_getter: Callable, panel: Control, meta_getter: Callable) -> VBoxContainer:
	# The ⋮ menu hugs the left edge, vertically aligned with the text (the
	# column is top-aligned via SIZE_SHRINK_BEGIN). The info icon button lives
	# on the RIGHT side of the bubble (see _make_info_button) so short messages
	# don't leave it floating under the menu.
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var menu := _make_options_button(copy_getter, panel)
	_apply_hover_fade(menu)
	col.add_child(menu)
	return col

# 50% opacity at rest, full opacity while hovered (buttons that should stay
# quiet until the user reaches for them).
const ACTION_REST_ALPHA := 0.5

func _apply_hover_fade(button: Button) -> void:
	# One shared hover-fade implementation (ui_widgets.gd) so every quiet icon
	# fades identically.
	_get_widgets().apply_hover_fade(button, ACTION_REST_ALPHA)

func _make_info_button(meta_getter: Callable) -> Button:
	var button := Button.new()
	# Icon drawn at runtime (repo stays media-free) instead of a text glyph;
	# body-text colour so it matches the ⋮ menu button beside it.
	button.icon = _get_widgets().info_icon_texture(_styles.body_text(), 22)
	button.text = ""
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(30, 24)
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	button.tooltip_text = _tr("ui.message_info_tooltip")
	var popup := _make_info_popover()
	button.add_child(popup)
	_register_info_popover(popup)
	button.pressed.connect(func() -> void:
		if popup.visible:
			_dismiss_info_popover()
		else:
			_show_info_popover(button, popup, meta_getter))
	# Invisible until the pointer is over the message bubble (geometric hover
	# poll in _process); ignored by the mouse while hidden.
	button.modulate.a = 0.0
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return button

# --- info button hover reveal ---------------------------------------------------

var _info_hover_panel: Control = null
var _info_hover_button: Button = null

## The info icon is invisible until the pointer is over the message bubble.
## Geometric polling (not mouse_entered signals) because the bubble's text and
## buttons are separate hover targets that would otherwise cancel the bubble's
## own hover.
func _set_info_hover_target(panel: Control, button: Button) -> void:
	_info_hover_panel = panel
	_info_hover_button = button

func _process(delta: float) -> void:
	var raw_button: Variant = _info_hover_button
	var raw_panel: Variant = _info_hover_panel
	if raw_button == null or not is_instance_valid(raw_button):
		return
	if raw_panel == null or not is_instance_valid(raw_panel):
		return
	var button := raw_button as Button
	var panel := raw_panel as Control
	if button == null or panel == null:
		return
	var over := panel.get_global_rect().has_point(get_global_mouse_position())
	var target := 1.0 if over else 0.0
	if not is_equal_approx(button.modulate.a, target):
		button.modulate.a = move_toward(button.modulate.a, target, delta * 8.0)
	button.mouse_filter = Control.MOUSE_FILTER_STOP if over else Control.MOUSE_FILTER_IGNORE

# --- message info popover ------------------------------------------------------

var _info_active_popup: PopupPanel = null
var _info_blocker: ColorRect = null

## Styled card popover (same panel language as the history popup): a muted
## label / body value grid, rebuilt from the message meta on every open.
func _make_info_popover() -> PopupPanel:
	var popup := PopupPanel.new()
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.11, 0.11, 0.12, 1.0)
	panel_style.border_color = Color(0.28, 0.28, 0.32, 1.0)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(10)
	popup.add_theme_stylebox_override("panel", panel_style)
	return popup

func _register_info_popover(popup: PopupPanel) -> void:
	# The blocker guarantees at most one popover is open at a time, so a single
	# active reference is enough. tree_exiting drops it when its bubble dies,
	# so the blocker can never get stuck over a freed popup.
	popup.tree_exiting.connect(_on_info_popup_exiting.bind(popup))

func _on_info_popup_exiting(popup: PopupPanel) -> void:
	if _info_active_popup == popup:
		_info_active_popup = null
	_retract_info_blocker_if_idle()

## Clicking anywhere closes an open info popover: a transparent full-window
## blocker (raised while a popover is up) swallows the click. Control.gui_input
## is the reliable signal here — Window has none.
func _raise_info_blocker() -> void:
	if _info_blocker == null or not is_instance_valid(_info_blocker):
		_info_blocker = ColorRect.new()
		_info_blocker.color = Color(0.0, 0.0, 0.0, 0.0)
		_info_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
		_info_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_info_blocker.z_index = 120
		_info_blocker.gui_input.connect(_on_info_blocker_input)
		get_tree().root.add_child(_info_blocker)
	_info_blocker.show()

func _on_info_blocker_input(_event: InputEvent) -> void:
	_dismiss_info_popover()

func _dismiss_info_popover() -> void:
	if _info_active_popup != null and is_instance_valid(_info_active_popup) and _info_active_popup.visible:
		_info_active_popup.hide()
	_retract_info_blocker()

func _retract_info_blocker() -> void:
	if _info_blocker != null and is_instance_valid(_info_blocker):
		_info_blocker.hide()

func _retract_info_blocker_if_idle() -> void:
	if _info_active_popup == null or not is_instance_valid(_info_active_popup) or not _info_active_popup.visible:
		_retract_info_blocker()

func _show_info_popover(button: Button, popup: PopupPanel, meta_getter: Callable) -> void:
	for child in popup.get_children():
		popup.remove_child(child)
		child.queue_free()
	var margin := MarginContainer.new()
	margin.anchor_right = 1.0
	margin.anchor_bottom = 1.0
	margin.grow_horizontal = Control.GROW_DIRECTION_BOTH
	margin.grow_vertical = Control.GROW_DIRECTION_BOTH
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 10)
	popup.add_child(margin)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 5)
	margin.add_child(grid)
	for row in _format_message_meta_rows(meta_getter.call()):
		var label := Label.new()
		label.text = String(row.get("label", ""))
		label.add_theme_color_override("font_color", _styles.muted_text())
		label.add_theme_font_size_override("font_size", 12)
		grid.add_child(label)
		var value := Label.new()
		value.text = String(row.get("value", ""))
		value.add_theme_color_override("font_color", _styles.body_text())
		value.add_theme_font_size_override("font_size", 12)
		grid.add_child(value)
	var content_min := margin.get_combined_minimum_size()
	popup.size = Vector2i(int(content_min.x), int(content_min.y))
	var win_size := Vector2(1280, 720)
	var win := get_window()
	if win != null:
		win_size = win.get_visible_rect().size
	var pw := int(popup.size.x)
	var ph := int(popup.size.y)
	# Card hangs below the button, right edge aligned, clamped on-screen.
	var gx := clampi(int(button.get_global_position().x) + int(button.size.x) - pw, 8, int(win_size.x) - pw - 8)
	var gy := clampi(int(button.get_global_position().y) + int(button.size.y) + 6, 8, int(win_size.y) - ph - 8)
	popup.position = Vector2i(gx, gy)
	popup.popup()
	_info_active_popup = popup
	_raise_info_blocker()

## Label/value rows for the info popover. Every row is always present (values
## fall back to an em dash) so the card never looks half-empty. Time is the
## message's completion time; latency is a stopwatch; tokens come from the API;
## speed is derived — hence the "~" (estimated) prefix, per spec.
func _format_message_meta_rows(meta: Dictionary) -> Array:
	var rows: Array = []
	rows.append({"label": _tr("ui.info_sent"), "value": _human_time(int(meta.get("time", 0)))})
	var ms := int(meta.get("ms", 0))
	rows.append({"label": _tr("ui.info_took"), "value": ("%.2f s" % (ms / 1000.0)) if ms > 0 else "—"})
	var in_tok := int(meta.get("in_tokens", 0))
	var out_tok := int(meta.get("out_tokens", 0))
	var tot := int(meta.get("total_tokens", 0))
	rows.append({"label": _tr("ui.info_tokens"), "value": ("%d in / %d out (%d total)" % [in_tok, out_tok, tot]) if tot > 0 else "—"})
	var tps := float(meta.get("tokens_per_s", 0.0))
	rows.append({"label": _tr("ui.info_speed"), "value": ("~%.1f tok/s" % tps) if tps > 0.0 else "—"})
	return rows

const MONTH_ABBR := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

## Human-friendly timestamp: "Today, 6:00 PM" / "Yesterday, 3:24 PM" /
## "Dec 21, 2:34 PM" / "Dec 21, 2025, 2:34 PM".
func _human_time(unix: int) -> String:
	if unix <= 0:
		return "—"
	var then := Time.get_datetime_dict_from_unix_time(unix)
	var now := Time.get_datetime_dict_from_system()
	var hour := int(then.get("hour", 0))
	var h12 := hour % 12
	if h12 == 0:
		h12 = 12
	var hm := "%d:%02d %s" % [h12, int(then.get("minute", 0)), "AM" if hour < 12 else "PM"]
	var ty := int(then.get("year", 0))
	var tm := int(then.get("month", 0))
	var td := int(then.get("day", 0))
	if ty == int(now.get("year", 0)) and tm == int(now.get("month", 0)) and td == int(now.get("day", 0)):
		return "Today, " + hm
	var yest := Time.get_datetime_dict_from_unix_time(maxi(0, Time.get_unix_time_from_system() - 86400))
	if ty == int(yest.get("year", 0)) and tm == int(yest.get("month", 0)) and td == int(yest.get("day", 0)):
		return "Yesterday, " + hm
	var month: String = MONTH_ABBR[clampi(tm - 1, 0, 11)]
	if ty == int(now.get("year", 0)):
		return "%s %d, %s" % [month, td, hm]
	return "%s %d, %d, %s" % [month, td, ty, hm]

func _delete_message(panel: Control, log_id: String) -> void:
	if panel != null:
		panel.queue_free()
	if not log_id.is_empty():
		for i in _conversation_log.size():
			var item: Variant = _conversation_log[i]
			if item is Dictionary and String(item.get("id", "")) == log_id:
				_conversation_log.remove_at(i)
				break
	_update_empty_state_hint()

func _set_message_feedback(log_id: String, feedback: String) -> void:
	if log_id.is_empty():
		return
	for item in _conversation_log:
		if item is Dictionary and String(item.get("id", "")) == log_id:
			var meta: Dictionary = item.get("meta", {})
			if not (meta is Dictionary):
				meta = {}
			meta["feedback"] = feedback
			item["meta"] = meta
			break

func _make_retry_button(payload: Dictionary) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	button.tooltip_text = _tr("ui.retry_tooltip")
	if button.icon == null:
		button.text = "↻"
		button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", COLOR_ERROR_ACCENT)
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.62, 0.62, 1.0))
	var retry_payload: Dictionary = payload.duplicate(true)
	button.pressed.connect(func() -> void:
		if _request_busy:
			_set_status(_tr("ui.retry_busy"))
			return
		_retry_request(retry_payload)
	)
	return button

func _escape_bbcode(text: String) -> String:
	var cleaned: String = text
	var tag_regex := RegEx.new()
	tag_regex.compile("\\[/?(?:font_size|color|b|i|u)(?:=[^\\]]+)?\\]")
	cleaned = tag_regex.sub(cleaned, "", true)
	return cleaned.replace("[", "[lb]").replace("]", "[rb]")

func _apply_inline_markdown(line: String) -> String:
	var formatted: String = _escape_bbcode(line)
	# Markdown links [text](url) -> clickable bbcode links (escaped brackets
	# became [lb]/[rb], so match that shape and rebuild a [url] tag).
	var link_regex := RegEx.new()
	link_regex.compile("\\[lb\\]([^\\n]*?)\\[rb\\]\\(([^ )\\n]+)\\)")
	formatted = link_regex.sub(formatted, "[url=$2]$1[/url]", true)
	var bold_regex := RegEx.new()
	bold_regex.compile("\\*\\*(.+?)\\*\\*")
	formatted = bold_regex.sub(formatted, "[b]$1[/b]", true)
	var code_regex := RegEx.new()
	code_regex.compile("`([^`]+)`")
	formatted = code_regex.sub(formatted, "[color=#9cdcfe]$1[/color]", true)
	var italic_regex := RegEx.new()
	italic_regex.compile("\\*([^*\\n]+?)\\*")
	formatted = italic_regex.sub(formatted, "[i]$1[/i]", true)
	return formatted

# Segment parsing lives in completion_segments.gd; the chat shows body/code and
# routes thinking + tool segments to the debug log (never the chat text).
var _segments := CompletionSegments.new()

func _split_assistant_segments(text: String) -> Array:
	return _segments.split_segments(text)

func _sanitize_assistant_display_text(text: String) -> String:
	return ai_handler.sanitize_display_text(text) if ai_handler else text

func _populate_assistant_content(container: VBoxContainer, text: String, is_error: bool = false, name_prefix: String = "") -> void:
	for child in container.get_children():
		child.queue_free()
	if is_error:
		container.add_child(_make_body_rich_label("[color=#ff8a8a]%s[/color]" % _escape_bbcode(text)))
		return
	var prefixed := false
	for segment in _split_assistant_segments(text):
		if not segment is Dictionary:
			continue
		var segment_type: String = String(segment.get("type", "body"))
		var content: String = String(segment.get("content", ""))
		if content.is_empty():
			continue
		match segment_type:
			"thinking", "tool_calls", "tool_results":
				# Debug-only: tool/thinking output never enters the chat.
				_append_tool_log(content)
			"code":
				container.add_child(_make_collapsible_detail_block(
					_tr("ui.code_block_label"), content,
					_tr("ui.code_block_show"), _tr("ui.code_block_hide"),
					_format_tool_detail_bbcode,
					Color(0.12, 0.11, 0.15, 1.0), Color(0.34, 0.3, 0.42, 1.0),
					content, true
				))
			_:
				var body_bbcode := _format_body_bbcode(_sanitize_assistant_display_text(content))
				if not prefixed and not name_prefix.is_empty():
					body_bbcode = name_prefix + body_bbcode
					prefixed = true
				container.add_child(_make_body_rich_label(body_bbcode))

func _make_body_rich_label(bbcode: String) -> RichTextLabel:
	var label := RichTextLabel.new()
	_style_body_rich_text(label)
	label.text = bbcode
	# Clickable links inside chat messages open via the browser handler.
	if not label.meta_clicked.is_connected(_web_open):
		label.meta_clicked.connect(_web_open)
	return label

func _make_collapsible_detail_block(
	block_label: String, detail_text: String, show_key: String, hide_key: String,
	format_fn: Callable, bg_color: Color, border_color: Color,
	copy_source: String = "", use_bbcode: bool = true
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = bg_color
	panel_style.border_color = border_color
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 8
	panel_style.content_margin_right = 8
	panel_style.content_margin_top = 6
	panel_style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", panel_style)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)
	var preview_text: String = detail_text
	if format_fn.is_valid():
		preview_text = format_fn.call(detail_text)
	var line_count: int = maxi(1, preview_text.split("\n", false).size())
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(header)
	var toggle := Button.new()
	toggle.text = _tr(show_key, [line_count])
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.flat = true
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.add_theme_font_size_override("font_size", 12)
	toggle.add_theme_color_override("font_color", Color(0.72, 0.76, 0.86, 1.0))
	toggle.add_theme_color_override("font_hover_color", Color(0.9, 0.92, 0.96, 1.0))
	header.add_child(toggle)
	if not copy_source.is_empty():
		header.add_child(_make_copy_button(func() -> String: return copy_source))
	var formatted: String = format_fn.call(detail_text) if format_fn.is_valid() else detail_text
	var body: Control = null
	if use_bbcode:
		var rl := RichTextLabel.new()
		_style_body_rich_text(rl)
		rl.visible = false
		rl.text = formatted
		vbox.add_child(rl)
		body = rl
	else:
		var lb := Label.new()
		lb.visible = false
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.add_theme_font_size_override("font_size", 12)
		lb.add_theme_color_override("font_color", Color(0.78, 0.82, 0.9, 1.0))
		lb.text = formatted
		vbox.add_child(lb)
		body = lb
	toggle.pressed.connect(func() -> void:
		body.visible = not body.visible
		toggle.text = _tr(hide_key) if body.visible else _tr(show_key, [line_count])
		if body.visible and _follow_chat_scroll:
			call_deferred("_scroll_to_bottom", false)
	)
	return panel

func _format_tool_detail_bbcode(text: String) -> String:
	var display: String = _summarize_tool_content_for_display(text)
	display = display.replace("[/code]", "[lb]/code]")
	return "[code]%s[/code]" % display

func _summarize_tool_content_for_display(text: String) -> String:
	var trimmed: String = text.strip_edges()
	if trimmed.length() > 5000:
		return "%s\n\n... (%d chars truncated)" % [trimmed.substr(0, 5000), trimmed.length() - 5000]
	return trimmed

func _format_body_bbcode(text: String) -> String:
	var lines: PackedStringArray = text.split("\n")
	var output: PackedStringArray = []
	var list_number_regex := RegEx.new()
	list_number_regex.compile("^(\\d+)\\.\\s+(.*)$")
	for line in lines:
		var trimmed: String = line.strip_edges()
		if trimmed.begins_with("### Step "):
			output.append("")
			output.append("[font_size=13][color=#9cdcfe][b]%s[/b][/color][/font_size]" % _escape_bbcode(trimmed.substr(3).strip_edges()))
			output.append("[color=#3a3f4a]────────────────[/color]")
			continue
		if trimmed.begins_with("### Tool results") or trimmed.begins_with("### Tool parse warning"):
			continue
		if trimmed.begins_with("### "):
			output.append("[font_size=13][color=#aeb6c8][b]%s[/b][/color][/font_size]" % _escape_bbcode(trimmed.substr(4)))
			continue
		if trimmed.begins_with("---"):
			output.append("[color=#3a3f4a]────────────────[/color]")
			continue
		if trimmed.is_empty():
			output.append("")
			continue
		if _is_jsonish_line(trimmed):
			continue
		if trimmed.begins_with("|"):
			if _is_table_separator_row(trimmed):
				continue
			output.append(_format_table_row_bbcode(trimmed))
			continue
		if trimmed.begins_with("✅") or trimmed.begins_with("✓"):
			output.append("[color=#7dcea0][b]%s[/b][/color]" % _apply_inline_markdown(trimmed))
			continue
		if trimmed.begins_with("❌") or trimmed.begins_with("✗"):
			output.append("[color=#ff8a8a][b]%s[/b][/color]" % _apply_inline_markdown(trimmed))
			continue
		var list_match := list_number_regex.search(trimmed)
		if list_match:
			output.append("[color=#7a8294]%s.[/color] %s" % [list_match.get_string(1), _apply_inline_markdown(list_match.get_string(2))])
			continue
		if trimmed.begins_with("- ") or trimmed.begins_with("* "):
			output.append("  [color=#7a8294]•[/color] %s" % _apply_inline_markdown(trimmed.substr(2)))
			continue
		output.append(_apply_inline_markdown(line))
	return "\n".join(output)

func _is_jsonish_line(line: String) -> bool:
	return CompletionSegments.is_jsonish_line(line)

func _is_table_separator_row(line: String) -> bool:
	var stripped: String = line.replace("|", "").replace("-", "").replace(":", "").strip_edges()
	return stripped.is_empty()

func _format_table_row_bbcode(line: String) -> String:
	var cells: PackedStringArray = []
	for part in line.split("|"):
		var cell: String = part.strip_edges()
		if not cell.is_empty():
			cells.append(_apply_inline_markdown(cell))
	if cells.is_empty():
		return _apply_inline_markdown(line)
	return "[font_size=12][color=#c5cad6]%s[/color][/font_size]" % "  │  ".join(cells)

func _append_user_message(text: String, attachments: Array = [], queued: bool = false) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _user_panel_style())
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	row.add_child(vbox)
	if queued:
		var queued_badge := Label.new()
		queued_badge.text = _tr("ui.message_queued_badge")
		queued_badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		queued_badge.add_theme_font_size_override("font_size", 11)
		queued_badge.add_theme_color_override("font_color", Color(0.78, 0.82, 0.95, 1.0))
		vbox.add_child(queued_badge)
	if not attachments.is_empty():
		var attach_row := HBoxContainer.new()
		attach_row.add_theme_constant_override("separation", 6)
		for item in attachments:
			if not item is Dictionary:
				continue
			var chip := Label.new()
			var kind: String = String(item.get("kind", ""))
			var name: String = String(item.get("name", "file"))
			chip.text = "🖼 %s" % name if kind == "image" else "📎 %s" % name
			chip.add_theme_font_size_override("font_size", 11)
			chip.add_theme_color_override("font_color", Color(0.72, 0.78, 0.9, 1.0))
			attach_row.add_child(chip)
		vbox.add_child(attach_row)
	var body := RichTextLabel.new()
	_style_body_rich_text(body)
	body.text = _escape_bbcode(text)
	vbox.add_child(body)
	# Labels on: the user label sits hard right of the text (text -> label).
	if _show_message_names():
		var role_label := Label.new()
		_style_role_label(role_label, COLOR_USER_ACCENT, _tr("ui.role_you"))
		role_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(role_label)
	_add_message_bubble(panel, true, true)
	if not _log_suppressed:
		_conversation_log.append(MessageModel.make_entry("user", MessageModel.text_envelope(text), _conversation_log.size()))

func _begin_assistant_message() -> void:
	_discard_pending_assistant()
	_current_agent_log_text = ""
	_active_copy_source = ""
	_active_assistant_panel = PanelContainer.new()
	_active_assistant_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_active_assistant_panel.add_theme_stylebox_override("panel", _bubble_style(_assistant_bubble_bg(), COLOR_ASSISTANT_ACCENT))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_active_assistant_panel.add_child(vbox)
	var head_row := HBoxContainer.new()
	head_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_row.add_theme_constant_override("separation", 6)
	vbox.add_child(head_row)
	if _show_message_names():
		# Labels on: the assistant label sits hard left of everything.
		var name_label := Label.new()
		_style_role_label(name_label, COLOR_ASSISTANT_ACCENT, _assistant_role_text())
		name_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head_row.add_child(name_label)
	var left_col := _make_assistant_left_col(
		func() -> String: return _active_copy_source,
		_active_assistant_panel,
		func() -> Dictionary: return _last_query_meta)
	head_row.add_child(left_col)
	_active_role_row = head_row
	_active_content_body = VBoxContainer.new()
	_active_content_body.visible = false
	_active_content_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_active_content_body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_active_content_body.add_theme_constant_override("separation", 8)
	head_row.add_child(_active_content_body)
	# The info icon button sits on the RIGHT edge of the bubble (top-aligned),
	# invisible until the pointer is over the message bubble.
	var info_btn := _make_info_button(func() -> Dictionary: return _last_query_meta)
	head_row.add_child(info_btn)
	_set_info_hover_target(_active_assistant_panel, info_btn)
	_add_message_bubble(_active_assistant_panel, false, true)

func _finish_assistant_message(text: String, is_error: bool = false) -> void:
	_active_copy_source = text
	if _active_content_body:
		_active_content_body.visible = true
		_populate_assistant_content(_active_content_body, text, is_error)
	if is_error and _active_assistant_panel:
		_active_assistant_panel.add_theme_stylebox_override("panel", _bubble_style(Color(0.24, 0.12, 0.12, 1.0), COLOR_ERROR_ACCENT))
		if not _last_request_payload.is_empty() and _active_role_row:
			var retry_button: Button = _make_retry_button(_last_request_payload)
			_active_role_row.add_child(retry_button)
			_active_role_row.move_child(retry_button, 1)
	_reset_active_assistant_refs()
	_scroll_to_bottom(false)

func _reset_active_assistant_refs() -> void:
	_active_assistant_panel = null
	_active_role_row = null
	_active_content_body = null

func _discard_pending_assistant() -> void:
	# Drop an in-progress bubble without keeping it (used when a request
	# reroutes, e.g. the about response goes to the markdown pane). The busy
	# strip is a singleton — hidden by _reset, never freed here.
	if _active_assistant_panel != null and is_instance_valid(_active_assistant_panel):
		_active_assistant_panel.queue_free()
	_reset_active_assistant_refs()

func _append_assistant_message_static(text: String, is_error: bool = false, retry_payload: Dictionary = {}) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var accent: Color = COLOR_ERROR_ACCENT if is_error else COLOR_ASSISTANT_ACCENT
	var bg: Color = Color(0.24, 0.12, 0.12, 1.0) if is_error else _assistant_bubble_bg()
	panel.add_theme_stylebox_override("panel", _bubble_style(bg, accent))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)
	var head := HBoxContainer.new()
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_constant_override("separation", 8)
	vbox.add_child(head)
	if _show_message_names():
		var role_label := Label.new()
		_style_role_label(role_label, accent, _assistant_role_text())
		role_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(role_label)
	var copy_text: String = text
	var menu_btn := _make_options_button(func() -> String: return copy_text, panel)
	_apply_hover_fade(menu_btn)
	head.add_child(menu_btn)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	head.add_child(body)
	_populate_assistant_content(body, text, is_error)
	if is_error and not retry_payload.is_empty():
		head.add_child(_make_retry_button(retry_payload))
	_add_message_bubble(panel, false, true)
	if is_error:
		_error_panels.append(panel)
	_update_empty_state_hint()
	_scroll_to_bottom(false)
	if not _log_suppressed:
		for entry in _split_assistant_log_entries(text):
			_conversation_log.append(entry)
			if entry.get("role", "") == "assistant":
				panel.set_meta("log_id", entry["id"])

func _restore_chat_from_history() -> void:
	_log_suppressed = true
	_restore_chat_from_history_inner()
	_log_suppressed = false

func _restore_chat_from_history_inner() -> void:
	if chat_history == null:
		return
	_clear_conversation()
	for message in chat_history.get_active_messages():
		if message is Dictionary:
			var role: String = String(message.get("role", ""))
			var content: String = String(message.get("content", ""))
			if role == "user":
				_append_user_message(content)
			elif role == "assistant":
				var retry_payload: Dictionary = message.get("retry_payload", {})
				if retry_payload is Dictionary:
					_append_assistant_message_static(content, bool(message.get("is_error", false)), retry_payload)
				else:
					_append_assistant_message_static(content, bool(message.get("is_error", false)))
	_scroll_to_bottom(false)

# --- request flow -----------------------------------------------------------

func _build_request_payload(provider_id: String, api_prompt: String, options: Dictionary) -> Dictionary:
	var stored_options: Dictionary = options.duplicate(true)
	stored_options.erase("conversation_messages")
	return {"provider_id": provider_id, "api_prompt": api_prompt, "options": stored_options}

func _retry_request(payload: Dictionary) -> void:
	if payload.is_empty():
		_set_status(_tr("ui.retry_unavailable"))
		return
	var provider_id: String = String(payload.get("provider_id", ""))
	var api_prompt: String = String(payload.get("api_prompt", ""))
	if provider_id.is_empty() or api_prompt.is_empty():
		_set_status(_tr("ui.retry_unavailable"))
		return
	if chat_history and chat_history.has_method("remove_last_message"):
		var removed: Dictionary = chat_history.remove_last_message()
		if not removed.is_empty():
			var role: String = String(removed.get("role", ""))
			var was_error: bool = bool(removed.get("is_error", false))
			if role != "assistant" or not was_error:
				chat_history.add_message(role, String(removed.get("content", "")), was_error, removed.get("attachments", []), removed.get("retry_payload", {}))
	var children: Array = messages_container.get_children()
	if not children.is_empty():
		(children[children.size() - 1] as Node).queue_free()
	_last_request_payload = payload.duplicate(true)
	var options: Dictionary = payload.get("options", {}).duplicate(true)
	if chat_history:
		options["conversation_messages"] = chat_history.get_active_messages()
	options["provider_id"] = provider_id
	if not options.has("model_id"):
		options["model_id"] = String(payload.get("model_id", ""))
	_begin_assistant_message()
	_set_request_busy(true)
	ai_handler.query_provider(provider_id, api_prompt, options)

func _get_query_options() -> Dictionary:
	var caps: Dictionary = _get_selected_capabilities()
	return {
		"include_context": true,
		"enable_thinking": bool(config_manager.get_setting("enable_thinking", true)) and bool(caps.get("thinking", false)),
		"enable_vision": _vision_enabled(),
		"max_agent_steps": config_manager.get_setting("agent_max_steps", 24),
		"context_depth": config_manager.get_setting("context_depth", "intermediate"),
		# JO chat is conversational; the editor agent loop stays opt-in.
		"agent_mode": false,
	}

func _on_send_button_pressed() -> void:
	if _query_error_active:
		_on_error_retry()
		return
	var prompt: String = prompt_text_edit.text.strip_edges()
	if _request_busy and prompt.is_empty() and _pending_attachments.is_empty():
		_cancel_current_request()
		return
	if prompt.is_empty() and _pending_attachments.is_empty():
		_set_status(_tr("ui.status_write_prompt"))
		return
	if _handle_slash_command(prompt):
		prompt_text_edit.clear()
		return
	var provider_id: String = String(config_manager.get_active_model_selection().get("provider_id", ""))
	var model_id: String = String(config_manager.get_active_model_selection().get("model_id", ""))
	if provider_id.is_empty() or model_id.is_empty():
		_set_status(_tr("ui.status_enable_provider"))
		return
	config_manager.set_active_model_selection(provider_id, model_id)
	var image_count: int = ComposerAttachments.get_image_attachments(_pending_attachments).size()
	if image_count > 0 and not _vision_enabled():
		_set_status(_tr("ui.vision_required_for_images"))
		return
	var attachments_copy: Array = _pending_attachments.duplicate(true)
	var api_prompt: String = prompt
	if api_prompt.is_empty() and not attachments_copy.is_empty():
		api_prompt = _tr("ui.analyze_attachments_prompt")
	chat_history.add_message("user", api_prompt, false, attachments_copy)
	if _introductions_mode:
		_intro_user_msgs += 1
	var will_queue: bool = _request_busy
	_append_user_message(prompt, attachments_copy, will_queue)
	prompt_text_edit.clear()
	_hide_autocomplete()
	_hide_onscreen_keyboard()
	var options: Dictionary = _get_query_options()
	options["model_id"] = model_id
	options["provider_id"] = provider_id
	options["message_attachments"] = attachments_copy
	if mention_resolver:
		var attached: String = mention_resolver.build_attached_context(prompt)
		var file_block: String = ComposerAttachments.build_file_context_block(attachments_copy)
		if not file_block.is_empty():
			attached = (attached + "\n\n" + file_block) if not attached.is_empty() else file_block
		options["attached_context"] = attached
	if chat_history:
		options["conversation_messages"] = chat_history.get_active_messages()
	_clear_pending_attachments()
	_refresh_history_ui()
	_last_request_payload = _build_request_payload(provider_id, api_prompt, options)
	if _request_busy:
		ai_handler.query_provider(provider_id, api_prompt, options)
		_update_queue_status()
		return
	_begin_assistant_message()
	_set_request_busy(true)
	ai_handler.query_provider(provider_id, api_prompt, options)

func _cancel_current_request() -> void:
	if ai_handler:
		ai_handler.cancel_current_request()
	_sync_request_ui_state()

func _sync_request_ui_state() -> void:
	var handler_busy: bool = ai_handler.is_busy() if ai_handler else false
	_set_request_busy(handler_busy)
	if not handler_busy:
		_set_status("")

func _set_request_busy(busy: bool) -> void:
	_request_busy = busy
	_update_request_ui_state()

func _update_request_ui_state() -> void:
	if _query_error_active:
		send_button.tooltip_text = _query_error_message
	elif _request_busy:
		send_button.tooltip_text = _tr("ui.stop_tooltip")
	else:
		send_button.tooltip_text = _tr("ui.send_tooltip")
	send_button.disabled = false
	_update_action_bar_state()
	_update_queue_status()
	_update_send_pulse()
	# The voice avatar's "speaking" spin tracks the reply lifecycle, not the
	# FSM phase (which barely moves in talk mode).
	_update_voice_avatar_mood()

## Speaking animation: busy spin while a reply is in flight in voice mode;
## idle otherwise. Driven by request-busy changes so it reacts immediately.
func _update_voice_avatar_mood() -> void:
	if _voice_avatar != null and _voice_avatar.has_method("set_mood"):
		_voice_avatar.set_mood("busy" if _request_busy and _voice_mode_active else "idle")

func _update_action_bar_state() -> void:
	# The Thinking strip is retired — the busy pole (a thin bar inside the prompt
	# field) is the only busy cue. The attach icons show only when idle, the
	# field is empty and no error is up; they hide once typing starts.
	var error_visible := error_strip != null and error_strip.visible
	var prompt_empty := prompt_text_edit == null or prompt_text_edit.text.strip_edges().is_empty()
	var icons_on := (not _request_busy) and prompt_empty and not error_visible and not _introductions_mode
	if attach_file_button != null:
		attach_file_button.visible = icons_on
	if attach_image_button != null:
		attach_image_button.visible = icons_on
	if busy_pole != null:
		busy_pole.visible = _request_busy and not error_visible
	if composer_icons != null:
		# The action row above the field carries the voice controls (spectrum +
		# talk toggle); voice mode keeps them on screen even while busy. The
		# introductions phase hides them entirely (chat + basic composer only).
		composer_icons.visible = ((not _request_busy) or _voice_mode_active) and not _introductions_mode

func _update_queue_status() -> void:
	var queue_size: int = ai_handler.get_queue_size() if ai_handler else 0
	if queue_size > 0 and _request_busy:
		_set_status(_tr("ui.status_busy_and_queued", [queue_size]))
	elif queue_size > 0:
		_set_status(_tr("ui.status_queued", [queue_size]))
	elif not _request_busy:
		_set_status("")

func _dispatch_queued_request(_user_prompt: String, _options: Dictionary) -> void:
	_begin_assistant_message()
	_set_request_busy(true)

func _on_request_dequeued(user_prompt: String, options: Dictionary) -> void:
	_dispatch_queued_request(user_prompt, options)

func _on_query_started(provider_id: String) -> void:
	_set_request_busy(true)
	_set_status(_tr("ui.status_querying", [config_manager.get_provider_label(provider_id)]))

func _on_agent_step_update(step: int, max_steps: int, summary: String) -> void:
	_current_request_is_agent = true
	# The handler emits locale keys for step summaries; translate them here.
	var summary_text := _tr(summary)
	if summary_text == summary:
		summary_text = ""
	_set_status(_tr("ui.status_AI_step", [step, max_steps, summary_text]))

func _on_agent_paused_for_user(_question: String) -> void:
	_set_status(_tr("ui.AI_paused_status"))
	prompt_text_edit.placeholder_text = _tr("ui.AI_paused_placeholder")

func _on_agent_log_updated(text: String, step: int, max_steps: int) -> void:
	_current_request_is_agent = true
	_current_agent_log_text = text
	_active_copy_source = text
	if _is_debug_tools():
		_tool_log_text = text
	_render_actions_pane()
	_refresh_viewer_tabs()

func _on_response_retry_attempt(attempt: int, max_attempts: int, reason: String) -> void:
	var reason_key: String = "ui.retry_reason_%s" % reason
	var reason_text: String = _tr(reason_key)
	if reason_text == reason_key:
		reason_text = reason
	_set_status(_tr("ui.status_retry", [attempt, max_attempts, reason_text]))
	_set_request_busy(true)

func _on_query_meta(meta: Dictionary) -> void:
	_last_query_meta = meta

func _on_query_completed(_success: bool, text: String) -> void:
	for panel in _error_panels:
		if is_instance_valid(panel):
			panel.queue_free()
	_error_panels.clear()
	_current_agent_log_text = ""
	_current_request_is_agent = false
	if not _success:
		# Failures (stalls, provider errors) belong in the error UX, not chat.
		_on_query_failed(text)
		return
	_clear_query_error()
	if _summary_active:
		_summary_active = false
		# The summary is a background task: parse + persist, never render.
		_apply_context_summary(text)
		_release_ui_after_terminal_event(_tr("ui.status_done"))
		_sync_request_ui_state()
		return
	if _about_active:
		_about_active = false
		# The about response belongs to the markdown pane, not a chat bubble.
		_discard_pending_assistant()
		_set_stored_about(text)
		_render_markdown_pane()
		_refresh_viewer_tabs()
		if _greeting_active:
			_greeting_active = false
			_settle_intro()
		_run_next_bootstrap()
		_release_ui_after_terminal_event(_tr("ui.status_done"))
		_sync_request_ui_state()
		return
	_finish_assistant_message(text)
	chat_history.add_message("assistant", text)
	_refresh_history_ui()
	if _introductions_mode and _intro_user_msgs >= _intro_max:
		_finish_introductions()
	if _greeting_active:
		_greeting_active = false
		_settle_intro()
		_run_next_bootstrap()
	if ai_handler and ai_handler.is_agent_paused():
		_on_agent_paused_for_user(ai_handler.get_agent_pause_question())
		_release_ui_after_terminal_event(_tr("ui.AI_paused_status"))
	else:
		prompt_text_edit.placeholder_text = _tr("ui.composer_placeholder")
		_release_ui_after_terminal_event(_tr("ui.status_done"))
	_sync_request_ui_state()

func _on_query_failed(error_message: String) -> void:
	_current_agent_log_text = ""
	_current_request_is_agent = false
	if _active_assistant_panel != null:
		_active_assistant_panel.queue_free()
	_reset_active_assistant_refs()
	if _summary_active:
		# A failed summary is silent — it must never disturb the chat.
		_summary_active = false
		_release_ui_after_terminal_event(_tr("ui.status_done"))
		_sync_request_ui_state()
		return
	if _greeting_active or _about_active:
		_greeting_active = false
		_about_active = false
		_run_next_bootstrap()
	_settle_intro()
	_show_query_error(error_message)
	_release_ui_after_terminal_event(_tr("ui.status_error"))
	_sync_request_ui_state()

func _on_query_cancelled() -> void:
	var existing: String = _current_agent_log_text.strip_edges()
	if not existing.is_empty():
		var combined: String = "%s\n\n---\n%s" % [existing, _tr("ui.request_cancelled")]
		_finish_assistant_message(combined, false)
		chat_history.add_message("assistant", combined, false)
	else:
		_finish_assistant_message(_tr("ui.request_cancelled"), false)
		chat_history.add_message("assistant", _tr("ui.request_cancelled"), false)
	_current_agent_log_text = ""
	_refresh_history_ui()
	_release_ui_after_terminal_event("")
	_sync_request_ui_state()

func _release_ui_after_terminal_event(idle_status: String) -> void:
	var queue_size: int = ai_handler.get_queue_size() if ai_handler else 0
	var handler_busy: bool = ai_handler.is_busy() if ai_handler else false
	_set_request_busy(queue_size > 0 or handler_busy)
	if not _request_busy:
		_set_status(idle_status)
	_update_queue_status()

func _on_queue_updated(_queue_size: int) -> void:
	_update_queue_status()

# --- conversation container / bubbles / scroll ------------------------------

func _add_message_bubble(panel: Control, is_user: bool = false, fill: bool = true) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gutter_a := Control.new()
	var gutter_b := Control.new()
	gutter_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if fill:
		if is_user and _user_align_right():
			panel.size_flags_horizontal = Control.SIZE_SHRINK_END
			gutter_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gutter_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		else:
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			panel.size_flags_stretch_ratio = 9.0
			gutter_a.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			gutter_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		var frac := _bubble_width_fraction()
		panel.size_flags_horizontal = Control.SIZE_SHRINK_END if is_user else Control.SIZE_SHRINK_BEGIN
		panel.custom_minimum_size.x = messages_container.size.x * frac
		if not _media_panels.has(panel):
			_media_panels.append(panel)
		gutter_a.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		gutter_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(gutter_a)
	row.add_child(panel)
	row.add_child(gutter_b)
	messages_container.add_child(row)
	panel.modulate.a = 0.0
	# Fade the bubble in through a tween OWNED by the panel: it is tied to the
	# bubble's lifetime, so a conversation reset can never leave it firing on a
	# freed capture (the old create_timer/lambda did — and the Timer-node retry
	# never fired, leaving bubbles invisible). Opacity needs no layout pass, so
	# this starts immediately and is safe.
	var fade_tween := panel.create_tween()
	fade_tween.tween_property(panel, "modulate:a", 1.0, 0.22).set_ease(Tween.EASE_OUT)

func _bubble_width_fraction() -> float:
	var win := get_window()
	var w := float(win.size.x) if win != null else 1280.0
	if w >= 1600.0:
		return 0.5
	if w >= 1000.0:
		return 0.75
	return 1.0

func _user_align_right() -> bool:
	if config_manager == null:
		return false
	return String(config_manager.get_setting("message_alignment", "left")) == "right"

func _update_empty_state_hint() -> void:
	var hint := messages_container.get_node_or_null("EmptyStateHint")
	var message_count := messages_container.get_child_count()
	if messages_container.get_node_or_null("TopSpacer") != null:
		message_count -= 1
	if message_count <= 0:
		if hint == null:
			hint = Label.new()
			hint.name = "EmptyStateHint"
			hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint.add_theme_font_size_override("font_size", 13)
			hint.add_theme_color_override("font_color", COLOR_MUTED_TEXT)
			messages_container.add_child(hint)
		hint.text = _tr("ui.empty_state_hint")
		hint.visible = true
	elif hint != null:
		hint.visible = false

func _clear_conversation() -> void:
	for child in messages_container.get_children():
		child.queue_free()
	_reset_active_assistant_refs()

func _scroll_to_bottom(force: bool = false) -> void:
	if not force and not _follow_chat_scroll:
		return
	_scroll_pending = true
	_scroll_retry_count = 0
	call_deferred("_apply_scroll_position")
	if _scroll_retry_timer:
		_scroll_retry_timer.start()

func _on_conversation_scroll_changed(_value: float) -> void:
	if _scroll_programmatic:
		return
	_follow_chat_scroll = _is_scrolled_to_bottom()
	_update_jump_button()

func _on_messages_container_resized() -> void:
	var cw := messages_container.size.x
	for entry in _user_bubble_caps:
		if entry is Array and is_instance_valid(entry[0]):
			var cap := cw * 0.75
			(entry[0] as Control).custom_minimum_size.x = minf(float(entry[1]), cap)
	for p in _media_panels:
		if is_instance_valid(p):
			(p as Control).custom_minimum_size.x = cw * _bubble_width_fraction()
	_update_chat_anchor()
	if _scroll_pending and _follow_chat_scroll:
		_apply_scroll_position()

func _on_scroll_retry_tick() -> void:
	if not _scroll_pending:
		if _scroll_retry_timer:
			_scroll_retry_timer.stop()
		return
	_apply_scroll_position()
	_scroll_retry_count += 1
	if _is_scrolled_to_bottom() or _scroll_retry_count >= 16:
		_scroll_pending = false
		if _scroll_retry_timer:
			_scroll_retry_timer.stop()

func _is_scrolled_to_bottom(threshold: float = 4.0) -> bool:
	var scroll_bar: VScrollBar = conversation_scroll.get_v_scroll_bar()
	if scroll_bar == null:
		return true
	return scroll_bar.max_value <= threshold or scroll_bar.value >= scroll_bar.max_value - threshold

func _apply_scroll_position() -> void:
	var children := messages_container.get_children()
	if children.is_empty():
		return
	_scroll_programmatic = true
	var last_child: Control = children[children.size() - 1] as Control
	if last_child:
		conversation_scroll.ensure_control_visible(last_child)
	var scroll_bar: VScrollBar = conversation_scroll.get_v_scroll_bar()
	if scroll_bar:
		scroll_bar.value = scroll_bar.max_value
		conversation_scroll.scroll_vertical = int(scroll_bar.max_value)
	_scroll_programmatic = false
	_follow_chat_scroll = _is_scrolled_to_bottom()
	_update_jump_button()

## Floating "jump to bottom" button — an overlay pinned to the bottom-right of
## the conversation pane, shown only while the chat is scrolled up. It lives on
## the scene root (never inside a layout), so it cannot reflow the panes.
func _setup_jump_to_bottom() -> void:
	if _jump_button != null:
		return
	# Built by the shared icon-button factory; the floating-pill look (soft bg,
	# border, shadow) comes through opts, so the widget stays ONE component.
	_jump_button = _get_widgets().icon_button({
		"text": "↓",
		"tooltip": _tr("ui.jump_to_bottom"),
		"size": 36,
		"font_size": 17,
		"hover": "none",
		"bg_color": Color(0.12, 0.12, 0.14, 0.82),
		"hover_bg_color": Color(0.17, 0.18, 0.22, 0.95),
		"border_color": Color(0.42, 0.52, 0.68, 0.35),
		"hover_border_color": Color(0.45, 0.56, 0.75, 0.6),
		"corner_radius": 18,
		"shadow_size": 6,
		"shadow_color": Color(0, 0, 0, 0.25),
		"font_color": Color(0.82, 0.85, 0.92, 0.92),
		"hover_font_color": Color(0.96, 0.97, 0.99, 1.0),
		"margin_lr": 0,
		"margin_tb": 0,
	})
	_jump_button.name = "JumpToBottomButton"
	_jump_button.pressed.connect(_on_jump_to_bottom_pressed)
	_jump_button.visible = false
	_jump_button.z_index = 90
	add_child(_jump_button)

func _position_jump_button() -> void:
	if _jump_button == null or conversation_scroll == null:
		return
	var area := conversation_scroll.get_global_rect()
	if area.size == Vector2.ZERO:
		return
	var s := _jump_button.custom_minimum_size
	_jump_button.global_position = Vector2(
		area.end.x - s.x - 18.0,
		area.end.y - s.y - 18.0
	)

func _update_jump_button() -> void:
	if _jump_button == null:
		return
	_position_jump_button()
	_jump_button.visible = conversation_scroll != null and not _is_scrolled_to_bottom()

func _on_jump_to_bottom_pressed() -> void:
	_scroll_to_bottom(true)

# --- role / identity helpers -------------------------------------------------

func _show_message_names() -> bool:
	return config_manager != null and bool(config_manager.get_setting("show_message_names", false))

func _assistant_role_text() -> String:
	if not _agent_display_name.is_empty():
		return _agent_display_name
	return _tr("ui.role_assistant")

func _prime_agent_identity() -> void:
	# The agent's name (context.name); fall back to the project name
	# (project.godot config/name) — never a hardcoded string. The badge and the
	# window title share this fallback, so a fresh home (no working-agent name
	# yet) still shows "JO" instead of an empty badge.
	var display_name := _agent_display_name
	if display_name.is_empty():
		display_name = String(ProjectSettings.get_setting("application/config/name", ""))
	if context_name_label != null:
		context_name_label.text = display_name
		_style_name_badge(context_name_label)
	# The window title is the agent's name; the fallback above keeps it set.
	var win := get_window()
	if win != null:
		win.title = display_name
	_refresh_top_bar_title()

## Style the agent name as a badge (rounded pill) in the top bar.
func _style_name_badge(label: Label) -> void:
	if label == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.24, 0.32, 0.9)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	label.add_theme_stylebox_override("normal", sb)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0, 1.0))

## Top bar shows context.title (falling back to the session title); hovering it
## shows context.description. Clicking the title (or the history icon) opens the
## history selector.
func _refresh_top_bar_title() -> void:
	if conversation_title == null:
		return
	var ctx: Dictionary = _context_doc.get("context", {}) if _context_doc.get("context", {}) is Dictionary else {}
	var ctx_title := String(ctx.get("title", ""))
	var fallback_title: String = chat_history.get_active_session_title() if chat_history != null else ""
	var title := ctx_title if not ctx_title.is_empty() else fallback_title
	conversation_title.text = title
	var desc := String(ctx.get("description", ""))
	conversation_title.tooltip_text = desc if not desc.is_empty() else title

func _is_debug_tools() -> bool:
	# The Tools pane is the debug log: it stays empty unless JO_DEBUG=true.
	return OS.get_environment("JO_DEBUG") == "true"

func _append_tool_log(text: String) -> void:
	if not _is_debug_tools():
		return
	_tool_log_text = _tool_log_text + "\n" + text if not _tool_log_text.is_empty() else text
	_render_actions_pane()

func _split_assistant_log_entries(text: String) -> Array:
	var out: Array = []
	var segments := _split_assistant_segments(text)
	if segments.is_empty():
		out.append(MessageModel.make_entry("assistant", MessageModel.text_envelope(text), _conversation_log.size()))
		return out
	for segment in segments:
		if not segment is Dictionary:
			continue
		if String(segment.get("type", "")) == "body":
			out.append(MessageModel.make_entry("assistant", MessageModel.text_envelope(String(segment.get("content", ""))), _conversation_log.size()))
	return out if not out.is_empty() else [MessageModel.make_entry("assistant", MessageModel.text_envelope(text), _conversation_log.size())]

# --- composer / autocomplete / attachments ----------------------------------

func _on_prompt_gui_input(event: InputEvent) -> void:
	if _keyboard_mode() == "onscreen" and _is_press_tap(event):
		_toggle_onscreen_keyboard()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if _is_paste_shortcut(key_event):
			if _try_paste_clipboard_image():
				get_viewport().set_input_as_handled()
				return
		if autocomplete_panel.visible and not _autocomplete_items.is_empty():
			if key_event.keycode in [KEY_UP, KEY_DOWN]:
				if key_event.keycode == KEY_UP:
					_autocomplete_selected = maxi(_autocomplete_selected - 1, 0)
				else:
					_autocomplete_selected = mini(_autocomplete_selected + 1, _autocomplete_buttons.size() - 1)
				_highlight_autocomplete_selection()
				get_viewport().set_input_as_handled()
				return
			if key_event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
				_apply_autocomplete_selection()
				get_viewport().set_input_as_handled()
				return
			if key_event.keycode == KEY_ESCAPE:
				_hide_autocomplete()
				get_viewport().set_input_as_handled()
				return
		if key_event.keycode != KEY_ENTER and key_event.keycode != KEY_KP_ENTER:
			return
		if key_event.shift_pressed:
			prompt_text_edit.insert_text_at_caret("\n")
			get_viewport().set_input_as_handled()
			return
		_on_send_button_pressed()
		get_viewport().set_input_as_handled()

func _on_prompt_text_changed() -> void:
	_update_autocomplete()
	_update_action_bar_state()

func _update_autocomplete() -> void:
	if composer_autocomplete == null:
		return
	var caret_line: int = prompt_text_edit.get_caret_line()
	var caret_col: int = prompt_text_edit.get_caret_column()
	_autocomplete_trigger = composer_autocomplete.detect_trigger(prompt_text_edit.text, caret_line, caret_col)
	if not bool(_autocomplete_trigger.get("active", false)):
		_hide_autocomplete()
		return
	var query: String = String(_autocomplete_trigger.get("query", ""))
	var mode: String = String(_autocomplete_trigger.get("mode", ""))
	if mode == "mention" and mention_resolver:
		_autocomplete_items = mention_resolver.search(query, locale_manager, 24)
	elif mode == "command":
		_autocomplete_items = composer_autocomplete.get_slash_suggestions(query, locale_manager, skills_manager)
	else:
		_autocomplete_items = []
	_render_autocomplete_items()

func _render_autocomplete_items() -> void:
	for child in suggestions_vbox.get_children():
		child.queue_free()
	_autocomplete_buttons.clear()
	if _autocomplete_items.is_empty():
		autocomplete_panel.visible = false
		return
	var last_category: String = ""
	for item_index in _autocomplete_items.size():
		var item: Dictionary = _autocomplete_items[item_index]
		if item is Dictionary:
			var category: String = String(item.get("category", ""))
			if category != last_category:
				var header := Label.new()
				header.text = _category_label(category)
				header.add_theme_font_size_override("font_size", 11)
				header.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 1.0))
				suggestions_vbox.add_child(header)
				last_category = category
			var row := Button.new()
			row.flat = true
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			row.focus_mode = Control.FOCUS_NONE
			row.text = "%s   %s" % [String(item.get("title", item.get("insert", ""))), String(item.get("description", ""))]
			row.add_theme_font_size_override("font_size", 12)
			row.pressed.connect(_apply_autocomplete_selection.bind(item_index))
			suggestions_vbox.add_child(row)
			_autocomplete_buttons.append(row)
	var hint := Label.new()
	hint.text = _tr("ac.hint")
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.45, 0.48, 0.55, 1.0))
	suggestions_vbox.add_child(hint)
	_autocomplete_selected = 0
	_highlight_autocomplete_selection()
	autocomplete_panel.visible = true
	_update_autocomplete_height()
	_position_autocomplete()
	call_deferred("_position_composer_trays")

func _highlight_autocomplete_selection() -> void:
	for index in _autocomplete_buttons.size():
		var button: Button = _autocomplete_buttons[index]
		var normal := StyleBoxFlat.new()
		normal.set_corner_radius_all(4)
		normal.content_margin_left = 8
		normal.content_margin_right = 8
		normal.content_margin_top = 3
		normal.content_margin_bottom = 3
		if index == _autocomplete_selected:
			normal.bg_color = Color(0.2, 0.28, 0.42, 1.0)
			button.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 1.0))
		else:
			normal.bg_color = Color(0, 0, 0, 0)
			button.add_theme_color_override("font_color", Color(0.82, 0.84, 0.88, 1.0))
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", normal)
		button.add_theme_stylebox_override("pressed", normal)

func _apply_autocomplete_selection(item_index: int = -1) -> void:
	var selected: int = item_index if item_index >= 0 else _autocomplete_selected
	if selected < 0 or selected >= _autocomplete_items.size():
		return
	var item: Dictionary = _autocomplete_items[selected]
	var insert_text: String = String(item.get("insert", ""))
	var result: Dictionary = composer_autocomplete.insert_selection(prompt_text_edit.text, _autocomplete_trigger, insert_text)
	prompt_text_edit.text = String(result.get("text", prompt_text_edit.text))
	prompt_text_edit.set_caret_line(int(result.get("caret_line", 0)))
	prompt_text_edit.set_caret_column(int(result.get("caret_col", 0)))
	_hide_autocomplete()
	prompt_text_edit.grab_focus()

func _hide_autocomplete() -> void:
	autocomplete_panel.visible = false
	autocomplete_scroll.custom_minimum_size = Vector2.ZERO
	_autocomplete_items.clear()
	_autocomplete_buttons.clear()
	_autocomplete_trigger = {}
	_autocomplete_selected = 0
	call_deferred("_position_composer_trays")

func _category_label(category: String) -> String:
	var key: String = "ac.cat.%s" % category
	var text: String = _tr(key)
	return text if text != key else category.capitalize()

func _handle_slash_command(prompt: String) -> bool:
	var parsed: Dictionary = composer_commands.try_parse(prompt)
	if not bool(parsed.get("handled", false)):
		return false
	var command: String = String(parsed.get("command", ""))
	var args: PackedStringArray = parsed.get("args", PackedStringArray())
	match command:
		"help":
			_show_system_message(_tr("cmd.help"))
		"clear":
			chat_history.clear_active_session()
			clear_inputs()
			_set_status(_tr("ui.status_chat_cleared"))
		"new":
			chat_history.create_session(_tr("ui.new_chat_session"))
			clear_inputs()
			_refresh_history_ui()
			_set_status(_tr("ui.status_new_chat"))
		"history":
			var lines: PackedStringArray = [_tr("ui.saved_chats")]
			for summary in chat_history.get_session_summaries():
				if summary is Dictionary:
					lines.append(_tr("ui.chat_entry", [summary.get("title", ""), summary.get("message_count", 0)]))
			_show_system_message("\n".join(lines))
		"skill":
			if args.is_empty():
				_show_system_message(skills_manager.get_skills_catalog_prompt())
			else:
				var skill_id: String = String(args[0])
				skills_manager.set_active_skill(skill_id)
				if skills_manager.active_skill_id == skill_id:
					config_manager.set_setting("active_skill", skill_id)
					setup_skills_dropdown()
					_show_system_message(_tr("ui.skill_active", [skill_id]))
				else:
					_show_system_message(_tr("ui.skill_not_found", [skill_id]))
		"context":
			if args.is_empty():
				_show_system_message(_tr("ui.context_depth_usage"))
			else:
				var depth: String = String(args[0]).to_lower()
				if depth in ["basic", "intermediate", "full"]:
					config_manager.set_setting("context_depth", depth)
					_show_system_message(_tr("ui.context_depth_set", [depth]))
				else:
					_show_system_message(_tr("ui.context_depth_invalid"))
		"models":
			model_catalog.refresh_all()
			_show_system_message(_tr("ui.status_refreshing_models"))
		_:
			_show_system_message(_tr("ui.unknown_command"))
	return true

func _show_system_message(text: String) -> void:
	_append_assistant_message_static(text, false)
	chat_history.add_message("assistant", text)

func clear_inputs() -> void:
	prompt_text_edit.clear()

# --- attachments -------------------------------------------------------------

func _refresh_attachments_ui() -> void:
	if attachments_vbox == null:
		return
	for child in attachments_vbox.get_children():
		child.queue_free()
	if _pending_attachments.is_empty():
		attachments_panel.visible = false
	else:
		attachments_panel.visible = true
		for index in _pending_attachments.size():
			var item: Dictionary = _pending_attachments[index]
			if not item is Dictionary:
				continue
			attachments_vbox.add_child(_make_attachment_chip(item, index))
	call_deferred("_position_composer_trays")

func _make_attachment_chip(item: Dictionary, index: int) -> PanelContainer:
	var panel := PanelContainer.new()
	# The shared chip surface (ui_widgets.gd) so every chip reads the same.
	var chip_style: StyleBoxFlat = _get_widgets().chip_style({
		"bg_color": Color(0.11, 0.13, 0.17, 1.0),
		"border_color": Color(0.28, 0.32, 0.42, 1.0),
		"border_width": 1,
		"corner_radius": 8,
		"margin": 6,
	})
	panel.add_theme_stylebox_override("panel", chip_style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	var kind: String = String(item.get("kind", ""))
	if kind == "image":
		var preview_tex: Texture2D = ComposerAttachments.create_preview_texture(item)
		if preview_tex != null:
			var preview := TextureRect.new()
			preview.custom_minimum_size = Vector2(52, 52)
			preview.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			preview.texture = preview_tex
			row.add_child(preview)
	var label := Label.new()
	label.text = String(item.get("name", "file"))
	label.custom_minimum_size.x = 72
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(0.78, 0.82, 0.92, 1.0))
	row.add_child(label)
	var remove_btn := Button.new()
	remove_btn.text = "×"
	remove_btn.flat = true
	remove_btn.focus_mode = Control.FOCUS_NONE
	remove_btn.custom_minimum_size = Vector2(20, 20)
	var captured_index: int = index
	remove_btn.pressed.connect(func() -> void:
		_remove_attachment_at(captured_index)
	)
	row.add_child(remove_btn)
	return panel

func _register_attachment(result: Dictionary, require_image: bool = false) -> bool:
	if not bool(result.get("ok", false)):
		_set_status(String(result.get("error", _tr("ui.attach_failed"))))
		return false
	if require_image and String(result.get("kind", "")) != "image":
		_set_status(_tr("ui.attach_not_image"))
		return false
	if not require_image and String(result.get("kind", "")) == "image":
		if attach_image_button.disabled:
			_set_status(_tr("ui.vision_unsupported"))
			return false
	var result_path: String = String(result.get("path", ""))
	for existing in _pending_attachments:
		if existing is Dictionary and String(existing.get("path", "")) == result_path:
			_set_status(_tr("ui.attach_duplicate"))
			return false
	_pending_attachments.append(result)
	_refresh_attachments_ui()
	return true

func _try_paste_clipboard_image() -> bool:
	var clipboard_image: Image = DisplayServer.clipboard_get_image()
	if clipboard_image == null or clipboard_image.is_empty():
		return false
	if attach_image_button.disabled:
		_set_status(_tr("ui.attach_paste_need_vision"))
		return true
	var result: Dictionary = ComposerAttachments.create_attachment_from_clipboard_image(clipboard_image)
	if not _register_attachment(result, true):
		return true
	_set_status(_tr("ui.attach_pasted"))
	prompt_text_edit.grab_focus()
	return true

func _remove_attachment_at(index: int) -> void:
	if index < 0 or index >= _pending_attachments.size():
		return
	_pending_attachments.remove_at(index)
	_refresh_attachments_ui()

func _remove_pending_images() -> void:
	var kept: Array = []
	for item in _pending_attachments:
		if item is Dictionary and String(item.get("kind", "")) != "image":
			kept.append(item)
	_pending_attachments = kept
	_refresh_attachments_ui()

func _clear_pending_attachments() -> void:
	_pending_attachments.clear()
	_refresh_attachments_ui()

func _add_attachment_from_path(path: String, as_image: bool) -> void:
	if as_image and attach_image_button.disabled:
		_set_status(_tr("ui.vision_unsupported"))
		return
	var result: Dictionary = ComposerAttachments.create_attachment_from_path(path)
	if _register_attachment(result, as_image):
		_set_status(_tr("ui.attach_added"))

func _on_attach_file_pressed() -> void:
	attach_file_dialog.popup_centered_ratio(0.6)

func _on_attach_image_pressed() -> void:
	if attach_image_button.disabled:
		_set_status(_tr("ui.vision_unsupported"))
		return
	attach_image_dialog.popup_centered_ratio(0.6)

func _on_attach_file_selected(path: String) -> void:
	_add_attachment_from_path(path, false)

func _on_attach_image_selected(path: String) -> void:
	_add_attachment_from_path(path, true)

# --- history / sessions ------------------------------------------------------

func _history_store_dir() -> String:
	# Canonical conversation store: <home>/history/<home-name>/ (e.g. .jo/history/jo).
	# The namespace follows the .jo folder's name so it tracks --home/--name.
	var home_name := AppPaths.data_root().get_file().trim_prefix(".")
	if home_name.is_empty():
		home_name = "jo"
	return AppPaths.history_dir().path_join(home_name)

func _update_history_title_ui() -> void:
	if chat_history == null:
		return
	_refresh_top_bar_title()

func _refresh_history_ui() -> void:
	if chat_history == null:
		return
	_update_history_title_ui()
	if history_popup.visible:
		_render_history_panel()
	prompt_text_edit.placeholder_text = _tr("ui.composer_placeholder")
	_update_autocomplete_styles()

func _setup_history_ui() -> void:
	_history_session_menu = PopupMenu.new()
	_history_session_menu.add_item(_tr("ui.history_menu_clear"), 0)
	_history_session_menu.add_item(_tr("ui.history_menu_delete"), 1)
	add_child(_history_session_menu)
	_history_session_menu.id_pressed.connect(_on_history_session_menu_id)
	_setup_delete_confirm_dialog()
	_refresh_history_menus()
	if more_menu != null:
		more_menu.id_pressed.connect(_on_more_menu_id)
	var shortcut := Shortcut.new()
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_N
	key_event.ctrl_pressed = true
	shortcut.events.append(key_event)
	new_agent_button.shortcut = shortcut
	history_search.text_changed.connect(_on_history_search_changed)
	archived_toggle.pressed.connect(_on_archived_toggle_pressed)
	history_popup.popup_hide.connect(_on_history_popup_hide)
	history_select_all_checkbox.toggled.connect(_on_history_select_all_toggled)
	history_bulk_archive_button.pressed.connect(_on_history_bulk_archive_pressed)
	history_bulk_delete_button.pressed.connect(_on_history_bulk_delete_pressed)

func _update_history_popup_styles() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.11, 0.11, 0.12, 1.0)
	panel_style.border_color = Color(0.28, 0.28, 0.32, 1.0)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(10)
	history_popup.add_theme_stylebox_override("panel", panel_style)
	var search_style := StyleBoxFlat.new()
	search_style.bg_color = Color(0.08, 0.08, 0.09, 1.0)
	search_style.border_color = Color(0.22, 0.22, 0.26, 1.0)
	search_style.set_border_width_all(1)
	search_style.set_corner_radius_all(8)
	search_style.content_margin_left = 10
	search_style.content_margin_right = 10
	search_style.content_margin_top = 6
	search_style.content_margin_bottom = 6
	history_search.add_theme_stylebox_override("normal", search_style)
	history_search.add_theme_font_size_override("font_size", 12)
	history_selection_label.add_theme_font_size_override("font_size", 11)
	history_selection_label.add_theme_color_override("font_color", Color(0.58, 0.62, 0.72, 1.0))
	for bulk_button in [history_bulk_archive_button, history_bulk_delete_button]:
		bulk_button.add_theme_font_size_override("font_size", 11)
	_update_history_selection_ui()

func _toggle_history_popup() -> void:
	if history_popup.visible:
		history_popup.hide()
		return
	_render_history_panel()
	# History is centre stage: large and centred on the window, not tucked
	# beside the history button.
	var win_size := Vector2(1280, 720)
	var win := get_window()
	if win != null:
		win_size = win.get_visible_rect().size
	var popup_width := clampi(int(win_size.x * 0.62), 440, 920)
	var popup_height := clampi(int(win_size.y * 0.70), 380, 780)
	history_popup.size = Vector2i(popup_width, popup_height)
	history_popup.position = Vector2i(
		int((win_size.x - popup_width) * 0.5),
		int((win_size.y - popup_height) * 0.5)
	)
	history_popup.popup()

func _clear_history_panel_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _render_history_panel() -> void:
	_clear_history_panel_children(history_list_vbox)
	_clear_history_panel_children(archived_section)
	_history_visible_session_ids.clear()
	if chat_history == null:
		_update_history_selection_ui()
		return
	var filter_text: String = history_search.text
	var summaries: Array = chat_history.get_session_summaries(filter_text, false)
	var now_ts: int = Time.get_unix_time_from_system()
	var today_items: Array = []
	var older_items: Array = []
	for summary in summaries:
		if summary is Dictionary:
			_history_visible_session_ids.append(String(summary.get("id", "")))
			if _is_same_day(int(summary.get("updated_at", 0)), now_ts):
				today_items.append(summary)
			else:
				older_items.append(summary)
	if today_items.is_empty() and older_items.is_empty():
		_add_history_empty_label(history_list_vbox, _tr("ui.history_empty"))
	else:
		if not today_items.is_empty():
			_add_history_section_header(history_list_vbox, _tr("ui.history_today"))
			for summary in today_items:
				history_list_vbox.add_child(_make_history_row(summary))
		if not older_items.is_empty():
			_add_history_section_header(history_list_vbox, _tr("ui.history_older"))
			for summary in older_items:
				history_list_vbox.add_child(_make_history_row(summary))
	var archived_items: Array = chat_history.get_archived_summaries(filter_text)
	archived_section.visible = _history_archived_open
	archived_toggle.text = _tr("ui.history_archived_open") if _history_archived_open else _tr("ui.history_archived_closed")
	if _history_archived_open:
		if archived_items.is_empty():
			_add_history_empty_label(archived_section, _tr("ui.history_archived_empty"))
		else:
			for summary in archived_items:
				_history_visible_session_ids.append(String(summary.get("id", "")))
				archived_section.add_child(_make_history_row(summary))
	_prune_history_selection()
	_update_history_selection_ui()

func _add_history_section_header(parent: VBoxContainer, text: String) -> void:
	var header := Label.new()
	header.text = text
	header.add_theme_font_size_override("font_size", 11)
	header.add_theme_color_override("font_color", Color(0.5, 0.56, 0.66, 1.0))
	parent.add_child(header)

func _add_history_empty_label(parent: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.55, 0.58, 0.64, 1.0))
	parent.add_child(label)

func _make_history_row(summary: Dictionary) -> PanelContainer:
	var session_id: String = String(summary.get("id", ""))
	var is_active: bool = chat_history.active_session_id == session_id
	var is_pinned: bool = bool(summary.get("pinned", false))
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row_style := StyleBoxFlat.new()
	row_style.set_corner_radius_all(8)
	row_style.content_margin_left = 10
	row_style.content_margin_right = 8
	row_style.content_margin_top = 8
	row_style.content_margin_bottom = 8
	if is_active:
		row_style.bg_color = Color(0.18, 0.24, 0.36, 1.0)
		row_style.border_color = Color(0.32, 0.42, 0.58, 1.0)
		row_style.set_border_width_all(1)
	elif _history_selected_ids.has(session_id):
		row_style.bg_color = Color(0.16, 0.2, 0.28, 1.0)
		row_style.border_color = Color(0.28, 0.38, 0.52, 1.0)
		row_style.set_border_width_all(1)
	else:
		row_style.bg_color = Color(0.13, 0.13, 0.15, 1.0)
	panel.add_theme_stylebox_override("panel", row_style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(row)
	var active_icon := Label.new()
	active_icon.custom_minimum_size = Vector2(14, 0)
	active_icon.text = "✓" if is_active else ""
	active_icon.add_theme_font_size_override("font_size", 12)
	active_icon.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0, 1.0))
	row.add_child(active_icon)
	# LEFT: title (1.5em) / description (1.25em) / meta (1em). RIGHT: stats.
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(left)
	var title_button := Button.new()
	title_button.flat = true
	title_button.focus_mode = Control.FOCUS_NONE
	title_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_button.text = String(summary.get("title", "Chat"))
	title_button.add_theme_font_size_override("font_size", 19)
	title_button.add_theme_color_override("font_color", Color(0.92, 0.93, 0.96, 1.0))
	title_button.pressed.connect(_activate_session.bind(session_id))
	left.add_child(title_button)
	var desc := String(summary.get("description", ""))
	if not desc.is_empty():
		var desc_label := Label.new()
		desc_label.text = desc
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.add_theme_font_size_override("font_size", 16)
		desc_label.add_theme_color_override("font_color", Color(0.78, 0.81, 0.88, 1.0))
		left.add_child(desc_label)
	var skill_id := String(summary.get("skill", ""))
	var skill_text := ""
	if not skill_id.is_empty() and skills_manager != null:
		skill_text = skills_manager.get_skill_label(skill_id)
	var meta_label := Label.new()
	var meta_text := _format_history_meta(int(summary.get("updated_at", 0)))
	meta_label.text = (skill_text + "  ·  " + meta_text) if not skill_text.is_empty() else meta_text
	meta_label.add_theme_font_size_override("font_size", 13)
	meta_label.add_theme_color_override("font_color", Color(0.55, 0.58, 0.64, 1.0))
	left.add_child(meta_label)
	# RIGHT: stats (messages, tokens).
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 2)
	stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stats)
	var msg_stat := Label.new()
	msg_stat.text = _tr("ui.history_stat_messages", [int(summary.get("message_count", 0))])
	msg_stat.add_theme_font_size_override("font_size", 13)
	msg_stat.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74, 1.0))
	msg_stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.add_child(msg_stat)
	var tok_stat := Label.new()
	tok_stat.text = _tr("ui.history_stat_tokens", [int(summary.get("token_count", 0))])
	tok_stat.add_theme_font_size_override("font_size", 13)
	tok_stat.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74, 1.0))
	tok_stat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.add_child(tok_stat)
	var menu_button := _make_history_action_button("⋯", _tr("ui.history_row_menu"))
	menu_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	menu_button.pressed.connect(_open_history_session_menu.bind(session_id, menu_button))
	row.add_child(menu_button)
	var pin_button := _make_history_action_button("📌" if is_pinned else "⌁", _tr("ui.history_row_pin"))
	pin_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pin_button.pressed.connect(_toggle_session_pin.bind(session_id, not is_pinned))
	row.add_child(pin_button)
	var archive_button := _make_history_action_button("⊡", _tr("ui.history_row_archive"))
	archive_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	archive_button.pressed.connect(_toggle_session_archive.bind(session_id, not bool(summary.get("archived", false))))
	row.add_child(archive_button)
	var delete_button := _make_history_action_button("🗑", _tr("ui.history_row_delete"))
	delete_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	delete_button.pressed.connect(_prompt_delete_session.bind(session_id))
	row.add_child(delete_button)
	# Selection hover (R8): a light veil while the card is hovered, so history
	# rows share the same hover language as the other selectable lists.
	var hover_style := row_style.duplicate()
	hover_style.bg_color = row_style.bg_color.lightened(0.05)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.mouse_entered.connect(func() -> void:
		panel.add_theme_stylebox_override("panel", hover_style))
	panel.mouse_exited.connect(func() -> void:
		panel.add_theme_stylebox_override("panel", row_style))
	panel.set_meta("history_session_id", session_id)
	return panel

## History meta line: relative age (mins/hrs/days) + always the time; the date
## is added once the session is more than 7 days old.
func _format_history_meta(updated_at: int) -> String:
	if updated_at <= 0:
		return ""
	var now_ts := Time.get_unix_time_from_system()
	var age_s := maxi(0, int(now_ts) - updated_at)
	var time_str := Time.get_time_string_from_unix_time(updated_at)
	var age_str := ""
	if age_s < 60:
		age_str = _tr("ui.history_age_mins", [maxi(1, int(age_s / 60))]) if age_s >= 60 else "%ds" % age_s
	elif age_s < 3600:
		age_str = _tr("ui.history_age_mins", [int(age_s / 60)])
	elif age_s < 86400:
		age_str = _tr("ui.history_age_hours", [int(age_s / 3600)])
	else:
		age_str = _tr("ui.history_age_days", [int(age_s / 86400)])
	if age_s > 7 * 86400:
		# Older than a week: show the date alongside the time.
		var date_str := Time.get_date_string_from_unix_time(updated_at)
		return "%s · %s · %s" % [age_str, date_str, time_str]
	return "%s · %s" % [age_str, time_str]

func _refresh_history_row_styles() -> void:
	_apply_history_row_style(history_list_vbox)
	_apply_history_row_style(archived_section)

func _apply_history_row_style(container: Node) -> void:
	for child in container.get_children():
		if child is PanelContainer:
			_style_history_row_panel(child as PanelContainer)

func _style_history_row_panel(panel: PanelContainer) -> void:
	var session_id: String = String(panel.get_meta("history_session_id", ""))
	if session_id.is_empty():
		return
	var row: HBoxContainer = null
	for child in panel.get_children():
		if child is HBoxContainer:
			row = child as HBoxContainer
			break
	if row == null:
		return
	var is_selected: bool = false
	if row.get_child_count() > 0 and row.get_child(0) is CheckBox:
		is_selected = (row.get_child(0) as CheckBox).button_pressed
	var is_active: bool = chat_history != null and chat_history.active_session_id == session_id
	var row_style := StyleBoxFlat.new()
	row_style.set_corner_radius_all(8)
	row_style.content_margin_left = 8
	row_style.content_margin_right = 6
	row_style.content_margin_top = 6
	row_style.content_margin_bottom = 6
	if is_active:
		row_style.bg_color = Color(0.18, 0.24, 0.36, 1.0)
		row_style.border_color = Color(0.32, 0.42, 0.58, 1.0)
		row_style.set_border_width_all(1)
	elif is_selected:
		row_style.bg_color = Color(0.16, 0.2, 0.28, 1.0)
		row_style.border_color = Color(0.28, 0.38, 0.52, 1.0)
		row_style.set_border_width_all(1)
	else:
		row_style.bg_color = Color(0.13, 0.13, 0.15, 1.0)
	panel.add_theme_stylebox_override("panel", row_style)

func _make_history_action_button(label_text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(24, 24)
	button.text = label_text
	button.tooltip_text = tooltip
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", Color(0.65, 0.68, 0.74, 1.0))
	return button

func _is_same_day(timestamp: int, reference_timestamp: int) -> bool:
	var a: Dictionary = Time.get_datetime_dict_from_unix_time(timestamp)
	var b: Dictionary = Time.get_datetime_dict_from_unix_time(reference_timestamp)
	return int(a.get("year", 0)) == int(b.get("year", 0)) and int(a.get("month", 0)) == int(b.get("month", 0)) and int(a.get("day", 0)) == int(b.get("day", 0))

## Activate the most recently updated (non-archived) conversation. The JO_LOAD
## test hook uses this to bring up the newest chat without knowing its id.
func _activate_latest_conversation() -> void:
	if chat_history == null:
		return
	var newest_id := ""
	var newest_at := -1
	for session in chat_history.sessions:
		if session is Dictionary and bool(session.get("archived", false)):
			continue
		var at := int(session.get("updated_at", 0))
		if at > newest_at:
			newest_at = at
			newest_id = String(session.get("id", ""))
	if not newest_id.is_empty():
		_activate_session(newest_id)

func _activate_session(session_id: String) -> void:
	if chat_history.set_active_session(session_id):
		_restore_chat_from_history()
		_refresh_history_ui()
		_set_status(_tr("ui.status_chat_loaded"))
		history_popup.hide()

func _toggle_session_pin(session_id: String, pinned: bool) -> void:
	if chat_history.pin_session(session_id, pinned):
		_render_history_panel()

func _toggle_session_archive(session_id: String, archived: bool) -> void:
	if chat_history.archive_session(session_id, archived):
		_history_selected_ids.erase(session_id)
		if chat_history.active_session_id != session_id:
			_restore_chat_from_history()
		_refresh_history_ui()
		_clear_history_selection()

func _open_history_session_menu(session_id: String, anchor: Control) -> void:
	_history_menu_session_id = session_id
	var menu_pos: Vector2 = anchor.global_position
	_history_session_menu.position = Vector2i(int(menu_pos.x), int(menu_pos.y + anchor.size.y))
	_history_session_menu.popup()

func _on_history_session_menu_id(menu_id: int) -> void:
	if _history_menu_session_id.is_empty():
		return
	match menu_id:
		0:
			if chat_history.clear_session_messages(_history_menu_session_id):
				if chat_history.active_session_id == _history_menu_session_id:
					_clear_conversation()
					_set_status(_tr("ui.status_chat_cleared"))
				_refresh_history_ui()
		1:
			_prompt_delete_session(_history_menu_session_id)

func _setup_delete_confirm_dialog() -> void:
	if _delete_confirm_dialog != null:
		return
	_delete_confirm_dialog = ConfirmationDialog.new()
	_delete_confirm_dialog.unresizable = true
	_delete_confirm_dialog.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	add_child(_delete_confirm_dialog)
	_delete_confirm_dialog.confirmed.connect(_on_delete_chat_confirmed, CONNECT_DEFERRED)
	_update_delete_confirm_dialog_locale()

func _update_delete_confirm_dialog_locale() -> void:
	if _delete_confirm_dialog == null:
		return
	_delete_confirm_dialog.title = _tr("ui.delete_chat_confirm_title")
	_delete_confirm_dialog.ok_button_text = _tr("ui.delete_chat_confirm_ok")
	_delete_confirm_dialog.cancel_button_text = _tr("ui.delete_chat_confirm_cancel")

func _refresh_history_menus() -> void:
	if _history_session_menu:
		_history_session_menu.set_item_text(0, _tr("ui.history_menu_clear"))
		_history_session_menu.set_item_text(1, _tr("ui.history_menu_delete"))
	if more_menu:
		more_menu.clear()
		more_menu.add_item(_tr("ui.clear"), 0)
		more_menu.add_item(_tr("ui.delete_chat"), 1)
		more_menu.add_item(_tr("ui.config"), 2)

func _prompt_delete_session(session_id: String) -> void:
	_prompt_delete_sessions([session_id])

func _prompt_delete_sessions(session_ids: Array) -> void:
	if chat_history == null or session_ids.is_empty():
		return
	var cleaned: Array = []
	for raw_id in session_ids:
		var session_id: String = String(raw_id).strip_edges()
		if not session_id.is_empty() and chat_history.get_session(session_id):
			cleaned.append(session_id)
	if cleaned.is_empty():
		return
	_pending_delete_session_ids = cleaned
	if _delete_confirm_dialog == null:
		_setup_delete_confirm_dialog()
	if cleaned.size() == 1:
		var title: String = chat_history.get_session_title(String(cleaned[0]))
		_delete_confirm_dialog.title = _tr("ui.delete_chat_confirm_title")
		_delete_confirm_dialog.dialog_text = _tr("ui.delete_chat_confirm_body", [title])
	else:
		_delete_confirm_dialog.title = _tr("ui.delete_chats_confirm_title")
		_delete_confirm_dialog.dialog_text = _tr("ui.delete_chats_confirm_body", [cleaned.size()])
	_delete_confirm_dialog.popup_centered()

func _prompt_delete_active_chat() -> void:
	if chat_history == null or chat_history.active_session_id.is_empty():
		return
	_prompt_delete_sessions([chat_history.active_session_id])

func _on_delete_chat_confirmed() -> void:
	var session_ids: Array = _pending_delete_session_ids.duplicate()
	_pending_delete_session_ids.clear()
	if session_ids.is_empty():
		return
	call_deferred("_execute_delete_sessions", session_ids)

func _execute_delete_sessions(session_ids: Array) -> void:
	if chat_history == null or session_ids.is_empty():
		return
	var active_before: String = chat_history.active_session_id
	var removed: int = chat_history.delete_sessions(session_ids)
	if removed <= 0:
		return
	if active_before in session_ids or chat_history.active_session_id != active_before:
		_restore_chat_from_history()
	if removed == 1:
		_set_status(_tr("ui.status_chat_deleted"))
	else:
		_set_status(_tr("ui.status_chats_deleted", [removed]))
	_refresh_history_ui()
	if history_popup.visible:
		_clear_history_selection()

func _get_selected_history_session_ids() -> Array:
	var ids: Array = []
	_collect_selected_history_ids(history_list_vbox, ids)
	_collect_selected_history_ids(archived_section, ids)
	return ids

func _collect_selected_history_ids(container: Node, ids: Array) -> void:
	for child in container.get_children():
		if not child is PanelContainer:
			continue
		var session_id: String = String(child.get_meta("history_session_id", ""))
		if session_id.is_empty():
			continue
		var row := child.get_child(0)
		if row is HBoxContainer and row.get_child_count() > 0 and row.get_child(0) is CheckBox:
			var checkbox := row.get_child(0) as CheckBox
			if checkbox.button_pressed:
				ids.append(session_id)

func _clear_history_selection() -> void:
	_history_selected_ids.clear()
	_set_visible_history_checkboxes(false)
	if history_select_all_checkbox:
		_history_ignore_select_all = true
		history_select_all_checkbox.set_pressed_no_signal(false)
		_history_ignore_select_all = false
	_update_history_selection_ui()
	_refresh_history_row_styles()

func _sync_history_selection_dict_from_ui() -> void:
	_history_selected_ids.clear()
	for session_id in _get_selected_history_session_ids():
		_history_selected_ids[String(session_id)] = true

func _set_visible_history_checkboxes(selected: bool) -> void:
	_set_container_history_checkboxes(history_list_vbox, selected)
	_set_container_history_checkboxes(archived_section, selected)

func _set_container_history_checkboxes(container: Node, selected: bool) -> void:
	for child in container.get_children():
		if not child is PanelContainer:
			continue
		var row := child.get_child(0)
		if row is HBoxContainer and row.get_child_count() > 0 and row.get_child(0) is CheckBox:
			(row.get_child(0) as CheckBox).set_pressed_no_signal(selected)

func _prune_history_selection() -> void:
	var visible_set: Dictionary = {}
	for session_id in _history_visible_session_ids:
		var normalized: String = String(session_id).strip_edges()
		if not normalized.is_empty():
			visible_set[normalized] = true
	for session_id in _history_selected_ids.keys():
		if not visible_set.has(String(session_id)):
			_history_selected_ids.erase(session_id)

func _update_history_selection_ui() -> void:
	if history_selection_label == null:
		return
	var selected_ids: Array = _get_selected_history_session_ids()
	var selected_count: int = selected_ids.size()
	_sync_history_selection_dict_from_ui()
	history_selection_label.text = _tr("ui.history_selection_count", [selected_count])
	var has_selection: bool = selected_count > 0
	if history_bulk_archive_button:
		history_bulk_archive_button.disabled = not has_selection
		history_bulk_archive_button.text = _tr("ui.history_bulk_unarchive") if _should_bulk_unarchive_selected() else _tr("ui.history_bulk_archive")
	if history_bulk_delete_button:
		history_bulk_delete_button.disabled = not has_selection
	if history_select_all_checkbox:
		var visible_count: int = _history_visible_session_ids.size()
		history_select_all_checkbox.disabled = visible_count == 0
		_sync_select_all_checkbox(selected_count, visible_count)

func _sync_select_all_checkbox(selected_count: int, visible_count: int) -> void:
	if history_select_all_checkbox == null:
		return
	_history_ignore_select_all = true
	history_select_all_checkbox.set_pressed_no_signal(visible_count > 0 and selected_count == visible_count)
	_history_ignore_select_all = false

func _should_bulk_unarchive_selected() -> bool:
	var selected_ids: Array = _get_selected_history_session_ids()
	if selected_ids.is_empty():
		return false
	for session_id in selected_ids:
		var session: Dictionary = chat_history.get_session(String(session_id))
		if session.is_empty() or not bool(session.get("archived", false)):
			return false
	return true

func _on_history_select_all_toggled(selected: bool) -> void:
	if _history_ignore_select_all:
		return
	_set_visible_history_checkboxes(selected)
	_update_history_selection_ui()

func _on_history_bulk_archive_pressed() -> void:
	var session_ids: Array = _get_selected_history_session_ids()
	if session_ids.is_empty():
		return
	var archived: bool = not _should_bulk_unarchive_selected()
	var active_before: String = chat_history.active_session_id
	var changed: int = chat_history.archive_sessions(session_ids, archived)
	if changed <= 0:
		return
	var active_changed: bool = active_before != chat_history.active_session_id
	if not active_changed:
		for session_id in session_ids:
			if String(session_id) == active_before:
				active_changed = true
				break
	if active_changed:
		_restore_chat_from_history()
	_set_status(_tr("ui.status_chats_unarchived", [changed]) if not archived else _tr("ui.status_chats_archived", [changed]))
	_refresh_history_ui()
	_clear_history_selection()

func _on_history_bulk_delete_pressed() -> void:
	var session_ids: Array = _get_selected_history_session_ids()
	if session_ids.is_empty():
		return
	_prompt_delete_sessions(session_ids)

func _on_history_search_changed(_new_text: String) -> void:
	if history_popup.visible:
		_render_history_panel()

func _on_archived_toggle_pressed() -> void:
	_history_archived_open = not _history_archived_open
	_render_history_panel()

func _on_history_popup_hide() -> void:
	_history_archived_open = false
	_history_selected_ids.clear()
	_history_visible_session_ids.clear()
	archived_section.visible = false
	archived_toggle.text = _tr("ui.history_archived_closed")
	_update_history_selection_ui()

# --- toolbar / header handlers ----------------------------------------------

func _on_new_agent_pressed() -> void:
	var replace: bool = Input.is_key_pressed(KEY_ALT)
	if replace:
		chat_history.replace_active_session(_tr("ui.new_chat_session"))
	else:
		chat_history.create_session(_tr("ui.new_chat_session"))
	_clear_conversation()
	prompt_text_edit.clear()
	_hide_autocomplete()
	_refresh_history_ui()
	_set_status(_tr("ui.status_AI_replaced") if replace else _tr("ui.status_new_chat"))
	history_popup.hide()

func _on_more_menu_id(menu_id: int) -> void:
	match menu_id:
		0:
			_on_clear_current_chat()
		1:
			_prompt_delete_active_chat()
		2:
			_open_config_dialog()

func _on_clear_current_chat() -> void:
	chat_history.clear_active_session()
	_clear_conversation()
	_refresh_history_ui()
	_set_status(_tr("ui.status_chat_cleared"))

func _on_delete_pressed() -> void:
	_prompt_delete_active_chat()

func _open_config_dialog() -> void:
	if config_dialog != null and not config_dialog.is_inside_tree():
		add_child(config_dialog)
	if config_dialog != null:
		config_dialog.open_dialog()

func _on_config_button_pressed() -> void:
	_open_config_dialog()

func _on_configuration_saved() -> void:
	# Repoint the palette first so everything below (and the visible screen)
	# picks up the newly-selected theme/palette immediately — no stale colours.
	_apply_theme()
	ai_handler.reload_from_config()
	model_catalog.refresh_all()
	skills_manager.load_skills(
		config_manager.get_skills_path(),
		String(config_manager.get_setting("active_skill", ""))
	)
	if mention_resolver:
		mention_resolver.setup(project_context, skills_manager, project_index)
		mention_resolver.rebuild_index()
	if project_index and bool(config_manager.get_setting("enable_project_index", true)):
		project_index.start_auto_sync()
	setup_skills_dropdown()
	_update_capability_toggles()
	_apply_voice_settings()
	if locale_manager:
		locale_manager.reload_locale()
	_apply_locale()
	_update_history_popup_styles()
	_setup_backdrop()
	_apply_keyboard_setting()
	_set_status(_tr("ui.status_config_saved"))

# --- on-screen keyboard (JO's built-in kid-friendly keyboard) ------------------

var _onscreen_keyboard: Control = null
var _kb_visible := false

## "device" (default) types with the tablet's own keyboard; "onscreen" suppresses
## that and raises JO's built-in keyboard instead. Applied at startup + on save.
func _keyboard_mode() -> String:
	if config_manager == null:
		return "device"
	return String(config_manager.get_setting("keyboard", "device"))

func _apply_keyboard_setting() -> void:
	if prompt_text_edit == null:
		return
	if _keyboard_mode() == "onscreen":
		# FOCUS_NONE keeps the device soft-keyboard from ever rising; a tap on the
		# prompt raises JO's own keyboard instead (see _on_prompt_gui_input).
		prompt_text_edit.focus_mode = Control.FOCUS_NONE
	else:
		prompt_text_edit.focus_mode = Control.FOCUS_ALL
		_hide_onscreen_keyboard()

func _toggle_onscreen_keyboard() -> void:
	if _kb_visible:
		_hide_onscreen_keyboard()
	else:
		_show_onscreen_keyboard()

func _show_onscreen_keyboard() -> void:
	if _keyboard_mode() != "onscreen" or _kb_visible:
		return
	_ensure_onscreen_keyboard()
	if _onscreen_keyboard == null:
		return
	_onscreen_keyboard.visible = true
	_kb_visible = true

func _hide_onscreen_keyboard() -> void:
	if not _kb_visible:
		return
	_kb_visible = false
	if _onscreen_keyboard != null:
		_onscreen_keyboard.visible = false

func _ensure_onscreen_keyboard() -> void:
	if _onscreen_keyboard != null:
		return
	var root := get_node_or_null("RootVBox") as VBoxContainer
	if root == null:
		return
	_onscreen_keyboard = preload("res://scripts/on_screen_keyboard.gd").new()
	_onscreen_keyboard.key_typed.connect(_on_kb_key_typed)
	_onscreen_keyboard.backspace_pressed.connect(_on_kb_backspace)
	_onscreen_keyboard.visible = false
	_onscreen_keyboard.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	root.add_child(_onscreen_keyboard)

func _on_kb_key_typed(ch: String) -> void:
	if prompt_text_edit == null:
		return
	prompt_text_edit.text = prompt_text_edit.text + ch
	_on_prompt_text_changed()

func _on_kb_backspace() -> void:
	if prompt_text_edit == null:
		return
	var t: String = prompt_text_edit.text
	if not t.is_empty():
		prompt_text_edit.text = t.left(t.length() - 1)
		_on_prompt_text_changed()

## A left-click / touch press — used to raise the on-screen keyboard from the prompt.
func _is_press_tap(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false

func _get_selected_capabilities() -> Dictionary:
	var entry: Dictionary = _get_selected_model_entry()
	return ModelCapabilities.get_capability_summary(
		String(entry.get("provider_id", "")),
		String(entry.get("model_id", "")),
		entry.get("capabilities", {}) if entry.get("capabilities") is Dictionary else {}
	)

func _get_selected_model_entry() -> Dictionary:
	var selection: Dictionary = config_manager.get_active_model_selection()
	return selection

## Vision is on when the setting allows it AND the selected model supports it.
func _vision_enabled() -> bool:
	if config_manager == null:
		return false
	if not bool(config_manager.get_setting("enable_vision", true)):
		return false
	return bool(_get_selected_capabilities().get("vision", false))

func _update_capability_toggles() -> void:
	var caps: Dictionary = _get_selected_capabilities()
	var vision_supported: bool = bool(caps.get("vision", false))
	if not vision_supported:
		_remove_pending_images()
	if attach_image_button:
		attach_image_button.disabled = not vision_supported
		attach_image_button.tooltip_text = _tr("ui.attach_image_unsupported") if attach_image_button.disabled else _tr("ui.attach_image_tooltip")
	_refresh_attachments_ui()

func _on_model_refresh_started() -> void:
	_set_status(_tr("ui.status_loading_models"))

func _on_model_refresh_finished() -> void:
	var reachable_now: bool = model_catalog != null and model_catalog.any_provider_reachable()
	if not reachable_now:
		# Honest footer while the server is away: chat is paused, but the
		# artefacts, history and skills all keep working.
		_set_status(_tr("ui.status_server_offline"))
	elif _status_text == _tr("ui.status_loading_models"):
		_set_status("")
	_update_composer_availability()

## The composer is only useful with a reachable server: hide the text area (and
## send) until a provider's /v1/models answers. An offline or unconfigured
## server is the default state — the composer returns once one works.
func _update_composer_availability() -> void:
	var reachable: bool = model_catalog != null and model_catalog.any_provider_reachable()
	if prompt_text_edit != null:
		prompt_text_edit.visible = reachable
	if send_button != null:
		send_button.visible = reachable

func _on_model_catalog_updated(_entries: Array) -> void:
	if model_catalog.get_entries().size() > 0 and _status_text == _tr("ui.status_loading_models"):
		_set_status("")

func _connect_index_status_signals() -> void:
	if project_index == null:
		return
	if not project_index.sync_started.is_connected(_on_index_sync_started):
		project_index.sync_started.connect(_on_index_sync_started)
	if not project_index.sync_finished.is_connected(_on_index_sync_finished):
		project_index.sync_finished.connect(_on_index_sync_finished)

func _on_index_sync_started() -> void:
	if not _request_busy:
		_set_status(_tr("ui.index_syncing"))

func _on_index_sync_finished(success: bool, _summary: Dictionary) -> void:
	if mention_resolver:
		mention_resolver.rebuild_index()
	if not _request_busy:
		_set_status(_tr("ui.index_ready") if success else _tr("ui.index_sync_failed"))

# --- skills ------------------------------------------------------------------

func setup_skills_dropdown() -> void:
	skills_dropdown.clear()
	var active_label := ""
	for skill_id in skills_manager.get_skill_ids():
		var label: String = String(skills_manager.get_skill_label(skill_id))
		if skill_id == skills_manager.active_skill_id:
			active_label = label
		# Show the full skill name (the dropdown sizes to its content); the
		# tooltip carries it too for hover.
		skills_dropdown.add_item(label)
		skills_dropdown.set_item_metadata(skills_dropdown.item_count - 1, skill_id)
		if skill_id == skills_manager.active_skill_id:
			skills_dropdown.select(skills_dropdown.item_count - 1)
	skills_dropdown.tooltip_text = active_label

## Trim a skill label for the slim top-bar dropdown (full name lives on the
## tooltip). Keeps it to a compact width without losing the identify at a glance.
func _on_skill_selected(index: int) -> void:
	var skill_id: String = String(skills_dropdown.get_item_metadata(index))
	skills_manager.set_active_skill(skill_id)
	config_manager.set_setting("active_skill", skill_id)
	_apply_skill_model()
	_bootstrap_skill_change()

func _apply_skill_model() -> void:
	var front := _active_skill_front()
	var model_spec: Variant = front.get("model", "")
	if model_spec is Dictionary:
		var provider_id: String = String(model_spec.get("provider", ""))
		var model_id: String = String(model_spec.get("model", model_spec.get("id", "")))
		if not provider_id.is_empty() and not model_id.is_empty():
			config_manager.set_active_model_selection(provider_id, model_id)
	elif model_spec is String and not String(model_spec).is_empty():
		var spec_str: String = String(model_spec).strip_edges()
		var parts := spec_str.split("/")
		if parts.size() == 2 and not config_manager.get_provider_config(parts[0]).is_empty():
			# "provider/model" — only when the prefix is a real provider id.
			config_manager.set_active_model_selection(parts[0], parts[1])
		else:
			# Bare model id (e.g. "ai/assistant" served by the default provider).
			var current_provider: String = String(config_manager.get_active_model_selection().get("provider_id", ""))
			config_manager.set_active_model_selection(current_provider, spec_str)

func _on_skill_installed_from_catalog(_skill_id: String) -> void:
	skills_manager.load_skills(
		config_manager.get_skills_path(),
		String(config_manager.get_setting("active_skill", ""))
	)
	if mention_resolver:
		mention_resolver.setup(project_context, skills_manager, project_index)
		mention_resolver.rebuild_index()
	setup_skills_dropdown()

# --- viewer / artefact panes -------------------------------------------------

var _artifacts: Array = []
var _viewer_panel: PanelContainer = null
var _viewer_toggle: Button = null
var _active_tab := "markdown"
var _tab_buttons: Dictionary = {}
var _jukebox_select: Callable = Callable()
var _jukebox_play: Callable = Callable()
var _jukebox_loaded := false
var _gallery_loaded := false
var _jukebox_rank := 99
var _tool_log_text := ""
var _last_query_meta: Dictionary = {}
var _active_request_is_agent := false
var _error_panels: Array = []

func _register_artifact(kind: String, path: String, title: String, rank: int = 0, recent: bool = false) -> void:
	var seq := _artifacts.size()
	_artifacts.append({"kind": kind, "path": path, "title": title, "rank": rank, "seq": seq, "recent": recent})
	if kind == "image" and not recent:
		_refresh_gallery()
	if kind == "model" and not recent:
		_refresh_models()
	if recent:
		_refresh_recent()
	elif kind == "audio":
		if not _jukebox_loaded or rank <= _jukebox_rank:
			_jukebox_rank = rank
			_jukebox_load(path)
	_refresh_viewer()

func _refresh_recent() -> void:
	if recent_list == null:
		return
	for child in recent_list.get_children():
		child.queue_free()
	for artifact in _artifacts:
		if not (artifact is Dictionary) or not bool(artifact.get("recent", false)):
			continue
		var kind := String(artifact.get("kind", ""))
		var path := String(artifact.get("path", ""))
		var title := String(artifact.get("title", path.get_file()))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		recent_list.add_child(row)
		if kind == "image":
			var res := _load_res(path)
			if res is Texture2D:
				var thumb := TextureRect.new()
				thumb.texture = res
				thumb.expand = true
				thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				thumb.custom_minimum_size = Vector2(96, 64)
				thumb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				thumb.mouse_filter = Control.MOUSE_FILTER_STOP
				thumb.gui_input.connect(func(event: InputEvent) -> void:
					if event is InputEventMouseButton and event.pressed:
						_open_image_lightbox(res, thumb.get_global_rect())
				)
				row.add_child(thumb)
		var label := Button.new()
		label.text = title
		label.flat = true
		label.alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 12)
		label.tooltip_text = path
		row.add_child(label)
	_refresh_viewer()

func _viewer_visible() -> bool:
	return viewer_panel != null and viewer_panel.visible

func _toggle_viewer() -> void:
	if viewer_panel == null:
		return
	viewer_panel.visible = not viewer_panel.visible
	_update_artefacts_button()

func _update_artefacts_button() -> void:
	if artefacts_button == null:
		return
	# When the pane is closed the top bar shows a 👁 to reveal it; while it is
	# open the pane's own ✕ closes it, so the top-bar button stays hidden.
	artefacts_button.visible = not _viewer_visible()
	artefacts_button.text = "👁"
	artefacts_button.tooltip_text = _tr("ui.artefacts_tooltip")

func _apply_media_visibility() -> void:
	# Chat media hides when the viewer is open (it lives in the artefact panes).
	for p in _media_panels:
		if is_instance_valid(p):
			(p as Control).visible = not _viewer_visible()

func _refresh_viewer() -> void:
	_refresh_viewer_tabs()

func _has_tab_data(key: String) -> bool:
	match key:
		"gallery":
			# Only when there are loadable images: built tiles, a declared
			# frontmatter image whose file exists, or real files in the skill's
			# folder. Declared-but-missing or empty stays hidden.
			if gallery_list != null and gallery_list.get_child_count() > 0:
				return true
			return _skill_has_real_images()
		"models":
			# Skill-conditional: only when this skill actually has models (a
			# registered tile or its frontmatter list) — never from the global
			# .jo/Models folder, so skills without models stay clean.
			if models_grid != null and models_grid.get_child_count() > 0:
				return true
			return not _active_skill_front().get("models", []).is_empty()
		"recent":
			return recent_list != null and recent_list.get_child_count() > 0
		"jukebox":
			return _jukebox_loaded
		"links":
			return links_row != null and links_row.get_child_count() > 0
		"actions":
			return not _tool_log_text.is_empty()
		"markdown":
			return markdown_text != null and not markdown_text.get_parsed_text().is_empty()
		_:
			return false

func _setup_viewer_tabs() -> void:
	if viewer_tabs == null:
		return
	for child in viewer_tabs.get_children():
		child.queue_free()
	_tab_buttons = {}
	# About is ALWAYS first and always present (no icon, i18n label). Every tab
	# is styled by the one common tab component so the bar stays aligned.
	for spec in [["markdown", _tr("ui.tab_about")], ["gallery", _tr("ui.tab_gallery")], ["models", _tr("ui.tab_models")], ["recent", _tr("ui.tab_recent")], ["jukebox", _tr("ui.tab_jukebox")], ["links", _tr("ui.tab_links")], ["actions", _tr("ui.tab_actions")]]:
		var key := String(spec[0])
		var btn := Button.new()
		btn.text = String(spec[1])
		# About has no icon — give its label 2px extra on the right so the bar
		# reads evenly beside the icon'd tabs.
		_style_viewer_tab(btn, 2.0 if key == "markdown" else 0.0)
		btn.mouse_entered.connect(func() -> void:
			_tween_modulate(btn, 1.0)
		)
		btn.mouse_exited.connect(func() -> void:
			_tween_modulate(btn, _tab_rest_alpha(key))
		)
		btn.pressed.connect(func() -> void:
			_select_tab(key)
		)
		viewer_tabs.add_child(btn)
		_tab_buttons[key] = btn
	_refresh_viewer_tabs()

## The ONE tab-bar component: every artefact tab is styled through here so the
## row is consistent (flat toggle, fixed height, vertically centred, common
## padding). `extra_right` adds a little breathing room (used by the icon-less
## About tab). Colours stay palette-neutral so they read on any theme.
func _style_viewer_tab(btn: Button, extra_right: float = 0.0) -> void:
	btn.flat = true
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 15)
	# One row, vertically aligned: shrink to content and centre so labels sit
	# on the same baseline.
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size = Vector2(0, 30)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 8
	normal.content_margin_right = 8.0 + extra_right
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate()
	hover.bg_color = Color(1, 1, 1, 0.06)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", normal)

# Unselected tabs rest at 50% opacity; the selected tab (and any hovered tab)
# is full opacity.
const TAB_REST_ALPHA := 0.5

func _tab_rest_alpha(key: String) -> float:
	return 1.0 if String(key) == _active_tab else TAB_REST_ALPHA

func _tween_modulate(ctrl: Control, target: float) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	var tw := ctrl.create_tween()
	tw.tween_property(ctrl, "modulate:a", target, 0.15)

func _select_tab(key: String) -> void:
	_active_tab = key
	_tab_chosen_by_user = true
	# Lazy gallery: images are only decoded/placed when the tab is opened, so
	# startup never pays for the folder scan until the user asks for it.
	if key == "gallery" and not _gallery_loaded:
		_scan_image_folder()
	_refresh_viewer_tabs()

var _tab_chosen_by_user := false

func _refresh_viewer_tabs() -> void:
	if viewer_tabs == null:
		return
	var visible_count := 0
	for key in _tab_buttons:
		# About is ALWAYS present (first tab), even before content arrives.
		var on := _has_tab_data(String(key)) or String(key) == "markdown"
		(_tab_buttons[key] as Button).visible = on
		if on:
			visible_count += 1
	viewer_tabs.visible = visible_count >= 1
	# Until the user picks a tab, the about (markdown) pane is the preferred
	# default — it is the first tab. Once about content exists it wins over a
	# merely-available gallery folder.
	if not _tab_chosen_by_user and _has_tab_data("markdown"):
		_active_tab = "markdown"
	elif not _has_tab_data(_active_tab):
		for key in ["markdown", "gallery", "models", "recent", "jukebox", "links", "actions"]:
			if _has_tab_data(String(key)):
				_active_tab = String(key)
				break
	var panes := {
		"gallery": gallery_pane,
		"models": models_pane,
		"recent": recent_pane,
		"jukebox": jukebox_pane,
		"links": links_pane,
		"actions": actions_pane,
		"markdown": markdown_pane,
	}
	for key in panes:
		if panes[key] != null:
			panes[key].visible = String(key) == _active_tab
	for key in _tab_buttons:
		var selected := String(key) == _active_tab
		var btn := _tab_buttons[key] as Button
		btn.button_pressed = selected
		# Selected tab full opacity; unselected rest faded (hover lifts them).
		btn.modulate.a = 1.0 if selected else TAB_REST_ALPHA
	_update_gallery_mode_visibility()
	# Keep the slideshow timer in step with what is actually on screen.
	_restart_gallery_mode_timer()

func _render_actions_pane() -> void:
	if actions_text == null:
		return
	actions_text.text = _tool_log_text

func _render_markdown_pane() -> void:
	if markdown_text == null:
		return
	var about := _get_stored_about()
	if about.is_empty():
		if _about_loading:
			# Nothing stored yet but a generation is in flight: show a pulsing
			# placeholder instead of a blank pane.
			markdown_text.text = "[color=#6a7080]···[/color]"
		else:
			markdown_text.text = ""
		return
	markdown_text.text = _format_body_bbcode(about)

var _about_loading := false
var _about_pulse_tween: Tween = null

## Show/hide the "about is generating" pulse. While loading, the markdown pane
## keeps a dimmed pulsing placeholder (or the previous text dimmed) so the user
## sees activity instead of a blank/deleted pane.
func _set_about_loading(loading: bool) -> void:
	_about_loading = loading
	if markdown_text == null:
		return
	if _about_pulse_tween != null:
		_about_pulse_tween.kill()
		_about_pulse_tween = null
	if loading:
		markdown_text.modulate.a = 0.5
		_about_pulse_tween = markdown_text.create_tween().set_loops()
		_about_pulse_tween.tween_property(markdown_text, "modulate:a", 0.9, 0.7)
		_about_pulse_tween.tween_property(markdown_text, "modulate:a", 0.5, 0.7)
	else:
		markdown_text.modulate.a = 1.0

# --- splash (delegated to splash_intro.gd) -----------------------------------

func _play_splash() -> void:
	if splash_intro == null:
		splash_intro = preload("res://scripts/splash_intro.gd").new()
		splash_intro.setup(self, config_manager)
		if not splash_intro.reveal_started.is_connected(_reveal_ui):
			splash_intro.reveal_started.connect(_reveal_ui)
	splash_intro.set_media_folders(
		String(_media_folders.get("image", "")),
		String(_media_folders.get("audio", ""))
	)
	# Centre on the whole window (resizes with it), not just the chat area.
	splash_intro.play(self, Rect2())
	# No splash image → nothing to choreograph; reveal the chrome at once.
	if not splash_intro.active:
		_reveal_ui()

func _settle_intro() -> void:
	if splash_intro != null:
		splash_intro.settle()
	# Backstop: the chrome is always revealed by settle time, even if the
	# reveal tween was cut short.
	_reveal_ui()
	_animate_to_fullscreen()

# --- backdrop (delegated to backdrop_layer.gd) -------------------------------

var _backdrop: RefCounted = null

## (Re)build the backdrop appearance layer from the current config. Called at
## startup and after a config save so toggle/folder/animation changes land live.
func _setup_backdrop() -> void:
	if config_manager == null:
		return
	if _backdrop == null:
		_backdrop = preload("res://scripts/backdrop_layer.gd").new()
		_backdrop.setup(config_manager)
	_backdrop.refresh(self)

# The launch choreography hides the chrome (RootVBox) while the splash ramps,
# then fades it in as the splash dims — nothing just "appears".
var _ui_revealed := false

## Backstop for the intro reveal: fires this long after the splash would have
## revealed the chrome, so a stuck-hidden RootVBox (splash off, or an onboarding
## path that never settles) still comes up. Idempotent with _reveal_ui.
const REVEAL_BACKSTOP_S := 2.0

func _begin_intro_hide() -> void:
	var root := get_node_or_null("RootVBox") as Control
	if root != null:
		root.modulate.a = 0.0

func _reveal_ui() -> void:
	if _ui_revealed:
		return
	_ui_revealed = true
	var root := get_node_or_null("RootVBox") as Control
	if root == null:
		return
	var tw := root.create_tween()
	tw.tween_property(root, "modulate:a", 1.0, 0.8)

# Launch goes full screen immediately: _apply_launch_window requests maximised
# mode + full content scale on the first frame; _animate_to_fullscreen
# re-asserts it as a window-manager backstop.
var _fullscreen_done := false

const FULL_SCALE_FACTOR := 2.5

# Apply the launch window before the first frame: title, full-screen mode and
# full content scale, centring. Window ownership lives here, not in main_script.
# The title starts as the project name (project.godot config/name) and is
# updated to the agent's context.name once the working agent loads
# (_prime_agent_identity) — never a hardcoded display string.
func _apply_launch_window() -> void:
	var win := get_window()
	if win == null:
		return
	win.title = String(ProjectSettings.get_setting("application/config/name", ""))
	# Full screen from the first frame — no compact start, no grow animation.
	# A very early mode set can be ignored by the window manager, so
	# _animate_to_fullscreen re-asserts it as a backstop once settled.
	win.mode = Window.MODE_MAXIMIZED
	win.content_scale_factor = FULL_SCALE_FACTOR
	win.move_to_center()

func _animate_to_fullscreen() -> void:
	if _fullscreen_done:
		return
	_fullscreen_done = true
	var win := get_window()
	if win == null:
		return
	# Backstop: the window is born maximised (display/window/size/mode), so this
	# only re-asserts the mode if a window manager ignored the launch set — it
	# never re-resizes a window that is already maximised.
	if win.mode != Window.MODE_MAXIMIZED:
		win.mode = Window.MODE_MAXIMIZED
	win.content_scale_factor = FULL_SCALE_FACTOR

# Self-update from GitHub Releases (exported builds only — see
# scripts/auto_updater.gd). start() is a no-op in the editor. The guided
# update UI is a full-screen modal (update_modal.gd): it greys out the app,
# shows the stage + an indeterminate progress bar + an elapsed timer, and on
# failure offers a calm "try again / keep using JO" choice.
var auto_updater: RefCounted = null
var _update_modal: Node = null
# True once an update has actually been announced (update_available). A failure
# before that — typically the launch check failing to reach GitHub — is logged
# and retried next launch, not shown as an alarming modal (the user may well be
# on the latest version already, with nothing to update).
var _update_announced := false
# True while a manual "Check for updates" from the settings dialog is in
# flight; its result is reported inline in the dialog instead of staying quiet.
var _manual_update_check := false

func _start_auto_updater(force: bool = false) -> void:
	if _update_modal == null:
		_update_modal = preload("res://scripts/update_modal.gd").new()
		add_child(_update_modal)
		_update_modal.setup(self, locale_manager)
		_update_modal.retry_requested.connect(_on_update_retry)
	if auto_updater == null:
		auto_updater = preload("res://scripts/auto_updater.gd").new()
		auto_updater.setup(self, config_manager)
		auto_updater.update_available.connect(_on_update_available)
		auto_updater.updating.connect(_on_update_progress)
		auto_updater.update_failed.connect(_on_update_failed)
		auto_updater.update_progress.connect(_on_update_progress_data)
		auto_updater.update_bytes_downloaded.connect(_on_update_progress_bytes)
		auto_updater.up_to_date.connect(_on_up_to_date)
		auto_updater.managed.connect(_on_update_managed)
	auto_updater.start(force)

func _on_update_available(version: String) -> void:
	_update_announced = true
	if _manual_update_check:
		_manual_update_check = false
		if config_dialog != null:
			config_dialog.set_update_check_status(_tr("update.available", [version]))
	if _update_modal != null:
		_update_modal.show_update(version)

func _on_update_progress(step: String) -> void:
	if _update_modal != null:
		_update_modal.set_stage(step)

func _on_update_progress_data(percent: float, eta_seconds: int) -> void:
	if _update_modal != null:
		_update_modal.set_progress(percent, eta_seconds)

func _on_update_progress_bytes(bytes: int) -> void:
	if _update_modal != null:
		_update_modal.set_bytes_downloaded(bytes)

func _on_update_failed(kind: String) -> void:
	if _manual_update_check:
		_manual_update_check = false
		if config_dialog != null:
			config_dialog.set_update_check_status(_tr("update.checkfailed"))
	# Only surface the modal when an update was actually found and the attempt
	# failed. A failed launch check (couldn't reach GitHub) is logged by the
	# updater and retried next launch — no alarming modal when there may be
	# nothing to update anyway.
	if _update_announced and _update_modal != null:
		_update_modal.show_error(kind)

func _on_up_to_date() -> void:
	if _manual_update_check:
		_manual_update_check = false
		if config_dialog != null:
			config_dialog.set_update_check_status(_tr("update.uptodate"))

func _on_update_managed() -> void:
	# The handoff marker: JO Hub looks after this JO's updates. Every manual
	# result is reported inline in the dialog — this one says why the check
	# stood aside instead of pretending to have checked. The automatic path
	# never emits here (it stays quiet by design), so this fires only for a
	# manual press.
	if _manual_update_check:
		_manual_update_check = false
		if config_dialog != null:
			config_dialog.set_update_check_status(_tr("update.managed"))

## The settings dialog's "Check for updates": runs the same check as launch
## (API, then the Atom-feed fallback) but reports the result inline in the
## dialog, so a failed check never leaves the operator guessing.
func _on_check_updates_requested() -> void:
	_manual_update_check = true
	if config_dialog != null:
		config_dialog.set_update_check_status(_tr("update.checking"))
	if auto_updater == null:
		# The first-ever manual press: create AND run the check forced —
		# a plain start() here would let the knob (or the hub's marker)
		# swallow the press and leave the dialog stuck on "Checking…".
		_start_auto_updater(true)
	else:
		auto_updater.start(true)

func _on_update_retry() -> void:
	if auto_updater != null:
		auto_updater.start()

# --- gallery masonry ---------------------------------------------------------

const GALLERY_COL_GAP := 6.0
const GALLERY_MIN_COL_W := 120.0
const GALLERY_MAX_COLS := 4
var _gallery_resize_timer: Timer = null
var _gallery_last_w := -1.0
var _gallery_mode_dropdown: OptionButton = null
var _gallery_mode_timer: Timer = null
var _gallery_fading := false

func _setup_gallery_mode_bar() -> void:
	if _gallery_mode_dropdown != null:
		return
	# The gallery mode dropdown lives in the COMMON tab bar (ViewerTabsRow),
	# right beside the ✕ — not on a separate line inside the pane.
	var row := viewer_toggle.get_parent() as HBoxContainer
	if row == null:
		return
	var dd := OptionButton.new()
	dd.name = "GalleryModeDropdown"
	dd.tooltip_text = _tr("ui.gallery_mode_tooltip")
	dd.focus_mode = Control.FOCUS_NONE
	dd.add_theme_font_size_override("font_size", 12)
	dd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for spec in [["manual", "ui.gallery_mode_manual"], ["auto", "ui.gallery_mode_auto"], ["fade", "ui.gallery_mode_fade"]]:
		dd.add_item(_tr(String(spec[1])))
		dd.set_item_metadata(dd.item_count - 1, String(spec[0]))
	var current := _gallery_mode()
	for i in dd.item_count:
		if String(dd.get_item_metadata(i)) == current:
			dd.select(i)
	dd.item_selected.connect(func(index: int) -> void:
		_set_gallery_mode(String(dd.get_item_metadata(index)))
	)
	row.add_child(dd)
	# Sit immediately before the ✕ so the right-hand cluster reads: … [mode] [✕].
	row.move_child(dd, viewer_toggle.get_index())
	_gallery_mode_dropdown = dd
	_restart_gallery_mode_timer()
	_update_gallery_mode_visibility()

## The mode dropdown is only meaningful for the gallery — show it just then.
func _update_gallery_mode_visibility() -> void:
	if _gallery_mode_dropdown != null:
		_gallery_mode_dropdown.visible = _active_tab == "gallery"

func _gallery_mode() -> String:
	if config_manager == null:
		return "manual"
	var mode := String(config_manager.get_setting("gallery_mode", "manual"))
	return mode if mode in ["manual", "auto", "fade"] else "manual"

func _set_gallery_mode(mode: String) -> void:
	if config_manager != null:
		config_manager.set_setting("gallery_mode", mode)
	_restart_gallery_mode_timer()

func _restart_gallery_mode_timer() -> void:
	if _gallery_mode_timer != null:
		_gallery_mode_timer.stop()
		_gallery_mode_timer.queue_free()
		_gallery_mode_timer = null
	var mode := _gallery_mode()
	if mode == "manual":
		return
	# Only animate the gallery while it is actually on screen: the gallery tab
	# must be active and no lightbox covering it. Otherwise the crossfade runs
	# behind other panes / the lightbox and the gallery "fades for no reason".
	if _active_tab != "gallery" or (_lightbox != null and _lightbox.is_open()):
		return
	_gallery_mode_timer = Timer.new()
	if mode == "auto":
		_gallery_mode_timer.wait_time = 0.03
		_gallery_mode_timer.timeout.connect(func() -> void:
			var scroll := gallery_list.get_parent() as ScrollContainer
			if scroll == null:
				return
			var max_scroll := maxi(0, gallery_list.size.y - scroll.size.y)
			if scroll.scroll_vertical >= max_scroll:
				scroll.scroll_vertical = 0
			else:
				scroll.scroll_vertical += 1
		)
	else:
		_gallery_mode_timer.wait_time = 5.0
		_gallery_mode_timer.timeout.connect(_gallery_fade_page)
	add_child(_gallery_mode_timer)
	_gallery_mode_timer.start()

func _gallery_fade_page() -> void:
	if _gallery_fading or gallery_list == null:
		return
	var scroll := gallery_list.get_parent() as ScrollContainer
	if scroll == null:
		return
	_gallery_fading = true
	var tw := scroll.create_tween()
	tw.tween_property(scroll, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		var max_scroll := maxi(0, gallery_list.size.y - scroll.size.y)
		var next := scroll.scroll_vertical + maxi(120, scroll.size.y - 20)
		scroll.scroll_vertical = 0 if next > max_scroll else next
	)
	tw.tween_property(scroll, "modulate:a", 1.0, 0.5)
	tw.tween_callback(func() -> void:
		_gallery_fading = false
	)

func _refresh_gallery() -> void:
	if gallery_list == null:
		return
	_gallery_build_cancelled = true
	var scroll := gallery_list.get_parent() as Control
	if scroll != null and not scroll.is_connected("resized", Callable(self, "_on_gallery_resized")):
		scroll.connect("resized", Callable(self, "_on_gallery_resized"))
	for child in gallery_list.get_children():
		child.queue_free()
	var images: Array = []
	for artifact in _artifacts:
		if artifact is Dictionary and String(artifact.get("kind", "")) == "image":
			images.append(artifact)
	images.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 0))
		var rb := int(b.get("rank", 0))
		if ra != rb:
			return ra < rb
		return int(a.get("seq", 0)) < int(b.get("seq", 0)))
	var avail_w := 320.0
	if gallery_list.get_parent() != null:
		avail_w = gallery_list.get_parent().size.x
	if avail_w < 80.0:
		avail_w = 320.0
	# Columns are sized to FIT the pane's current width — never more columns
	# than fit at the column minimum — so the gallery adapts to the viewer pane
	# instead of forcing it wider than the split gave it (which squeezed chat).
	var cols := clampi(int((avail_w + GALLERY_COL_GAP) / (GALLERY_MIN_COL_W + GALLERY_COL_GAP)), 1, GALLERY_MAX_COLS)
	var col_w := (avail_w - GALLERY_COL_GAP * float(cols - 1)) / float(cols)
	# Masonry: variable-height tiles packed into the shortest column so the
	# gallery stays interesting and fills the width; scrolls when tall.
	var columns: Array = []
	var col_heights: Array = []
	for c in cols:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", int(GALLERY_COL_GAP))
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# A modest minimum keeps the masonry readable while the pane is still
		# laying out (a 0-width column would show nothing until a resize fires).
		column.custom_minimum_size = Vector2(GALLERY_MIN_COL_W, 0)
		gallery_list.add_child(column)
		columns.append(column)
		col_heights.append(0.0)
	# Tiles are placed in batches (see _gallery_build_batched) so a folder
	# with 100+ pictures never uploads hundreds of textures in one frame.
	_gallery_images = images
	_gallery_columns = columns
	_gallery_col_heights = col_heights
	_gallery_col_w = col_w
	_gallery_next = 0
	_gallery_build_cancelled = false
	_gallery_build_batched()
	_gallery_last_w = avail_w

const GALLERY_BATCH := 6
var _gallery_images: Array = []
var _gallery_columns: Array = []
var _gallery_col_heights: Array = []
var _gallery_col_w := 320.0
var _gallery_next := 0
var _gallery_build_cancelled := true
var _gallery_building := false

func _gallery_build_batched() -> void:
	if _gallery_building or _gallery_build_cancelled:
		return
	if _gallery_next >= _gallery_images.size():
		return
	_gallery_building = true
	_gallery_add_next_tiles()
	_gallery_building = false
	if _gallery_next < _gallery_images.size() and not _gallery_build_cancelled:
		_gallery_schedule_batch()

func _gallery_schedule_batch() -> void:
	if get_tree() == null:
		return
	var t := get_tree().create_timer(0.0)
	t.timeout.connect(func() -> void:
		if not _gallery_build_cancelled:
			_gallery_build_batched()
	)

func _gallery_add_next_tiles() -> void:
	for i in GALLERY_BATCH:
		if _gallery_next >= _gallery_images.size():
			return
		var artifact: Dictionary = _gallery_images[_gallery_next]
		_gallery_next += 1
		var path := String(artifact.get("path", ""))
		var res := _load_gallery_thumb(path)
		if not (res is Texture2D):
			continue
		var tex_size: Vector2 = res.get_size()
		var aspect := 1.0
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			aspect = tex_size.y / tex_size.x
		# Cell matches the image aspect exactly so nothing letterboxes.
		var h := clampf(_gallery_col_w * aspect, 56.0, 900.0)
		var target := 0
		for c in _gallery_col_heights.size():
			if float(_gallery_col_heights[c]) < float(_gallery_col_heights[target]):
				target = c
		var thumb := TextureRect.new()
		thumb.texture = res
		thumb.expand = true
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.custom_minimum_size = Vector2(0, h)
		thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		thumb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		thumb.mouse_filter = Control.MOUSE_FILTER_STOP
		thumb.tooltip_text = String(artifact.get("title", ""))
		thumb.gui_input.connect(_on_gallery_thumb_input.bind(thumb, path))
		(_gallery_columns[target] as VBoxContainer).add_child(thumb)
		_gallery_col_heights[target] = float(_gallery_col_heights[target]) + h + GALLERY_COL_GAP

var _thumb_touch: Dictionary = {}

func _on_gallery_thumb_input(event: InputEvent, thumb: Control, path: String) -> void:
	var id := thumb.get_instance_id()
	# Desktop mouse: a click (press+release without drag) opens the lightbox.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_thumb_touch[id] = {"pos": mb.position, "moved": 0.0}
			else:
				var stt := _thumb_touch.get(id, {})
				_thumb_touch.erase(id)
				if not stt.is_empty() and float(stt["moved"]) < 14.0:
					_open_gallery_image(path, thumb)
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_thumb_touch[id] = {"pos": st.position, "moved": 0.0}
		else:
			var stt: Dictionary = _thumb_touch.get(id, {})
			_thumb_touch.erase(id)
			if not stt.is_empty() and float(stt["moved"]) < 14.0:
				# The lightbox shows the full-resolution image, not the thumbnail.
				_open_gallery_image(path, thumb)
	elif event is InputEventScreenDrag:
		var stt: Dictionary = _thumb_touch.get(id, {})
		if stt.is_empty():
			return
		var dr := event as InputEventScreenDrag
		var prev: Vector2 = stt["pos"]
		stt["pos"] = dr.position
		stt["moved"] = float(stt["moved"]) + absf(dr.position.y - prev.y)
		# Dragging across a thumbnail scrolls the gallery (touch pan).
		var scroll := gallery_list.get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - int(dr.position.y - prev.y))

func _on_gallery_resized() -> void:
	if gallery_list == null or gallery_list.get_parent() == null:
		return
	var w: float = (gallery_list.get_parent() as Control).size.x
	if absf(w - _gallery_last_w) < 24.0:
		return
	if _gallery_resize_timer == null:
		_gallery_resize_timer = Timer.new()
		_gallery_resize_timer.one_shot = true
		_gallery_resize_timer.timeout.connect(func() -> void:
			_refresh_gallery()
		)
		add_child(_gallery_resize_timer)
	_gallery_resize_timer.start(0.15)

# --- models ------------------------------------------------------------------

var _model_stage: Node = null
var _model_touch: Dictionary = {}

func _model_base() -> String:
	var base := String(_media_folders.get("model", "")).trim_suffix("/")
	if base.is_empty() and config_manager != null:
		# Config may not list a model folder — default to .jo/Models.
		base = config_manager.resolve_folder("./Models")
	return base

func _pretty_model_title(name: String) -> String:
	var s := ""
	for w in String(name).replace("-", " ").replace("_", " ").split(" ", false):
		var word := String(w).capitalize()
		if word.is_empty():
			continue
		s += ("" if s.is_empty() else " ") + word
	return s

func _refresh_models() -> void:
	if models_grid == null:
		return
	for child in models_grid.get_children():
		child.queue_free()
	for artifact in _artifacts:
		if not (artifact is Dictionary) or String(artifact.get("kind", "")) != "model":
			continue
		_add_model_tile(artifact)

func _add_model_tile(artifact: Dictionary) -> void:
	var path := String(artifact.get("path", ""))
	var title := String(artifact.get("title", ""))
	if title.is_empty():
		title = _pretty_model_title(path.get_file())
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 4)
	var surface: Control = _model_tile_surface(path, title)
	surface.gui_input.connect(_on_model_tile_input.bind(surface, path, title))
	tile.add_child(surface)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", COLOR_MUTED_TEXT)
	label.custom_minimum_size = Vector2(148, 0)
	tile.add_child(label)
	models_grid.add_child(tile)

## The clickable tile face: the folder's first preview image, or a calm
## placeholder card when there is none.
func _model_tile_surface(path: String, title: String) -> Control:
	var folder := path.get_base_dir() if path.get_extension() != "" else path
	var preview := _model_preview(folder)
	if preview is Texture2D:
		var thumb := TextureRect.new()
		thumb.texture = preview
		thumb.expand = true
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.custom_minimum_size = Vector2(148, 104)
		thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		thumb.mouse_filter = Control.MOUSE_FILTER_STOP
		thumb.tooltip_text = title
		thumb.modulate.a = 0.85
		thumb.mouse_entered.connect(func() -> void: _tween_modulate(thumb, 1.0))
		thumb.mouse_exited.connect(func() -> void: _tween_modulate(thumb, 0.85))
		return thumb
	var card := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05)
	sb.set_corner_radius_all(8)
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(148, 104)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.tooltip_text = title
	var icon := Label.new()
	icon.text = "🧊"
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.add_theme_font_size_override("font_size", 30)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(icon)
	return card

func _model_preview(folder: String) -> Variant:
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		return null
	var files := _list_media_files(folder, ["png", "jpg", "jpeg", "webp", "bmp"])
	if files.is_empty():
		return null
	return _load_res(String(files[0].get("path", "")))

## Click vs drag mirrors the gallery tiles: a tap (press+release, < 14px of
## movement) opens the stage; a drag pans the pane on touch screens.
func _on_model_tile_input(event: InputEvent, tile: Control, path: String, title: String) -> void:
	var id := tile.get_instance_id()
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_model_touch[id] = {"pos": mb.position, "moved": 0.0}
			else:
				var stt := _model_touch.get(id, {})
				_model_touch.erase(id)
				if not stt.is_empty() and float(stt["moved"]) < 14.0:
					_open_model_stage(path, title, tile.get_global_rect())
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_model_touch[id] = {"pos": st.position, "moved": 0.0}
		else:
			var stt: Dictionary = _model_touch.get(id, {})
			_model_touch.erase(id)
			if not stt.is_empty() and float(stt["moved"]) < 14.0:
				_open_model_stage(path, title, tile.get_global_rect())
	elif event is InputEventScreenDrag:
		var stt: Dictionary = _model_touch.get(id, {})
		if stt.is_empty():
			return
		var dr := event as InputEventScreenDrag
		var prev: Vector2 = stt["pos"]
		stt["pos"] = dr.position
		stt["moved"] = float(stt["moved"]) + absf(dr.position.y - prev.y)
		var scroll := models_grid.get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - int(dr.position.y - prev.y))

func _open_model_stage(path: String, title: String, source_rect: Rect2 = Rect2()) -> void:
	if _model_stage == null:
		_model_stage = preload("res://scripts/model_stage.gd").new()
		add_child(_model_stage)
		_model_stage.setup(self)
	_model_stage.open(path, title, source_rect, Callable())

# --- jukebox -----------------------------------------------------------------

func _make_jukebox(tracks: Array, on_track_change: Callable = Callable()) -> Dictionary:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tracks.is_empty():
		var miss := Label.new()
		miss.text = "🎵 " + _tr("ui.jukebox_no_tracks")
		col.add_child(miss)
		return {"ui": col, "select": Callable(), "play": Callable()}
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(0, 132)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.1, 0.11, 0.14, 1.0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(backdrop)
	var cover := TextureRect.new()
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.visible = false
	stage.add_child(cover)
	var cap_panel := PanelContainer.new()
	cap_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	cap_panel.offset_top = -54.0
	cap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_sb := StyleBoxFlat.new()
	cap_sb.bg_color = Color(0, 0, 0, 0.55)
	cap_sb.set_corner_radius_all(8)
	cap_sb.content_margin_left = 10.0
	cap_sb.content_margin_right = 10.0
	cap_sb.content_margin_top = 5.0
	cap_sb.content_margin_bottom = 6.0
	cap_panel.add_theme_stylebox_override("panel", cap_sb)
	var cap_v := VBoxContainer.new()
	cap_v.add_theme_constant_override("separation", 0)
	var title_label := Label.new()
	title_label.add_theme_font_size_override("font_size", 13)
	title_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cap_v.add_child(title_label)
	var album_label := Label.new()
	album_label.add_theme_font_size_override("font_size", 11)
	album_label.add_theme_color_override("font_color", Color(0.8, 0.82, 0.88, 0.9))
	album_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cap_v.add_child(album_label)
	cap_panel.add_child(cap_v)
	stage.add_child(cap_panel)
	col.add_child(stage)
	# Transport controls live on a dark bar so they read as a unit.
	var controls_panel := PanelContainer.new()
	controls_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var controls_sb := StyleBoxFlat.new()
	controls_sb.bg_color = _pal_col("composer", Color(0.12, 0.13, 0.15, 1.0))
	controls_sb.set_corner_radius_all(8)
	controls_sb.content_margin_left = 8.0
	controls_sb.content_margin_right = 10.0
	controls_sb.content_margin_top = 4.0
	controls_sb.content_margin_bottom = 4.0
	controls_panel.add_theme_stylebox_override("panel", controls_sb)
	col.add_child(controls_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_panel.add_child(row)
	var prev := Button.new()
	prev.text = "⏮"
	prev.flat = true
	prev.add_theme_font_size_override("font_size", 20)
	prev.custom_minimum_size = Vector2(36, 36)
	prev.tooltip_text = _tr("ui.jukebox_prev")
	row.add_child(prev)
	var play := Button.new()
	play.text = "▶"
	play.flat = true
	play.add_theme_font_size_override("font_size", 20)
	play.custom_minimum_size = Vector2(36, 36)
	play.tooltip_text = _tr("ui.jukebox_play")
	row.add_child(play)
	var next := Button.new()
	next.text = "⏭"
	next.flat = true
	next.add_theme_font_size_override("font_size", 20)
	next.custom_minimum_size = Vector2(36, 36)
	next.tooltip_text = _tr("ui.jukebox_next")
	row.add_child(next)
	var shuffle := Button.new()
	shuffle.text = "⇄"
	shuffle.flat = true
	shuffle.add_theme_font_size_override("font_size", 20)
	shuffle.custom_minimum_size = Vector2(36, 36)
	shuffle.toggle_mode = true
	shuffle.tooltip_text = _tr("ui.jukebox_shuffle")
	row.add_child(shuffle)
	var scrub := HSlider.new()
	scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Match the button height and centre vertically so the timeline lines up
	# with the transport buttons instead of riding high.
	scrub.custom_minimum_size = Vector2(0, 36)
	scrub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scrub.min_value = 0.0
	row.add_child(scrub)
	var player := AudioStreamPlayer.new()
	col.add_child(player)
	var vol := HSlider.new()
	vol.custom_minimum_size = Vector2(90, 36)
	vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.01
	vol.value = 1.0
	vol.tooltip_text = _tr("ui.jukebox_volume")
	vol.value_changed.connect(func(v: float) -> void:
		player.volume_db = -80.0 if v <= 0.01 else linear_to_db(v))
	row.add_child(vol)
	var state := {"idx": 0}
	var scrubbing := [false]
	var load_track := func(i: int, autoplay: bool = false) -> void:
		if i < 0 or i >= tracks.size():
			return
		state["idx"] = i
		var path := String(tracks[i])
		var stream: AudioStream = _load_res(path)
		if stream == null:
			return
		player.stop()
		player.stream = stream
		scrub.max_value = maxf(stream.get_length(), 0.1)
		scrub.value = 0.0
		var tag := ID3Reader.read(path)
		var title := String(tag.get("title", ""))
		if title.is_empty():
			title = _pretty_audio_title(path)
		title_label.text = title
		var album := String(tag.get("album", ""))
		album_label.text = album
		album_label.visible = not album.is_empty()
		var cov: Variant = tag.get("cover", null)
		if cov is Image:
			cover.texture = ImageTexture.create_from_image(cov)
			cover.visible = true
		else:
			cover.visible = false
		if autoplay:
			player.play()
			play.text = "⏸"
		else:
			play.text = "▶"
		if on_track_change.is_valid():
			on_track_change.call(i)
	load_track.call(0)
	play.pressed.connect(func() -> void:
		if player.playing:
			player.stop()
			play.text = "▶"
		else:
			player.play(scrub.value)
			play.text = "⏸"
	)
	prev.pressed.connect(func() -> void:
		load_track.call(maxi(state["idx"] - 1, 0), true)
	)
	next.pressed.connect(func() -> void:
		if shuffle.button_pressed and tracks.size() > 1:
			load_track.call(randi() % tracks.size(), true)
		else:
			load_track.call((state["idx"] + 1) % tracks.size(), true)
	)
	var tick := Timer.new()
	tick.wait_time = 0.2
	tick.timeout.connect(func() -> void:
		if scrubbing[0] or not is_instance_valid(player):
			return
		scrub.value = player.get_playback_position()
	)
	col.add_child(tick)
	scrub.drag_started.connect(func() -> void:
		scrubbing[0] = true
	)
	scrub.drag_ended.connect(func(_changed: bool) -> void:
		scrubbing[0] = false
		player.seek(scrub.value)
	)
	player.finished.connect(func() -> void:
		load_track.call((state["idx"] + 1) % tracks.size(), true)
	)
	return {"ui": col, "select": load_track, "play": load_track}

func _parse_playlist(uri: String) -> Array:
	var ext := uri.get_extension().to_lower()
	if ext in ["mp3", "wav", "ogg", "sample", "flac"]:
		return [uri]
	var base_dir := _resolve_media_uri(uri).get_base_dir()
	var tracks: Array = []
	var pf := FileAccess.open(uri, FileAccess.READ)
	if pf != null:
		while not pf.eof_reached():
			var line := pf.get_line().strip_edges()
			if line.is_empty() or line.begins_with("#"):
				continue
			tracks.append(base_dir + "/" + line)
		pf.close()
	return tracks

func _jukebox_load(uri: String) -> void:
	_jukebox_build(_parse_playlist(uri))

func _jukebox_build(tracks: Array) -> void:
	if jukebox_host == null:
		return
	for child in jukebox_host.get_children():
		child.queue_free()
	if track_list != null:
		for child in track_list.get_children():
			child.queue_free()
	# Card grid: every track becomes a small card (cover art + title + play
	# button), tiled to the pane width. Rest opacity 50%, the playing track
	# 75%, hovered 100% — the app's shared quiet-icon hover language.
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if track_list != null:
		track_list.add_child(grid)
	var cards: Array = []
	var hovered: Array = []
	var current_idx := [0]
	var rest_target := func(i: int) -> float:
		return 0.75 if i == current_idx[0] else 0.5
	var apply_card := func(card: Control, i: int) -> void:
		var target := 1.0 if bool(hovered[i]) else rest_target.call(i)
		var tw := card.create_tween()
		tw.tween_property(card, "modulate:a", target, 0.15).set_trans(Tween.TRANS_QUAD)
	for i in tracks.size():
		var path := String(tracks[i])
		var card := Panel.new()
		card.custom_minimum_size = Vector2(116, 128)
		card.clip_contents = true
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		var card_sb := StyleBoxFlat.new()
		card_sb.bg_color = Color(0.1, 0.11, 0.14, 1.0)
		card_sb.set_corner_radius_all(8)
		card.add_theme_stylebox_override("panel", card_sb)
		var tag := ID3Reader.read(path)
		var cov: Variant = tag.get("cover", null)
		if cov is Image:
			var cover_rect := TextureRect.new()
			cover_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			cover_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			cover_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cover_rect.texture = ImageTexture.create_from_image(cov)
			card.add_child(cover_rect)
		var title := String(tag.get("title", ""))
		if title.is_empty():
			title = _pretty_audio_title(path)
		var cap := PanelContainer.new()
		cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		cap.offset_top = -26.0
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cap_sb := StyleBoxFlat.new()
		cap_sb.bg_color = Color(0, 0, 0, 0.55)
		cap_sb.set_corner_radius_all(6)
		cap_sb.content_margin_left = 6.0
		cap_sb.content_margin_right = 6.0
		cap_sb.content_margin_top = 3.0
		cap_sb.content_margin_bottom = 4.0
		cap.add_theme_stylebox_override("panel", cap_sb)
		var title_label := Label.new()
		title_label.text = title
		title_label.add_theme_font_size_override("font_size", 11)
		title_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cap.add_child(title_label)
		card.add_child(cap)
		var play_btn := Button.new()
		play_btn.text = "▶"
		play_btn.flat = true
		play_btn.add_theme_font_size_override("font_size", 18)
		play_btn.custom_minimum_size = Vector2(40, 40)
		play_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		play_btn.tooltip_text = _tr("ui.jukebox_play_track", [i + 1])
		play_btn.pressed.connect(func() -> void:
			if _jukebox_play.is_valid():
				_jukebox_play.call(i, true))
		card.add_child(play_btn)
		# Clicking the card (anywhere but its play button) loads it into the
		# stage without autoplay; the play button starts it.
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton:
				var mb := event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					if _jukebox_select.is_valid():
						_jukebox_select.call(i, false))
		card.modulate.a = rest_target.call(i)
		hovered.append(false)
		card.mouse_entered.connect(func() -> void:
			hovered[i] = true
			apply_card.call(card, i))
		card.mouse_exited.connect(func() -> void:
			hovered[i] = false
			apply_card.call(card, i))
		grid.add_child(card)
		cards.append(card)
	# Tile to the pane width: recompute the column count as the grid resizes.
	var fit_columns := func() -> void:
		var w := grid.size.x
		if w > 0.0:
			grid.columns = maxi(1, int((w + 10.0) / 126.0))
	grid.resized.connect(fit_columns)
	fit_columns.call_deferred()
	# Now-playing highlight: _make_jukebox reports every track change.
	var on_change := func(idx: int) -> void:
		current_idx[0] = idx
		for j in cards.size():
			apply_card.call(cards[j], j)
	var built := _make_jukebox(tracks, on_change)
	jukebox_host.add_child(built["ui"])
	_jukebox_select = built["select"]
	_jukebox_play = built.get("play", Callable())
	_jukebox_loaded = true

func _pretty_audio_title(uri: String) -> String:
	var name := uri.get_file()
	var dot := name.rfind(".")
	if dot > 0:
		name = name.substr(0, dot)
	name = name.replace("-", " ").replace("_", " ")
	return " ".join(name.split(" ", false))

# --- links / web -------------------------------------------------------------

func _setup_web_links() -> void:
	if links_row == null:
		return
	for child in links_row.get_children():
		child.queue_free()
	var bookmarks: Array = _collect_bookmarks()
	for bookmark in bookmarks:
		if not bookmark is Dictionary:
			continue
		var title := String(bookmark.get("title", ""))
		var uri := String(bookmark.get("url", bookmark.get("uri", "")))
		var description := String(bookmark.get("description", ""))
		if uri.is_empty():
			continue
		var btn := Button.new()
		btn.text = title if not title.is_empty() else uri
		btn.flat = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.tooltip_text = uri
		btn.add_theme_font_size_override("font_size", 12)
		# Shared selection hover (R8.2 / R6.5): faint bg on hover, like every
		# other selectable row.
		_styles.apply_row_selection(btn)
		btn.pressed.connect(func() -> void:
			_web_open(uri)
		)
		links_row.add_child(btn)
		if not description.is_empty():
			var desc := Label.new()
			desc.text = description
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_font_size_override("font_size", 11)
			desc.add_theme_color_override("font_color", COLOR_MUTED_TEXT)
			links_row.add_child(desc)

func _collect_bookmarks() -> Array:
	# Skill bookmarks first; the config's curated web_links fill any gap so a
	# skill without bookmarks still shows the curated list.
	var result: Array = []
	var front_bookmarks: Variant = _active_skill_front().get("bookmarks", [])
	if front_bookmarks is Array:
		result.append_array(front_bookmarks)
	if result.is_empty() and config_manager != null:
		var cfg_links: Variant = config_manager.config.get("web_links", [])
		if cfg_links is Array:
			result.append_array(cfg_links)
	return result

var _web_browser: Node = null

func _web_open(url: String) -> void:
	# App-provided links open in the web lightbox (whitelist-only, no address
	# bar). When it can't open in-app (WebView unavailable or config-blocked),
	# fall back to the system browser.
	if _web_browser == null:
		_web_browser = preload("res://scripts/web_browser.gd").new()
		add_child(_web_browser)
		_web_browser.setup(self, config_manager, locale_manager)
	if _web_browser.open(url, Callable()):
		return
	OS.shell_open(url)

# --- skill media / about / bootstrap -----------------------------------------

func _apply_skill_media() -> void:
	var front := _active_skill_front()
	for key in ["images", "audio", "models"]:
		var items: Variant = front.get(key, [])
		if not (items is Array):
			continue
		for item in items:
			var uri := ""
			var title := ""
			if item is Dictionary:
				uri = String(item.get("uri", item.get("path", "")))
				title = String(item.get("title", uri.get_file()))
			elif item is String:
				uri = String(item)
				title = uri.get_file()
			if uri.is_empty():
				continue
			var kind := "image" if key == "images" else ("audio" if key == "audio" else "model")
			uri = _resolve_media_uri(uri, "model" if key == "models" else "")
			# Declared images that aren't on disk (the repo ships no media) must
			# not become artifacts — they build empty gallery tiles, spam load
			# errors, and light up an empty Gallery tab.
			if kind == "image" and not FileAccess.file_exists(uri):
				continue
			_register_artifact(kind, uri, title, 1)
	# The gallery folder scan is lazy — it runs when the Gallery tab is opened
	# (_select_tab), not at startup, so the first tab (about) never waits on it.
	# Jukebox is skill-conditional like the rest: only a skill that lists audio:
	# gets one — no global .jo/Music sweep.

func _scan_image_folder() -> void:
	# Fill the gallery when the active skill lists no images: fall back to the
	# skill's OWN folder in the image media dir (e.g. skill "xmas" ->
	# <image>/xmas), never the whole Pictures tree. Registration is batched —
	# _register_artifact refreshes the gallery per call, and a hundred
	# synchronous texture uploads would stall startup.
	var base := String(_media_folders.get("image", ""))
	if base.is_empty():
		return
	var skill_id := _active_skill_id()
	if skill_id.is_empty():
		return
	var skill_dir := base.path_join(skill_id)
	if not DirAccess.dir_exists_absolute(skill_dir):
		return
	var files := _list_media_files(skill_dir)
	if files.is_empty():
		return
	_gallery_loaded = true
	for entry in files:
		var path := String(entry.get("path", ""))
		_artifacts.append({"kind": "image", "path": path, "title": path.get_file(), "rank": 1, "seq": _artifacts.size(), "recent": false})
	_refresh_gallery()
	_gallery_build_batched()

func _active_skill_id() -> String:
	if skills_manager == null:
		return ""
	return String(skills_manager.active_skill_id)

## True when the active skill has at least one loadable image: a declared
## frontmatter image whose file exists, or any image file in the skill's own
## folder (<image>/<skill_id>). Replaces the old folder-existence check, which
## lit up the Gallery tab for declared-but-missing files and empty folders.
func _skill_has_real_images() -> bool:
	var images: Variant = _active_skill_front().get("images", [])
	if images is Array:
		for item in images:
			var uri := ""
			if item is Dictionary:
				uri = String(item.get("uri", item.get("path", "")))
			elif item is String:
				uri = String(item)
			if uri.is_empty():
				continue
			if FileAccess.file_exists(_resolve_media_uri(uri, "")):
				return true
	var base := String(_media_folders.get("image", ""))
	var skill_id := _active_skill_id()
	if not base.is_empty() and not skill_id.is_empty():
		if not _list_media_files(base.path_join(skill_id)).is_empty():
			return true
	return false

func _list_media_files(base: String, exts: Array = []) -> Array:
	if exts.is_empty():
		exts = ["png", "jpg", "jpeg", "webp", "bmp", "svg"]
	return _list_media_files_recursive(base, exts, "")

func _list_media_files_recursive(base: String, exts: Array, prefix: String) -> Array:
	var dir := DirAccess.open(base)
	if dir == null:
		return []
	var files: Array = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := base.path_join(entry)
		if dir.current_is_dir():
			# Album subfolders keep their relative path as the prefix so the
			# gallery can show which album a picture came from.
			files.append_array(_list_media_files_recursive(full, exts, prefix + entry + "/"))
		elif entry.get_extension().to_lower() in exts:
			files.append({"path": full, "album": prefix.trim_suffix("/")})
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aa := String(a.get("album", "")) + String(a.get("path", ""))
		var bb := String(b.get("album", "")) + String(b.get("path", ""))
		return aa < bb)
	return files

func _drop_skill_media() -> void:
	var kept: Array = []
	for artifact in _artifacts:
		if artifact is Dictionary and int(artifact.get("rank", 0)) != 1:
			kept.append(artifact)
	_artifacts = kept
	_refresh_gallery()

func _reset_viewer_artifacts() -> void:
	_artifacts.clear()
	_jukebox_loaded = false
	_gallery_loaded = false
	_jukebox_rank = 99
	if gallery_list != null:
		for child in gallery_list.get_children():
			child.queue_free()
	if models_grid != null:
		for child in models_grid.get_children():
			child.queue_free()
	if jukebox_host != null:
		for child in jukebox_host.get_children():
			child.queue_free()
func _active_skill_front() -> Dictionary:
	if skills_manager == null:
		return {}
	var front: Variant = skills_manager.get_active_skill_front()
	return front if front is Dictionary else {}

func _active_skill_body() -> String:
	if skills_manager == null:
		return ""
	return String(skills_manager.get_active_skill_content())

func _get_stored_about() -> String:
	return _stored_about

func _set_stored_about(text: String) -> void:
	_stored_about = text
	_persist_context_field("about", text)

var _stored_about := ""
var _working_agent_path := AppPaths.working_agent_path()
var _agent_display_name := ""
var _greeting_active := false
var _about_active := false
var _summary_active := false
var _greeting_retry_done := false
var _log_suppressed := false
var splash_intro: RefCounted = null
var _context_doc: Dictionary = {}
var _bootstrap_queue: Array = []
var _conversation_log: Array = []
var _media_panels: Array = []
var _user_bubble_caps: Array = []
var _send_avatar: Control = null
var _send_style: StyleBoxFlat = null
var _current_request_is_agent := false

# --- onboarding (setup wizard + introductions) --------------------------------

## First-run onboarding: present the mode:setup skill's form pages as a modal
## wizard. On completion the home is onboarded and (if pending) the chat-only
## introductions phase begins.
func _launch_setup_wizard() -> void:
	var doc := Onboarding.load_setup_doc(skills_manager.skills, locale_manager)
	if not bool(doc.get("ok", false)):
		push_warning("JO: no mode:setup skill found — onboarding skipped")
		# Without a setup skill there is no wizard to run. Fall back to the
		# normal first-run bootstrap so the app is never stranded on an empty
		# screen (the greeting settles + reveals the chrome).
		if _active_messages_count() == 0:
			_bootstrap_chat(false)
		else:
			_bootstrap_about_only()
		return
	var wizard := OnboardingWizard.new()
	wizard.setup_for_onboarding(doc)
	wizard.completed.connect(_on_setup_wizard_completed)
	add_child(wizard)

func _on_setup_wizard_completed() -> void:
	# The wizard saved the answers + onboarded=true to jo.json; refresh the
	# in-memory context doc so later writes preserve it, then begin the
	# chat-only introductions phase if it is still pending.
	_reload_context_doc()
	var setup_state := Onboarding.get_setup_state()
	if bool(setup_state.get("onboarded", false)) and bool(setup_state.get("introductions", true)):
		_enter_introductions()
	elif _active_messages_count() == 0:
		# A --hello re-run over an established home skips the introductions;
		# keep the "chat is never empty" guarantee if it carries no messages.
		call_deferred("_bootstrap_chat", false)

## Refresh _context_doc from jo.json (the setup helpers write the file directly;
## this keeps the in-memory doc — and every later write from it — in sync).
func _reload_context_doc() -> void:
	var path := _working_agent_path
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_context_doc = parsed

var _introductions_mode := false
var _intro_user_msgs := 0
var _intro_max := 3

# --- introductions chat sizing ------------------------------------------------
# With the artefact viewer hidden for introductions, the split would stretch the
# chat to the full window. ChatVBox gets wrapped in a margin container so the
# chat column can be centred + width-limited instead: about half the window on
# wide screens, full width on narrow ones. Runtime reparent, same pattern as
# _promote_top_bar() — @onready refs + signal connections survive the move.
const INTRO_CHAT_NARROW_W := 820.0
const INTRO_CHAT_FRACTION := 0.5
var _intro_chat_wrap: MarginContainer = null
var _intro_chat_restore_idx := 0

## Chat-only introductions: hide the archetype viewer + composer action icons
## (chat messages + the basic composer remain), prime the conversation with the
## setup skill's body, and end after N exchanges — restoring the full UI.
func _enter_introductions() -> void:
	if _introductions_mode:
		return
	_introductions_mode = true
	_intro_user_msgs = 0
	if viewer_panel != null:
		viewer_panel.visible = false
	if viewer_toggle != null:
		viewer_toggle.visible = false
	_setup_intro_chat_layout()
	_update_action_bar_state()
	_prime_introductions()

func _prime_introductions() -> void:
	if ai_handler == null:
		return
	var provider_id := String(config_manager.get_active_model_selection().get("provider_id", ""))
	var model_id := String(config_manager.get_active_model_selection().get("model_id", ""))
	if provider_id.is_empty():
		return
	var doc := Onboarding.load_setup_doc(skills_manager.skills, locale_manager)
	if int(doc.get("chat_max_count", 0)) > 0:
		_intro_max = int(doc.get("chat_max_count"))
	var body := String(doc.get("prime_body", ""))
	var front: Dictionary = doc.get("prime_front", {})
	if body.is_empty():
		return
	# Canonical skill-content prompt: the .md body, interpolated with context.
	var prompt := ContextVars.interpolate(body, ContextVars.build(config_manager, body, front))
	var options := _get_query_options()
	options["model_id"] = model_id
	options["provider_id"] = provider_id
	options["conversation_messages"] = []
	options["agent_mode"] = false
	_begin_assistant_message()
	_set_request_busy(true)
	ai_handler.query_provider(provider_id, prompt, options)

func _finish_introductions() -> void:
	if not _introductions_mode:
		return
	_introductions_mode = false
	Onboarding.save_setup_state({"onboarded": true, "introductions": false})
	_reload_context_doc()
	if viewer_panel != null:
		viewer_panel.visible = true
	if viewer_toggle != null:
		viewer_toggle.visible = true
	_teardown_intro_chat_layout()
	_update_action_bar_state()
	_update_artefacts_button()

## Wrap ChatVBox in a margin container so the introductions chat can be centred
## and width-limited. Mirrors _promote_top_bar(): a runtime reparent that keeps
## @onready refs and signal connections intact.
func _setup_intro_chat_layout() -> void:
	if _intro_chat_wrap != null or main_split == null:
		return
	var chat_vbox := get_node_or_null("RootVBox/MainSplit/ChatVBox") as Control
	if chat_vbox == null:
		return
	_intro_chat_restore_idx = chat_vbox.get_index()
	var wrap := MarginContainer.new()
	wrap.name = "IntroChatWrap"
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_split.remove_child(chat_vbox)
	wrap.add_child(chat_vbox)
	main_split.add_child(wrap)
	main_split.move_child(wrap, _intro_chat_restore_idx)
	_intro_chat_wrap = wrap
	if not wrap.resized.is_connected(_update_intro_chat_layout):
		wrap.resized.connect(_update_intro_chat_layout)
	_update_intro_chat_layout()
	call_deferred("_update_intro_chat_layout")

## Centre + width-limit the chat column for the current window width. Runs on
## enter and again on every resize/rotation while introductions are active.
func _update_intro_chat_layout() -> void:
	if _intro_chat_wrap == null:
		return
	var avail_w := _intro_chat_wrap.size.x
	if avail_w <= 1.0:
		return
	var side := _intro_chat_side_margin(avail_w)
	_intro_chat_wrap.add_theme_constant_override("margin_left", int(round(side)))
	_intro_chat_wrap.add_theme_constant_override("margin_right", int(round(side)))
	call_deferred("_position_composer_trays")

func _intro_chat_side_margin(avail_w: float) -> float:
	if avail_w < INTRO_CHAT_NARROW_W:
		return 0.0
	return avail_w * (1.0 - INTRO_CHAT_FRACTION) * 0.5

## Undo the introductions wrapper: hand ChatVBox back to the split at its
## original index and free the margin container.
func _teardown_intro_chat_layout() -> void:
	if _intro_chat_wrap == null:
		return
	var wrap := _intro_chat_wrap
	_intro_chat_wrap = null
	if wrap.resized.is_connected(_update_intro_chat_layout):
		wrap.resized.disconnect(_update_intro_chat_layout)
	if wrap.get_child_count() > 0:
		var chat_vbox := wrap.get_child(0)
		wrap.remove_child(chat_vbox)
		if main_split != null:
			main_split.add_child(chat_vbox)
			main_split.move_child(chat_vbox, _intro_chat_restore_idx)
	if wrap.get_parent() != null:
		wrap.get_parent().remove_child(wrap)
	wrap.queue_free()
	call_deferred("_position_composer_trays")

func _bootstrap_chat(_force: bool = false) -> void:
	_greeting_active = true
	_bootstrap_queue.clear()
	_bootstrap_queue.append({"kind": "greeting"})
	# Also generate the about pane on a fresh start (the skill's frontmatter
	# `about` is the flag); the greeting runs first so the chat is never empty.
	var front := _active_skill_front()
	var about: Variant = front.get("about", [])
	if about is Array and not about.is_empty():
		_bootstrap_queue.append({"kind": "about", "regenerate": false})
	_run_next_bootstrap()

func _bootstrap_about_only() -> void:
	if ai_handler == null:
		return
	if not _get_stored_about().is_empty() and _active_messages_count() > 0:
		_render_markdown_pane()
		_refresh_viewer_tabs()
		if splash_intro != null and splash_intro.active:
			get_tree().create_timer(1.2).timeout.connect(_settle_intro)
		return
	var front := _active_skill_front()
	var about: Variant = front.get("about", [])
	if not (about is Array) or about.is_empty():
		if _active_messages_count() == 0:
			# Nothing to show in the about pane and no chat yet: greet instead.
			_bootstrap_queue.clear()
			_bootstrap_queue.append({"kind": "greeting"})
			_run_next_bootstrap()
		return
	_bootstrap_queue.clear()
	_bootstrap_queue.append({"kind": "about", "regenerate": false})
	_run_next_bootstrap()

func _run_next_bootstrap() -> void:
	if _bootstrap_queue.is_empty():
		_set_request_busy(false)
		_sync_request_ui_state()
		# Invariant: an empty chat always gets its greeting, even if a
		# bootstrap step bailed (missing provider, raced restore). One retry.
		if not _greeting_retry_done and _active_messages_count() == 0 \
				and not _greeting_active and not _about_active:
			_greeting_retry_done = true
			_bootstrap_queue.append({"kind": "greeting"})
			_run_next_bootstrap()
			return
		_settle_intro()
		return
	_set_request_busy(true)
	var step: Dictionary = _bootstrap_queue.pop_front()
	var kind := String(step.get("kind", ""))
	match kind:
		"greeting":
			_run_skill_call("greeting", true)
		"about":
			_run_skill_call("about", false)
		_:
			_run_next_bootstrap()

func _run_skill_call(kind: String, is_greeting: bool) -> void:
	if ai_handler == null:
		_run_next_bootstrap()
		return
	var provider_id: String = String(config_manager.get_active_model_selection().get("provider_id", ""))
	var model_id: String = String(config_manager.get_active_model_selection().get("model_id", ""))
	if provider_id.is_empty():
		_set_status(_tr("ui.status_enable_provider"))
		_run_next_bootstrap()
		return
	var prompt := ""
	var base_messages: Array = []
	if kind == "greeting":
		# Greeting = config prompt.messages (the base) + the skill's greeting
		# messages, appended when the history is empty. No hardcoded message:
		# a skill with no greetings and no config base produces no greeting.
		base_messages = _greeting_base_messages()
		prompt = ""
	else:
		# The about prompt is the skill body, which may contain ${context.*}
		# placeholders — interpolate them so the model sees real values, not
		# the literal template text.
		prompt = ContextVars.interpolate(
			_active_skill_body(),
			ContextVars.build(config_manager, _active_skill_body(), _active_skill_front())
		)
	var options := _get_query_options()
	options["model_id"] = model_id
	options["provider_id"] = provider_id
	if kind == "greeting":
		# The greeting conversation: base messages + skill greetings become the
		# conversation history; the final user turn is the last greeting message.
		options["conversation_messages"] = base_messages
		if base_messages.is_empty():
			# Nothing to greet with — skip the greeting entirely.
			_run_next_bootstrap()
			return
	else:
		options["conversation_messages"] = []
	# Bootstrap greetings/about are conversational completions, not agent tasks.
	options["agent_mode"] = false
	if is_greeting:
		_greeting_active = true
	else:
		_about_active = true
	_begin_assistant_message()
	# For the greeting, the prompt itself is the last user message; the base
	# messages ride along as conversation history.
	var final_prompt := prompt
	if kind == "greeting" and not base_messages.is_empty():
		final_prompt = String(base_messages[-1].get("content", ""))
	ai_handler.query_provider(provider_id, final_prompt, options)

# Build the greeting conversation base: config prompt.messages, then the
# active skill's greetings messages (interpolated). Each entry is
# {role, text}. Returns [] when there is nothing to greet with.
func _greeting_base_messages() -> Array:
	var vars := ContextVars.build(config_manager, _active_skill_body(), _active_skill_front())
	var result: Array = []
	# 1. Config base messages (prompt.messages).
	var cfg_prompt: Variant = config_manager.config.get("prompt", {})
	if cfg_prompt is Dictionary:
		var cfg_messages: Variant = cfg_prompt.get("messages", [])
		if cfg_messages is Array:
			for m in cfg_messages:
				var entry := _message_to_greeting_entry(m, vars)
				if not entry.is_empty():
					result.append(entry)
	# 2. The skill's greetings messages (appended when history is empty —
	#    the greeting bootstrap only runs then).
	var skill_greetings: Variant = _active_skill_front().get("greetings", [])
	if skill_greetings is Array:
		for m in skill_greetings:
			var entry := _message_to_greeting_entry(m, vars)
			if not entry.is_empty():
				result.append(entry)
	return result

# Normalise a {role, content:{text}} (or {role, text} / plain string) message
# into {role, content} with ${context.*} interpolated (the shape
# ModelMessages.build_conversation_messages reads). Returns {} when unusable.
func _message_to_greeting_entry(m: Variant, vars: Dictionary) -> Dictionary:
	if m is String:
		return {"role": "user", "content": ContextVars.interpolate(m, vars)}
	if not (m is Dictionary):
		return {}
	var role := String(m.get("role", "user"))
	var text := ""
	var content: Variant = m.get("content", "")
	if content is Dictionary:
		text = String(content.get("text", ""))
	elif content is String:
		text = content
	text = ContextVars.interpolate(text, vars)
	if text.strip_edges().is_empty():
		return {}
	return {"role": role, "content": text}

# --- context title / description summary ------------------------------------
## Generates context.title + context.description from config prompts.summary.
## Triggered when they are missing, or when the skill changes. The request is
## a one-shot completion (never rendered in the chat): instruction first, then
## the current conversation (capped by the context window), then the
## instruction again as the final user turn. The reply is JSON {title, description}.

func _summary_instruction() -> String:
	if config_manager == null:
		return ""
	var prompts: Variant = config_manager.config.get("prompts", {})
	var instruction := ""
	if prompts is Dictionary:
		instruction = String(prompts.get("summary", ""))
	if instruction.is_empty():
		return ""
	# English-only app: force English so a multilingual model never titles or
	# summarises a conversation in another language.
	return instruction + " Reply in English."

func _context_has_summary() -> bool:
	var ctx: Variant = _context_doc.get("context", {})
	if not (ctx is Dictionary):
		return false
	return not String(ctx.get("title", "")).is_empty() \
		and not String(ctx.get("description", "")).is_empty()

## Generate the title/description if missing (or when forced, e.g. on skill
## change). Skips when a summary already exists (and not forced) or one is
## already in flight. Defers while another request is running so the summary
## never overlaps the greeting/about bootstrap (which would mis-route the
## shared completion flags).
func _maybe_generate_context_summary(force: bool = false) -> void:
	if _summary_active or ai_handler == null:
		return
	if not force and _context_has_summary():
		return
	if _summary_instruction().is_empty():
		return
	if ai_handler.is_busy() or not _bootstrap_queue.is_empty():
		# Another request is in flight or queued — retry once the UI is idle.
		if get_tree() != null:
			get_tree().create_timer(0.4).timeout.connect(func() -> void:
				_maybe_generate_context_summary(force)
			)
		return
	_generate_context_summary()

func _generate_context_summary() -> void:
	var provider_id: String = String(config_manager.get_active_model_selection().get("provider_id", ""))
	var model_id: String = String(config_manager.get_active_model_selection().get("model_id", ""))
	if provider_id.is_empty():
		return
	var instruction := _summary_instruction()
	# Build the request in order: config prompts + the active skill content
	# (the topic) first, then the chat messages, then the summary instruction
	# as the final user turn. The skill content is what tells the model the
	# topic — without it the reply is "I don't know the topic".
	var messages: Array = []
	var base_context := _summary_base_context()
	if not base_context.is_empty():
		messages.append({"role": "user", "content": base_context})
	for entry in _capped_conversation_messages():
		messages.append(entry)
	messages.append({"role": "user", "content": instruction})
	var options := _get_query_options()
	options["model_id"] = model_id
	options["provider_id"] = provider_id
	options["conversation_messages"] = messages
	options["agent_mode"] = false
	_summary_active = true
	ai_handler.query_provider(provider_id, instruction, options)

## The leading context for the summary request: any config prompt text first,
## then the active skill's interpolated content (the topic the title/description
## must be about).
func _summary_base_context() -> String:
	var parts: PackedStringArray = []
	if config_manager != null:
		var cfg: Dictionary = config_manager.config
		var prompts: Variant = cfg.get("prompts", {})
		if prompts is Dictionary:
			for k in prompts.keys():
				if String(k) == "summary":
					continue
				var v := String(prompts.get(k, ""))
				if not v.is_empty():
					parts.append(v)
	if skills_manager != null:
		var body := String(skills_manager.get_active_skill_content())
		if not body.is_empty():
			var vars := ContextVars.build(config_manager, body, skills_manager.get_active_skill_front())
			parts.append(ContextVars.interpolate(body, vars))
	return "\n\n".join(parts)

## The current conversation as {role, content} entries, capped by the context
## window (max_conversation_messages), oldest-first.
func _capped_conversation_messages() -> Array:
	var max_messages: int = int(config_manager.get_setting("context_window", 24)) if config_manager != null else 24
	var result: Array = []
	var log: Array = _conversation_log
	var start := maxi(0, log.size() - max_messages)
	for i in range(start, log.size()):
		var entry: Variant = log[i]
		if not (entry is Dictionary):
			continue
		var role := String(entry.get("role", ""))
		if role != "user" and role != "assistant":
			continue
		var text := String(MessageModel.content_text(entry.get("content", {})))
		if text.strip_edges().is_empty():
			continue
		result.append({"role": role, "content": text})
	return result

## Extract the first balanced {...} JSON object from text that may carry a
## preamble or trailing prose. String-aware (braces inside values are ignored),
## so a multi-line "about" containing braces is safe. Returns the parsed
## Dictionary, or null when there is no JSON object.
static func _extract_json_object(text: String) -> Variant:
	var start := text.find("{")
	if start < 0:
		return null
	var depth := 0
	var in_string := false
	var escape := false
	for i in range(start, text.length()):
		var c := text.substr(i, 1)
		if in_string:
			if escape:
				escape = false
			elif c == "\\":
				escape = true
			elif c == "\"":
				in_string = false
			continue
		if c == "\"":
			in_string = true
		elif c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
			if depth == 0:
				return JSON.parse_string(text.substr(start, i - start + 1))
	return null

## Parse the model's {title, description} JSON reply and persist it to the
## working agent context. Tolerates a fenced code block, a reasoning-model
## preamble ("Generating Conversation Metadata…") before the JSON, or stray
## prose.
func _apply_context_summary(text: String) -> void:
	var json_text := text.strip_edges()
	# Strip a ```json ... ``` fence if present.
	if json_text.begins_with("```"):
		var nl := json_text.find("\n")
		if nl >= 0:
			json_text = json_text.substr(nl + 1)
		if json_text.ends_with("```"):
			json_text = json_text.substr(0, json_text.length() - 3)
	json_text = json_text.strip_edges()
	# Find the JSON object ANYWHERE in the reply: a reasoning model often
	# prepends a preamble before it, and a begins_with("{") check would miss
	# that and fall through to prose — which then mis-uses the preamble line
	# as the title.
	var parsed: Variant = _extract_json_object(json_text)
	var title := ""
	var description := ""
	var about := ""
	if parsed is Dictionary:
		title = String(parsed.get("title", ""))
		description = String(parsed.get("description", ""))
		about = String(parsed.get("about", ""))
	if title.is_empty() and description.is_empty() and about.is_empty():
		# Not JSON — the model often replies with labelled prose
		# ("**Title:** …" / "**Description:** …" / "**About:** …"). The about is
		# the last (multi-line) section: everything from its label to the end.
		var lines := text.strip_edges().split("\n")
		var about_start := -1
		for i in lines.size():
			var low := lines[i].strip_edges().to_lower()
			if about_start < 0 and (low.begins_with("**about:**") or low.begins_with("about:")):
				about_start = i
		if about_start >= 0:
			about = "\n".join(lines.slice(about_start)).strip_edges()
			about = _strip_summary_label(about)
		for line in lines:
			var t := line.strip_edges()
			var low := t.to_lower()
			if title.is_empty() and (low.begins_with("**title:**") or low.begins_with("title:")):
				title = _strip_summary_label(t)
			elif description.is_empty() and (low.begins_with("**description:**") or low.begins_with("description:")):
				description = _strip_summary_label(t)
		if title.is_empty() and not lines.is_empty():
			title = String(lines[0]).strip_edges()
		if description.is_empty():
			# Everything that isn't the about section, minus the title line.
			var desc_lines := lines.slice(1)
			if about_start >= 0:
				desc_lines = lines.slice(1, about_start)
			description = "\n".join(desc_lines).strip_edges()
	# Strip residual markdown bold from the short fields (keep the about's
	# markdown intact — it renders as the about pane).
	title = title.replace("**", "").strip_edges()
	description = description.replace("**", "").strip_edges()
	if title.is_empty() and description.is_empty() and about.is_empty():
		return
	_persist_context_summary(title, description, about)
	# The about, when produced in the same go, becomes the about pane.
	if not about.is_empty():
		about = about.replace("\r\n", "\n").strip_edges()
		_set_stored_about(about)
		_render_markdown_pane()
		_refresh_viewer_tabs()

## Remove a leading "**Title:**" / "title:" / "**Description:**" / "description:"
## label from a prose line, returning just the value.
func _strip_summary_label(line: String) -> String:
	var t := line.strip_edges()
	var low := t.to_lower()
	for label in ["**title:**", "title:", "**description:**", "description:"]:
		if low.begins_with(label):
			return t.substr(label.length()).strip_edges()
	return t

func _persist_context_summary(title: String, description: String, about: String = "") -> void:
	var ctx: Dictionary = _context_doc.get("context", {})
	if not (ctx is Dictionary):
		ctx = {}
		_context_doc["context"] = ctx
	ctx["title"] = title
	ctx["description"] = description
	if not about.is_empty():
		ctx["about"] = about
	if not _working_agent_path.is_empty():
		var out := FileAccess.open(_working_agent_path, FileAccess.WRITE)
		if out != null:
			out.store_string(JSON.stringify(_context_doc, "\t"))
			out.close()
	# Preserve title/description on the conversation itself, not just the global
	# context — so each history file carries them.
	if chat_history != null:
		chat_history.set_active_session_meta(title, description)

func _bootstrap_skill_change() -> void:
	# Per-skill conversation: recall this skill's most recent chat and continue
	# it ("follow on"); a skill with no history yet starts a fresh session.
	chat_history.current_skill = skills_manager.active_skill_id
	var recalled_id: String = chat_history.recall_latest_for_skill(skills_manager.active_skill_id)
	var continuing: bool = not recalled_id.is_empty()
	if not continuing:
		chat_history.create_session("New chat", skills_manager.active_skill_id)
	_restore_chat_from_history()
	_drop_skill_media()
	_reset_viewer_artifacts()
	_apply_skill_media()
	_setup_web_links()
	# Keep the previous about visible (dimmed + pulsing) while the new one
	# generates — never blank it before the replacement arrives.
	_set_about_loading(true)
	_refresh_viewer()
	# A recalled chat already has its conversation — don't re-greet over it.
	# A fresh session gets the new skill's greeting.
	_greeting_active = not continuing
	_bootstrap_queue.clear()
	if not continuing:
		_bootstrap_queue.append({"kind": "greeting"})
	var front := _active_skill_front()
	var about: Variant = front.get("about", [])
	if about is Array and not about.is_empty():
		_bootstrap_queue.append({"kind": "about", "regenerate": false})
	_run_next_bootstrap()
	# A new skill is a new topic: regenerate the title/description summary.
	_maybe_generate_context_summary(true)

func _persist_context_field(_field: String, _value: String) -> void:
	pass

func _load_working_agent() -> void:
	var path := _working_agent_path
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not parsed is Dictionary:
		return
	_context_doc = parsed
	var context: Dictionary = parsed.get("context", {})
	if context is Dictionary:
		_agent_display_name = String(context.get("name", _agent_display_name))
		_stored_about = String(context.get("about", ""))
		if _stored_about.is_empty():
			var skill_ctx: Variant = context.get("skill", {})
			if skill_ctx is Dictionary:
				var sk_about: Variant = (skill_ctx as Dictionary).get("about", "")
				if sk_about is String:
					_stored_about = sk_about
		# The working agent's own persisted skill wins over the generic config.
		var ctx_skill: String = String(context.get("active_skill", ""))
		if not ctx_skill.is_empty() and ctx_skill != skills_manager.active_skill_id:
			skills_manager.load_skills(
				config_manager.get_skills_path(),
				ctx_skill
			)
			setup_skills_dropdown()
		# The app splash (image + splash.mp3) is the launch experience JO wants —
		# on by default; a working agent opts out with splash:false (or "").
		var splash_spec: Variant = context.get("splash", true)
		var splash_on := false
		if splash_spec is bool:
			splash_on = splash_spec
		elif splash_spec is String:
			splash_on = not String(splash_spec).is_empty()
		if splash_on:
			call_deferred("_play_splash")
		var folders: Variant = context.get("folders", {})
		if folders is Dictionary:
			_set_media_folders_from(folders)
		var history: Variant = parsed.get("history", [])
		if history is Array and chat_history != null:
			chat_history.clear_active_session()
			for message in history:
				if message is Dictionary:
					chat_history.add_message(
						String(message.get("role", "assistant")),
						String(message.get("content", "")),
						bool(message.get("is_error", false))
					)
			_restore_chat_from_history()
	if not _stored_about.is_empty():
		# Restored about content renders immediately; the about bootstrap only
		# regenerates when nothing is stored.
		_render_markdown_pane()
		_refresh_viewer_tabs()
	# The working agent's context.name is now known — re-apply the identity so
	# the top-bar name badge + window title reflect it (it was empty when
	# _prime_agent_identity ran earlier in _ready).
	_prime_agent_identity()
	# Generate the title/description if the context lacks them.
	_maybe_generate_context_summary()

func _set_media_folders_from(dict: Dictionary) -> void:
	for key in ["audio", "image", "images", "model", "models"]:
		if not dict.has(key):
			continue
		var v := String(dict.get(key, "")).strip_edges()
		if v.is_empty():
			continue
		if config_manager != null:
			# Relative references resolve against the .jo home.
			v = config_manager.resolve_folder(v)
		elif v.begins_with("./"):
			v = "res://" + v.trim_prefix("./")
		elif not v.begins_with("res://"):
			v = "res://" + v.trim_prefix("/")
		var store := "image" if key == "images" else ("model" if key == "models" else String(key))
		_media_folders[store] = v

var _media_folders := {
	"audio": "",
	"image": "",
	"model": "",
}

func _resolve_media_uri(uri: String, kind_hint: String = "") -> String:
	if uri.begins_with("res://") or uri.begins_with("user://"):
		return uri
	if uri.begins_with("/"):
		# Absolute OS path (e.g. resolved against the .jo home) — already absolute.
		return uri
	var ext := uri.get_extension().to_lower()
	var kind := kind_hint
	if kind.is_empty():
		if ext in ["glb", "gltf", "fbx"]:
			kind = "model"
		elif ext in ["mp3", "wav", "ogg", "sample", "flac", "m3u", "m3u8"]:
			kind = "audio"
		else:
			kind = "image"
	var base := ""
	if kind == "model":
		# Models resolve against .jo/Models by default (the config need not list
		# a model folder), so frontmatter uris like "train_steam" resolve.
		base = _model_base().trim_suffix("/")
	else:
		base = String(_media_folders.get(kind, "")).trim_suffix("/")
	if not base.is_empty():
		var cand := base + "/" + uri.trim_prefix("./")
		# A model uri may name a folder (e.g. "train_steam") as well as a file.
		if ResourceLoader.exists(cand) or FileAccess.file_exists(cand) or DirAccess.dir_exists_absolute(cand):
			return cand
	return uri

func _load_res(path: String) -> Variant:
	var ext := path.get_extension().to_lower()
	var is_virtual := path.begins_with("res://") or path.begins_with("user://")
	# Audio first, by extension — never attempt an image decode on a sound file.
	# (The old order tried Image.load_from_file on absolute/./ paths, so every
	# .jo/Music track failed with "Failed to load image" and nothing played.)
	if ext == "mp3" or ext == "ogg" or ext == "wav":
		if is_virtual:
			return load(path) if ResourceLoader.exists(path) else null
		match ext:
			"mp3":
				return AudioStreamMP3.load_from_file(path)
			"ogg":
				return AudioStreamOggVorbis.load_from_file(path)
			"wav":
				return AudioStreamWAV.load_from_file(path)
	# Images and other resources.
	if is_virtual:
		return load(path) if ResourceLoader.exists(path) else null
	var direct := Image.load_from_file(path)
	if direct != null:
		return ImageTexture.create_from_image(direct)
	return null

# Gallery thumbnails are downscaled to THUMB_MAX_W so a folder of large photos
# never uploads full-resolution textures (decode + VRAM) — the lightbox loads
# the full image on click via _load_res. Thumbnails are ALSO cached on disk
# (<image>/.thumbs/<rel path>.webp): the big original is decoded once, ever.
const THUMB_MAX_W := 360
const THUMB_DIR := ".thumbs"
var _thumb_cache := {}

func _load_gallery_thumb(path: String) -> Variant:
	if _thumb_cache.has(path):
		return _thumb_cache[path]
	var im := _load_thumb_image(path)
	if im == null:
		return null
	var tex := ImageTexture.create_from_image(im)
	_thumb_cache[path] = tex
	return tex

func _load_thumb_image(path: String) -> Image:
	var thumb_path := _thumb_path_for(path)
	if not thumb_path.is_empty() and FileAccess.file_exists(thumb_path):
		var cached := Image.load_from_file(thumb_path)
		if cached != null:
			return cached
	var im := Image.load_from_file(path)
	if im == null:
		return null
	# Corrupt/unsupported files can decode to a 0-sized image; resizing those
	# trips "Image height must be greater than 0" — skip them entirely.
	if im.get_width() <= 0 or im.get_height() <= 0:
		return null
	if im.get_width() > THUMB_MAX_W:
		# Image.resize() has no aspect-preserving shorthand — compute the
		# scaled height explicitly (passing -1 trips "height must be > 0").
		# BILINEAR (not LANCZOS): at 360px thumbnails the quality difference is
		# invisible, and LANCZOS on a multi-megapixel original is a main-thread
		# stall the first time a folder is viewed.
		var new_h := int(round(float(im.get_height()) * float(THUMB_MAX_W) / float(im.get_width())))
		if new_h > 0:
			im.resize(THUMB_MAX_W, new_h, Image.INTERPOLATE_BILINEAR)
	if not thumb_path.is_empty():
		_ensure_dir(thumb_path.get_base_dir())
		im.save_webp(thumb_path, true, 0.85)
	return im

func _thumb_path_for(path: String) -> String:
	# Only OS-absolute files inside the image media folder get a disk cache;
	# res://-style paths skip it.
	var base := String(_media_folders.get("image", "")).trim_suffix("/")
	if base.is_empty() or not path.begins_with(base):
		return ""
	var rel := path.trim_prefix(base).trim_prefix("/")
	return base.path_join(THUMB_DIR).path_join(rel + ".webp")

func _ensure_dir(dir_path: String) -> void:
	if dir_path.is_empty() or DirAccess.dir_exists_absolute(dir_path):
		return
	DirAccess.make_dir_recursive_absolute(dir_path)

# --- pane scrolling (touch drag + keyboard; wheel is native) ------------------

var _scroll_touch: Dictionary = {}

func _setup_scroll_input(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	var cb := Callable(self, "_on_scroll_touch_input").bind(scroll)
	if not scroll.gui_input.is_connected(cb):
		scroll.gui_input.connect(cb)

func _on_scroll_touch_input(event: InputEvent, scroll: ScrollContainer) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_scroll_touch[scroll.get_instance_id()] = st.position
			# Tapping a pane should hand keyboard focus away from the composer
			# so arrow keys scroll the pane instead of typing.
			if prompt_text_edit != null:
				prompt_text_edit.release_focus()
		else:
			_scroll_touch.erase(scroll.get_instance_id())
	elif event is InputEventScreenDrag:
		var id := scroll.get_instance_id()
		if not _scroll_touch.has(id):
			return
		var dr := event as InputEventScreenDrag
		var delta_y: float = dr.position.y - _scroll_touch[id].y
		_scroll_touch[id] = dr.position
		scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - int(delta_y))
	elif event is InputEventMouseButton:
		# Mouse-drag panning (hold left button and drag) on blank pane area.
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_scroll_touch[scroll.get_instance_id()] = mb.position
			else:
				_scroll_touch.erase(scroll.get_instance_id())
	elif event is InputEventMouseMotion:
		var id := scroll.get_instance_id()
		if not _scroll_touch.has(id):
			return
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			return
		var prev: Vector2 = _scroll_touch[id]
		_scroll_touch[id] = mm.position
		scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - int(mm.position.y - prev.y))

func _active_pane_scroll() -> ScrollContainer:
	match _active_tab:
		"gallery":
			return gallery_list.get_parent() as ScrollContainer
		"jukebox":
			return track_list.get_parent() as ScrollContainer
		"markdown":
			return markdown_text.get_parent().get_parent() as ScrollContainer
		"actions":
			return actions_text.get_parent().get_parent() as ScrollContainer
		_:
			return null

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed:
		return
	# ESC closes an open lightbox before anything else claims the key.
	if (event as InputEventKey).keycode == KEY_ESCAPE and _lightbox != null and _lightbox.is_open():
		_lightbox.close()
		get_viewport().set_input_as_handled()
		return
	# ESC cancels voice mode (stop listening / talking) before the viewer.
	if (event as InputEventKey).keycode == KEY_ESCAPE and _voice_mode_active:
		_cancel_voice()
		get_viewport().set_input_as_handled()
		return
	# ESC also closes the artefact viewer when no lightbox is open.
	if (event as InputEventKey).keycode == KEY_ESCAPE and _viewer_visible():
		_toggle_viewer()
		get_viewport().set_input_as_handled()
		return
	# Typing in the composer wins over pane scrolling.
	if prompt_text_edit != null and prompt_text_edit.has_focus():
		return
	var scroll := _active_pane_scroll()
	if scroll == null:
		return
	var step := 64
	var page := maxi(120, scroll.size.y - 40)
	match (event as InputEventKey).keycode:
		KEY_UP, KEY_LEFT:
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - step)
		KEY_DOWN, KEY_RIGHT:
			scroll.scroll_vertical += step
		KEY_PAGEUP:
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - page)
		KEY_PAGEDOWN:
			scroll.scroll_vertical += page
		KEY_HOME:
			scroll.scroll_vertical = 0
		KEY_END:
			scroll.scroll_vertical = 999999
		_:
			return
	get_viewport().set_input_as_handled()

# --- lightbox (delegated to image_lightbox.gd) -------------------------------

var _lightbox: Node = null

func _open_image_lightbox(tex: Texture2D, source_rect: Rect2 = Rect2()) -> void:
	if _lightbox == null:
		_lightbox = preload("res://scripts/image_lightbox.gd").new()
		add_child(_lightbox)
		_lightbox.setup(self)
	_lightbox.open(tex, source_rect, _on_lightbox_closed)

func _on_lightbox_closed() -> void:
	# The lightbox is gone — the gallery may animate again if it is showing.
	_restart_gallery_mode_timer()

## Open the lightbox on a gallery image: the full-resolution original when it
## loads, falling back to the cached thumbnail so a file that won't decode
## (cloud placeholder, odd format, …) still opens full-screen instead of
## silently doing nothing.
func _open_gallery_image(path: String, thumb: Control) -> void:
	var full := _load_res(path)
	if not (full is Texture2D):
		push_warning("JO: gallery image failed to load at full size, using thumbnail: %s" % path)
		full = _load_gallery_thumb(path)
	if full is Texture2D:
		_open_image_lightbox(full, thumb.get_global_rect())

# --- theme / locale / misc ---------------------------------------------------

func _promote_top_bar() -> void:
	# The top bar is ONE piece across the whole window (with its dotted
	# underline); the two panes (chat + artefacts) sit underneath it. Reparent
	# at runtime so the @onready node refs stay valid.
	var root := get_node_or_null("RootVBox") as VBoxContainer
	var conv_vbox := get_node_or_null("RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationMargin/ConversationVBox")
	if root == null or conv_vbox == null:
		return
	var header := conv_vbox.get_node_or_null("ConversationHeader")
	var divider := conv_vbox.get_node_or_null("HeaderDivider")
	if header == null:
		return
	if header.get_parent() != null:
		header.get_parent().remove_child(header)
	root.add_child(header)
	root.move_child(header, 0)
	if divider != null:
		if divider.get_parent() != null:
			divider.get_parent().remove_child(divider)
		root.add_child(divider)
		root.move_child(divider, 1)

## Move the skills dropdown out of the artefact viewer header and into the
## top bar, right after the context name badge. Reparented at runtime (the
## same remove-then-add pattern as _promote_top_bar) so the @onready ref and
## all wiring stay valid.
func _move_skills_to_topbar() -> void:
	if skills_dropdown == null:
		return
	# The top bar (ConversationHeader) is promoted to the root at runtime, so
	# its old path under ConversationVBox is stale. Resolve it through a child
	# we already hold instead of a hardcoded path.
	var header := conversation_title.get_parent() as HBoxContainer if conversation_title != null else null
	if header == null:
		header = get_node_or_null("RootVBox/ConversationHeader") as HBoxContainer
	if header == null or skills_dropdown.get_parent() == header:
		return
	var old_parent := skills_dropdown.get_parent()
	if old_parent != null:
		old_parent.remove_child(skills_dropdown)
		# The viewer header only ever held the dropdown — now empty, collapse it
		# so the artefact tabs sit at the very top of the pane.
		old_parent.visible = false
	header.add_child(skills_dropdown)
	# Sit just before the History button (right column), so the conversation
	# title follows the name badge and the dropdown lives beside history.
	var hist_idx := header.find_child("HistoryButton", true, false)
	if hist_idx != null:
		header.move_child(skills_dropdown, hist_idx.get_index())
	else:
		header.add_child(skills_dropdown)

func _apply_theme() -> void:
	if config_manager == null:
		return
	if theme_manager == null:
		theme_manager = preload("res://scripts/theme_manager.gd").new()
		theme_manager.config_manager = config_manager
	if _styles == null:
		_styles = preload("res://scripts/bubble_styles.gd").new()
		_styles.setup(config_manager, theme_manager, Callable(self, "_tr"))
	# Keep the standardized widget factory's theme reference in step (idempotent).
	_get_widgets().setup(theme_manager)
	_pal = theme_manager.palette()
	COLOR_USER_ACCENT = theme_manager.col("user_accent", COLOR_USER_ACCENT)
	COLOR_ASSISTANT_ACCENT = theme_manager.col("assistant_accent", COLOR_ASSISTANT_ACCENT)
	COLOR_ERROR_ACCENT = theme_manager.col("error_accent", COLOR_ERROR_ACCENT)
	COLOR_MUTED_TEXT = theme_manager.col("muted", COLOR_MUTED_TEXT)
	COLOR_BODY_TEXT = theme_manager.col("text", COLOR_BODY_TEXT)
	# Viewer text panes need the themed body colour or default-theme dark text
	# is invisible on the dark background.
	if markdown_text != null:
		markdown_text.add_theme_color_override("default_color", COLOR_BODY_TEXT)
	if actions_text != null:
		actions_text.add_theme_color_override("default_color", COLOR_BODY_TEXT)
	if conversation_panel != null:
		var conv_style := _pane_style(_pal_col("message_area", Color(0.04, 0.04, 0.05, 1.0)))
		conv_style.content_margin_left = 10
		conv_style.content_margin_right = 10
		conv_style.content_margin_top = 8
		conv_style.content_margin_bottom = 8
		conversation_panel.add_theme_stylebox_override("panel", conv_style)
	if viewer_panel != null:
		viewer_panel.add_theme_stylebox_override("panel", _pane_style(_pal_col("message_area", Color(0.04, 0.04, 0.05, 1.0))))
	if composer_panel != null:
		composer_panel.add_theme_stylebox_override("panel", _pane_style(_pal_col("composer", Color(0.12, 0.13, 0.15, 1.0))))
	var border_col := _pal_col("border", Color(1, 1, 1, 0.08))
	for path in [
		"RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerIconsDivider"
	]:
		var cr: Node = get_node_or_null(path)
		if cr is ColorRect:
			(cr as ColorRect).color = border_col
	for path in [
		"RootVBox/MainSplit/ChatVBox/ConversationPanel/ConversationBorder",
		"RootVBox/MainSplit/ChatVBox/ComposerPanel/ComposerVBox/ComposerBorder"
	]:
		var eb: Node = get_node_or_null(path)
		if eb != null and "color" in eb:
			eb.set("color", border_col)
	if _send_avatar != null and _send_avatar.has_method("set_palette"):
		var dust: Array = theme_manager.palette_colors()
		if not dust.is_empty():
			_send_avatar.set_palette(dust)
	if busy_pole != null:
		if "color_a" in busy_pole:
			busy_pole.set("color_a", COLOR_USER_ACCENT)
			busy_pole.set("color_b", _pal_col("panel_inner", Color(0.1, 0.11, 0.14)))
			busy_pole.call("_rebuild_glows")

var theme_manager: RefCounted = null
var _pal := {}

func _pal_col(key: String, fallback: Color) -> Color:
	if _styles != null:
		return _styles.pal_col(key, fallback)
	if theme_manager == null:
		return fallback
	return theme_manager.col(key, fallback)

## Lazy accessor for the standardized widget factory (ui_widgets.gd). Created on
## first use, so button setup never depends on _apply_theme() having run; the
## theme reference is re-synced on every _apply_theme().
func _get_widgets() -> RefCounted:
	if _widgets == null:
		_widgets = preload("res://scripts/ui_widgets.gd").new()
		_widgets.setup(theme_manager)
	return _widgets

func initialize_ui() -> void:
	# Rich-text panes size to their content: fit_content makes the minimum
	# height equal the content height so the scroll containers scroll properly
	# (without it the labels collapse to 0px inside their ScrollContainers).
	if markdown_text != null:
		# Line/paragraph separation comes from the Messages settings so changes
		# there apply to the about pane too.
		_style_body_rich_text(markdown_text)
		markdown_text.fit_content = true
		# Clickable links in the about pane open via the browser handler.
		if not markdown_text.meta_clicked.is_connected(_web_open):
			markdown_text.meta_clicked.connect(_web_open)
	if actions_text != null:
		actions_text.fit_content = true
	# Touch-drag + keyboard scrolling for every scrollable viewer pane.
	_setup_scroll_input(gallery_list.get_parent() as ScrollContainer)
	if track_list != null:
		_setup_scroll_input(track_list.get_parent() as ScrollContainer)
	if markdown_text != null:
		_setup_scroll_input(markdown_text.get_parent().get_parent() as ScrollContainer)
	if actions_text != null:
		_setup_scroll_input(actions_text.get_parent().get_parent() as ScrollContainer)
	_setup_gallery_mode_bar()
	_move_skills_to_topbar()
	# Keep the ✕ vertically centred with the tabs + mode dropdown in the row.
	if viewer_toggle != null:
		viewer_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The composer action bar (icons / busy strip / error) holds a constant
	# height so swapping between them never resizes the composer.
	if error_strip != null:
		error_strip.custom_minimum_size = Vector2(0, 44)
	_setup_voice_ui()
	setup_skills_dropdown()
	_update_capability_toggles()
	_set_status(_tr("ui.status_loading_models"))
	send_button.pressed.connect(_on_send_button_pressed)
	attach_file_button.pressed.connect(_on_attach_file_pressed)
	attach_image_button.pressed.connect(_on_attach_image_pressed)
	attach_file_dialog.file_selected.connect(_on_attach_file_selected)
	attach_image_dialog.file_selected.connect(_on_attach_image_selected)
	config_button.pressed.connect(_on_config_button_pressed)
	new_agent_button.pressed.connect(_on_new_agent_pressed)
	history_button.pressed.connect(_toggle_history_popup)
	# Clicking the top-bar title also opens the history selector.
	conversation_title.pressed.connect(_toggle_history_popup)
	# The JO name badge opens history too (same as the title).
	if context_name_label != null:
		context_name_label.mouse_filter = Control.MOUSE_FILTER_STOP
		context_name_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		context_name_label.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton:
				var mb := event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					_toggle_history_popup())
	artefacts_button.pressed.connect(_toggle_viewer)
	delete_button.pressed.connect(_on_delete_pressed)
	skills_dropdown.item_selected.connect(_on_skill_selected)
	prompt_text_edit.gui_input.connect(_on_prompt_gui_input)
	prompt_text_edit.text_changed.connect(_on_prompt_text_changed)
	prompt_text_edit.caret_changed.connect(_update_autocomplete)
	model_catalog.refresh_all()
	_update_composer_availability()
	_update_request_ui_state()
	_setup_viewer_tabs()

func _update_autocomplete_styles() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.11, 0.11, 0.12, 1.0)
	panel_style.border_color = Color(0.32, 0.42, 0.58, 1.0)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 6
	panel_style.content_margin_right = 6
	panel_style.content_margin_top = 6
	panel_style.content_margin_bottom = 6
	autocomplete_panel.add_theme_stylebox_override("panel", panel_style)

func _update_send_pulse() -> void:
	if _send_avatar == null:
		return
	if _request_busy:
		_send_avatar.set_mood("busy")
	elif prompt_text_edit != null and prompt_text_edit.text.strip_edges().is_empty():
		_send_avatar.set_mood("idle")
	else:
		_send_avatar.set_mood("ready")

func _active_messages_count() -> int:
	# Source of truth for "is there a conversation": the restored history.
	# On-screen children are polluted by status panels / empty-state hints,
	# so they must not decide the bootstrap path.
	if chat_history != null:
		return chat_history.get_active_messages().size()
	return 0

# --- voice interaction ------------------------------------------------------
# One-shot dictation (the 🎙 icon) and continuous talk mode (the 🗣 toggle):
# mic → VAD → utterance FSM → OpenAI transcription → a message. While
# listening the action bar becomes a spectrum analyser and the stardust
# avatar flies to the top-middle of the chat and grows to 300%, animating
# for listening and speaking. The composer and send button step aside.

const VOICE_AVATAR_SCALE := 3.0

var _voice_session: Node = null
var _voice_capture: Node = null
var _voice_stt: RefCounted = null
var _voice_speech_button: Button = null
var _voice_talk_button: Button = null
var _voice_spectrum: Control = null
var _voice_spacer: Control = null
var _voice_avatar_host: Control = null
var _voice_avatar: Control = null
var _voice_mode_active := false
var _avatar_flying := false

func _setup_voice_ui() -> void:
	if composer_icons == null or _voice_speech_button != null:
		return
	# --- the pipeline ---
	_voice_capture = preload("res://scripts/voice/voice_capture.gd").new()
	add_child(_voice_capture)
	_voice_stt = preload("res://scripts/voice/voice_stt.gd").new()
	_voice_stt.setup(self)
	_voice_session = preload("res://scripts/voice/voice_session.gd").new()
	add_child(_voice_session)
	_voice_session.setup(
		_voice_capture,
		preload("res://scripts/voice/voice_vad.gd").new(),
		preload("res://scripts/voice/voice_fsm.gd").new(),
		preload("res://scripts/voice/voice_wake.gd").new(),
		_voice_stt
	)
	_apply_voice_settings()
	_voice_session.level.connect(_on_voice_level)
	_voice_session.transcript.connect(_on_voice_transcript)
	_voice_session.failed.connect(_on_voice_failed)
	_voice_session.listening_changed.connect(_on_voice_listening)
	_voice_session.phase_changed.connect(_on_voice_phase)
	_voice_session.wake_matched.connect(_on_voice_wake_matched)
	_voice_capture.level.connect(_voice_session.feed_level)
	# --- spectrum analyser: the action bar's face while listening ---
	_voice_spectrum = preload("res://scripts/voice/voice_spectrum.gd").new()
	_voice_spectrum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_spectrum.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_voice_spectrum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_spectrum.visible = false
	composer_icons.add_child(_voice_spectrum)
	# --- speech icon (one-shot) + talk toggle (right) --- built by the shared
	# icon-button factory so every icon shares one hover / press / selected look.
	_voice_speech_button = _get_widgets().icon_button({
		"text": "🎙",
		"tooltip": _tr("ui.voice_speech_tooltip"),
		"size": 44,
		"font_size": 18,
	})
	_voice_speech_button.pressed.connect(_on_voice_speech_pressed)
	composer_icons.add_child(_voice_speech_button)
	_voice_talk_button = _get_widgets().icon_button({
		"text": "🗣",
		"tooltip": _tr("ui.voice_talk_tooltip"),
		"size": 44,
		"font_size": 18,
		"toggle": true,
	})
	_voice_talk_button.toggled.connect(_on_voice_talk_toggled)
	composer_icons.add_child(_voice_talk_button)
	# A flexible spacer keeps the talk toggle hard-right in every state.
	_voice_spacer = Control.new()
	_voice_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composer_icons.add_child(_voice_spacer)
	# The attach icons and busy pole now live inside the prompt field, so this
	# row is voice-only: [speech, spacer(expand), spectrum(expand,hidden), talk].
	composer_icons.move_child(_voice_speech_button, 0)
	composer_icons.move_child(_voice_spacer, 1)
	composer_icons.move_child(_voice_spectrum, 2)
	composer_icons.move_child(_voice_talk_button, 3)
	# --- avatar host: a full-rect, click-through overlay over the app ---
	_voice_avatar_host = Control.new()
	_voice_avatar_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_avatar_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_voice_avatar_host)

## Push every voice setting into the live pipeline: the STT door (explicit
## endpoint wins, else the active provider's), the VAD thresholds, the wake
## word, barge-in, and speak-replies. Called at setup and on config save.
func _apply_voice_settings() -> void:
	if config_manager == null:
		return
	var base := String(config_manager.get_setting("voice_stt_endpoint", ""))
	var provider_id := String(config_manager.get_setting("active_provider", ""))
	var providers: Variant = config_manager.config.get("providers", {})
	if base.is_empty() and providers is Dictionary:
		var p: Variant = providers.get(provider_id, {})
		if p is Dictionary:
			base = String(p.get("endpoint", ""))
	var model := String(config_manager.get_setting("voice_stt_model", "whisper-1"))
	var key := String(config_manager.get_setting("voice_stt_api_key", ""))
	if key.is_empty() and providers is Dictionary:
		var p: Variant = providers.get(provider_id, {})
		if p is Dictionary:
			key = String(p.get("api_key", ""))
	if _voice_stt != null:
		_voice_stt.configure(base, model, key)
	if _voice_session == null:
		return
	var vad: RefCounted = _voice_session.vad
	if vad != null and vad.has_method("set_tune"):
		vad.call("set_tune",
			float(config_manager.get_setting("voice_vad_open", 0.12)),
			float(config_manager.get_setting("voice_vad_close", 0.06)))
	var wake: RefCounted = _voice_session.wake
	if wake != null and wake.has_method("set_words"):
		var ww := String(config_manager.get_setting("voice_wake_word", "hey"))
		wake.call("set_words", [ww] if not ww.is_empty() else ["hey"])
	_voice_session.set_barge_in(bool(config_manager.get_setting("voice_barge_in", true)))
	_voice_session.set_speak_enabled(bool(config_manager.get_setting("voice_speak", false)))

# --- voice mode layout ------------------------------------------------------

func _enter_voice_mode() -> void:
	if _voice_mode_active:
		return
	_voice_mode_active = true
	var row := prompt_text_edit.get_parent() as Control
	if row != null:
		row.visible = false
	attach_file_button.visible = false
	attach_image_button.visible = false
	if _voice_speech_button != null:
		_voice_speech_button.visible = false
	if busy_pole != null:
		busy_pole.visible = false
	if _voice_spacer != null:
		_voice_spacer.visible = false
	if _voice_spectrum != null:
		_voice_spectrum.visible = true
	_enter_voice_avatar()

func _exit_voice_mode() -> void:
	if not _voice_mode_active:
		return
	_voice_mode_active = false
	var row := prompt_text_edit.get_parent() as Control
	if row != null:
		row.visible = true
	attach_file_button.visible = true
	attach_image_button.visible = true
	if _voice_speech_button != null:
		_voice_speech_button.visible = true
	if _voice_spacer != null:
		_voice_spacer.visible = true
	if _voice_spectrum != null:
		_voice_spectrum.visible = false
		_voice_spectrum.clear()
	_exit_voice_avatar()

# The avatar flies from the send button to the top-middle of the chat and
# grows to 300%. It is a dedicated instance so the live send avatar is never
# reparented mid-flight; the composer row (holding it) is hidden meanwhile,
# so on screen exactly one avatar moves.
func _enter_voice_avatar() -> void:
	if _voice_avatar != null or _voice_avatar_host == null:
		return
	_voice_avatar = preload("res://scripts/stardust_avatar.gd").new()
	_voice_avatar.modulate.a = 0.5  # resting dim; the wake word flashes it to full
	if _send_avatar != null and _send_avatar.has_method("set_palette"):
		_voice_avatar.set_palette(_send_avatar.DUST)
	_voice_avatar.size = Vector2(48, 48)
	_voice_avatar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_voice_avatar_host.add_child(_voice_avatar)
	_avatar_flying = true
	# Start where the send button sits.
	var host_gpos := _voice_avatar_host.get_global_position()
	var start := send_button.get_global_rect().get_center() - Vector2(24, 24) - host_gpos
	_voice_avatar.position = start
	_voice_avatar.scale = Vector2.ONE
	var target := _chat_top_center_host() - Vector2(24, 24) * VOICE_AVATAR_SCALE
	var tw := _voice_avatar.create_tween()
	tw.set_parallel(true)
	tw.tween_property(_voice_avatar, "position", target, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_voice_avatar, "scale", Vector2(VOICE_AVATAR_SCALE, VOICE_AVATAR_SCALE), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.finished.connect(func() -> void: _avatar_flying = false)

func _exit_voice_avatar() -> void:
	if _voice_avatar == null:
		return
	var av := _voice_avatar
	_voice_avatar = null
	var host_gpos := _voice_avatar_host.get_global_position()
	var back := send_button.get_global_rect().get_center() - Vector2(24, 24) - host_gpos
	var tw := av.create_tween()
	tw.set_parallel(true)
	tw.tween_property(av, "position", back, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(av, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.finished.connect(func() -> void:
		if is_instance_valid(av):
			av.queue_free())

func _chat_top_center_host() -> Vector2:
	if conversation_panel == null or _voice_avatar_host == null:
		return Vector2(200, 60)
	var r := conversation_panel.get_global_rect()
	return Vector2(r.position.x + r.size.x * 0.5, r.position.y + 48.0) - _voice_avatar_host.get_global_position()

# --- voice event handlers ---------------------------------------------------

func _on_voice_level(value: float) -> void:
	if _voice_spectrum != null and _voice_mode_active:
		_voice_spectrum.push(value)
	# Listening animation: the avatar breathes with the mic level.
	if _voice_avatar != null and not _avatar_flying:
		var s := VOICE_AVATAR_SCALE + value * 0.45
		_voice_avatar.scale = Vector2(s, s)
	# Barge-in: talking over an in-flight answer cancels it and captures afresh.
	if _voice_mode_active and _request_busy and value > 0.2 and _voice_session != null and _voice_session.is_active():
		ai_handler.cancel_current_request()

func _on_voice_wake_matched(_text: String) -> void:
	# Acknowledge the wake word: flash the resting avatar from 50% to full and
	# back, so "hey" visibly registers before the command is spoken.
	if _voice_avatar == null or not is_instance_valid(_voice_avatar):
		return
	var tw := _voice_avatar.create_tween()
	tw.tween_property(_voice_avatar, "modulate:a", 1.0, 0.12)
	tw.tween_interval(0.3)
	tw.tween_property(_voice_avatar, "modulate:a", 0.5, 0.45)

func _on_voice_transcript(text: String) -> void:
	if text.is_empty():
		return
	# A dictated message: drop it in the composer and send it through the
	# normal path so history/queue/metadata all behave identically.
	if prompt_text_edit != null:
		prompt_text_edit.text = text
	_on_send_button_pressed()

func _on_voice_failed(code: String, detail: String) -> void:
	_show_voice_error(code, detail)

func _show_voice_error(code: String, detail: String) -> void:
	var key := "oops.voice_" + code
	var text := _tr(key)
	if text == key:
		text = _tr("oops.error")
	if not detail.is_empty():
		text += " — " + detail
	if error_label != null:
		error_label.text = text
	if composer_icons != null:
		composer_icons.visible = false
	if error_strip != null:
		error_strip.visible = true
	# Voice failed → leave voice mode cleanly.
	if _voice_session != null and _voice_session.is_active():
		_voice_session.stop()
	if _voice_talk_button != null:
		_voice_talk_button.set_pressed_no_signal(false)
	_exit_voice_mode()

func _on_voice_listening(active: bool) -> void:
	if _voice_talk_button != null:
		_voice_talk_button.set_pressed_no_signal(active and _voice_session != null and _voice_session.mode == "talk")
	if _voice_spectrum != null:
		_voice_spectrum.set_active(active)
	if not active:
		_exit_voice_mode()

func _on_voice_phase(_phase: int) -> void:
	# Speaking animation: while a response is in flight in voice mode the
	# avatar "speaks" (busy spin); idle otherwise.
	_update_voice_avatar_mood()

func _on_voice_speech_pressed() -> void:
	# One-shot dictation: press → listen → capture → transcribe → message.
	if _voice_session == null:
		return
	if _voice_session.is_active():
		_voice_session.stop()
		_exit_voice_mode()
		return
	_enter_voice_mode()
	if not _voice_session.start_oneshot():
		_voice_session.stop()
		_exit_voice_mode()

func _on_voice_talk_toggled(on: bool) -> void:
	# Talk toggle: continuous, wake-gated ("hey") two-way interaction.
	if _voice_session == null:
		return
	if on:
		_enter_voice_mode()
		if not _voice_session.start_talk():
			_voice_talk_button.set_pressed_no_signal(false)
			_voice_session.stop()
			_exit_voice_mode()
	else:
		_voice_session.stop()
		_exit_voice_mode()

## ESC (or any cancel) leaves voice mode cleanly: stop the mic, drop the
## toggle, and restore the composer.
func _cancel_voice() -> void:
	if _voice_session != null and _voice_session.is_active():
		_voice_session.stop()
	if _voice_talk_button != null:
		_voice_talk_button.set_pressed_no_signal(false)
	_exit_voice_mode()
