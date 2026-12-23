extends RefCounted
## StyleBox / theme factories for the chat + toolbar UI.
##
## Reads settings (config_manager) and theme colours (theme_manager) but owns
## no nodes and no UI state — callers pass the control to style. Colour lookups
## go through theme_manager (the single source of truth), with the same defaults
## the shell uses, so theming stays consistent.

const DEF_USER_ACCENT := Color(0.42, 0.62, 1.0, 1.0)
const DEF_ASSISTANT_ACCENT := Color(0.62, 0.56, 0.95, 1.0)
const DEF_STATUS_ACCENT := Color(0.45, 0.78, 0.95, 1.0)
const DEF_ERROR_ACCENT := Color(0.95, 0.42, 0.42, 1.0)
const DEF_MUTED_TEXT := Color(0.62, 0.64, 0.7, 1.0)
const DEF_BODY_TEXT := Color(0.9, 0.91, 0.94, 1.0)

var config_manager: RefCounted = null
var theme_manager: RefCounted = null
var _tr := func(_key: String, _args: Array = []) -> String:
	return ""

func setup(cfg: RefCounted, themes: RefCounted, translate: Callable) -> void:
	config_manager = cfg
	theme_manager = themes
	if translate.is_valid():
		_tr = translate

# --- theme colours (theme_manager is the source of truth) ------------------

func pal_col(key: String, fallback: Color) -> Color:
	if theme_manager == null:
		return fallback
	return theme_manager.col(key, fallback)

func user_accent() -> Color:
	return pal_col("user_accent", DEF_USER_ACCENT)

func assistant_accent() -> Color:
	return pal_col("assistant_accent", DEF_ASSISTANT_ACCENT)

func status_accent() -> Color:
	return pal_col("status_accent", DEF_STATUS_ACCENT)

func error_accent() -> Color:
	return pal_col("error_accent", DEF_ERROR_ACCENT)

func muted_text() -> Color:
	return pal_col("muted", DEF_MUTED_TEXT)

func body_text() -> Color:
	return pal_col("text", DEF_BODY_TEXT)

# --- message bubbles --------------------------------------------------------

func show_bubble_backgrounds() -> bool:
	# Assistant bubble background is opt-in ("try both"); default is transparent.
	if config_manager == null:
		return false
	return bool(config_manager.get_setting("bubble_assistant_bg", false))

func user_backgrounds() -> bool:
	# User bubble background is ON by default (very dark neutral).
	if config_manager == null:
		return true
	return bool(config_manager.get_setting("bubble_user_bg", true))

func make_bubble_style(bg: Color, _accent: Color) -> StyleBoxFlat:
	# Message bubbles have no borders — background + corner radius only.
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

func bubble_style(bg: Color, accent: Color) -> StyleBox:
	# Backgrounds are optional (setting); default is a bare bubble.
	if not show_bubble_backgrounds():
		return StyleBoxEmpty.new()
	return make_bubble_style(bg, accent)

func bubble_light_assistant() -> bool:
	if config_manager == null:
		return true
	return bool(config_manager.get_setting("bubble_light_assistant", true))

func assistant_bubble_bg() -> Color:
	var base := pal_col("bubble", Color(0.14, 0.14, 0.16, 1.0))
	if bubble_light_assistant():
		return base.lerp(Color(1, 1, 1), 0.06)
	return base

func user_bubble_bg(alpha: float = 1.0) -> Color:
	# Very dark neutral (#040404) by default; themed override optional.
	var c := pal_col("bubble_user", Color(0.0157, 0.0157, 0.0157, 1.0))
	c.a = alpha
	return c

func user_bubble_style() -> StyleBoxFlat:
	# User messages get a dark background; assistant stays transparent by default.
	var style := StyleBoxFlat.new()
	style.bg_color = user_bubble_bg(1.0)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	# Slightly tighter at the bottom: the RichTextLabel body carries a few px of
	# font-descent space below the text, so an equal bottom margin reads as
	# "extra padding". This balances the bubble visually.
	style.content_margin_bottom = 6
	return style

# --- status / role / body text ---------------------------------------------

func make_status_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.14, 0.19, 1.0)
	style.border_color = Color(0.24, 0.34, 0.46, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func style_status_progress_bar(bar: ProgressBar) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.1, 0.14, 1.0)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = status_accent()
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)

func style_role_label(label: Label, accent: Color, role_text: String) -> void:
	label.text = role_text
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", accent)

func style_body_rich_text(label: RichTextLabel) -> void:
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.selection_enabled = true
	label.context_menu_enabled = true
	label.focus_mode = Control.FOCUS_CLICK
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("normal_font_size", 13)
	label.add_theme_color_override("default_color", body_text())
	# Line/paragraph spacing from the Messages settings (selections).
	label.add_theme_constant_override("line_separation", line_separation_px())
	label.add_theme_constant_override("paragraph_separation", paragraph_separation_px())

# Line spacing for message text, from the "message_line_spacing" setting.
func line_separation_px() -> int:
	match String(config_manager.get_setting("message_line_spacing", "normal") if config_manager else "normal"):
		"tight":
			return 0
		"relaxed":
			return 8
		"airy":
			return 12
		_:
			return 4

func paragraph_separation_px() -> int:
	match String(config_manager.get_setting("message_paragraph_spacing", "normal") if config_manager else "normal"):
		"tight":
			return 0
		"relaxed":
			return 10
		"airy":
			return 16
		_:
			return 6

# --- generic panels / toolbar ------------------------------------------------

func pane_style(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(8)
	return sb

func style_toolbar_button(button: Button, primary: bool) -> void:
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 20)
	var normal := StyleBoxFlat.new()
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 3
	normal.content_margin_right = 3
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	if primary:
		normal.bg_color = Color(0.28, 0.45, 0.95, 1.0)
		button.add_theme_color_override("font_color", Color(1, 1, 1, 1))
		button.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
		button.tooltip_text = String(_tr.call("ui.send_tooltip"))
	else:
		normal.bg_color = Color(0.18, 0.18, 0.2, 1.0)
		button.add_theme_color_override("font_color", Color(0.82, 0.82, 0.86, 1.0))
		button.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	var hover := normal.duplicate()
	if primary:
		hover.bg_color = Color(0.34, 0.52, 1.0, 1.0)
	else:
		hover.bg_color = Color(0.22, 0.22, 0.25, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", normal)

func style_toolbar_option(option: OptionButton) -> void:
	option.focus_mode = Control.FOCUS_NONE
	option.add_theme_font_size_override("font_size", 11)
	var normal := StyleBoxFlat.new()
	normal.bg_color = pal_col("panel_inner", Color(0.16, 0.16, 0.18, 1.0))
	normal.border_color = Color(0.28, 0.28, 0.32, 1.0)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 7
	normal.content_margin_right = 7
	normal.content_margin_top = 3
	normal.content_margin_bottom = 3
	option.add_theme_stylebox_override("normal", normal)
	option.add_theme_color_override("font_color", Color(0.85, 0.85, 0.88, 1.0))
	style_option_popup(option.get_popup())

func style_option_popup(popup: PopupMenu) -> void:
	popup.add_theme_font_size_override("font_separator_size", 11)
	popup.add_theme_color_override("font_separator_color", Color(0.58, 0.64, 0.78, 1.0))
	popup.add_theme_constant_override("separator_height", 26)
	popup.add_theme_color_override("font_color", Color(0.88, 0.9, 0.94, 1.0))
	popup.add_theme_color_override("font_hover_color", Color(0.96, 0.97, 0.99, 1.0))
	popup.add_theme_color_override("font_accelerator_color", Color(0.58, 0.64, 0.78, 1.0))

func style_header_icon_button(button: Button) -> void:
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 22)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 2
	normal.content_margin_right = 2
	normal.content_margin_top = 2
	normal.content_margin_bottom = 2
	var hover := normal.duplicate()
	hover.bg_color = Color(0.2, 0.2, 0.24, 1.0)
	button.add_theme_color_override("font_color", Color(0.78, 0.8, 0.86, 1.0))
	button.add_theme_color_override("font_hover_color", Color(0.95, 0.96, 0.98, 1.0))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)

# --- global hover / selection system (R8) -----------------------------------
## Everything selectable shares ONE hover treatment so the app feels uniform:
##   - Icons:            50% opacity at rest -> full on hover (shell `_apply_hover_fade`).
##   - Buttons:          subtle background lift on hover (StyleBox "hover").
##   - Text / list rows: a faint "selection bg" on hover (below).
## Colour lookups go through theme_manager so the effect follows the palette (R9).

const ICON_REST_ALPHA := 0.5

# Faint selection veil for hovered list/text rows; theme-overridable via the
# "selection" palette key, defaulting to a barely-there white.
func selection_bg() -> Color:
	return pal_col("selection", Color(1.0, 1.0, 1.0, 0.07))

# {normal, hover} StyleBoxes for a selectable row: transparent at rest, faint
# selection background on hover. Keeps rows flat so their content is untouched.
# `margin` preserves comfortable row padding (a bare StyleBox has none).
func selection_styles(corner_radius: int = 6, margin: int = 8) -> Dictionary:
	var rest := StyleBoxFlat.new()
	rest.bg_color = Color(0, 0, 0, 0)
	rest.set_corner_radius_all(corner_radius)
	rest.content_margin_left = margin
	rest.content_margin_right = margin
	rest.content_margin_top = margin - 2
	rest.content_margin_bottom = margin - 2
	var hover := StyleBoxFlat.new()
	hover.bg_color = selection_bg()
	hover.set_corner_radius_all(corner_radius)
	hover.content_margin_left = margin
	hover.content_margin_right = margin
	hover.content_margin_top = margin - 2
	hover.content_margin_bottom = margin - 2
	return {"normal": rest, "hover": hover}

# Apply the selection hover treatment to a Button used as a list row (history
# card, playlist row, bookmark). Callers that need custom font apply those
# separately; this only owns the normal/hover/pressed/focus styleboxes.
func apply_row_selection(button: Button, corner_radius: int = 6, margin: int = 8) -> void:
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	var styles := selection_styles(corner_radius, margin)
	button.add_theme_stylebox_override("normal", styles["normal"])
	button.add_theme_stylebox_override("hover", styles["hover"])
	button.add_theme_stylebox_override("pressed", styles["hover"])
	button.add_theme_stylebox_override("focus", styles["normal"])
