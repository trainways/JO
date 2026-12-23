extends RefCounted
## Standardized interactive widgets for the JO chrome.
##
## One icon-button component and one chip style, so buttons share a single
## widget language — flat surface, no focus ring, consistent sizing, the shared
## R8 hover treatment, optional selectable (toggle) state — instead of every
## site re-rolling its own styling. Mirrors bubble_styles.gd: this owns no
## nodes and no UI state; callers create the control, parent it, and wire
## behaviour. Theme colours resolve through theme_manager (the single source of
## truth) with the same defaults the shell uses.

var theme_manager: RefCounted = null

func setup(themes: RefCounted) -> void:
	theme_manager = themes

func pal_col(key: String, fallback: Color) -> Color:
	if theme_manager == null:
		return fallback
	return theme_manager.col(key, fallback)

# --- shared hover treatment (R8) ---------------------------------------------

## Icons rest at 50% opacity and lift to full while hovered — the quiet, shared
## hover cue across the app.
const ICON_REST_ALPHA := 0.5

## Fade a button's opacity in/out on hover. Used by the icon button (and by
## callers that style a control the factory did not create).
func apply_hover_fade(button: Button, rest_alpha: float = ICON_REST_ALPHA) -> void:
	button.modulate.a = rest_alpha
	button.mouse_entered.connect(func() -> void:
		var tw := button.create_tween()
		tw.tween_property(button, "modulate:a", 1.0, 0.15)
	)
	button.mouse_exited.connect(func() -> void:
		var tw := button.create_tween()
		tw.tween_property(button, "modulate:a", rest_alpha, 0.15)
	)

# --- runtime-drawn icons -------------------------------------------------------

## The info icon (circle + "i"), drawn at runtime so the repo stays media-free.
## Distance-field coverage gives smooth edges at small sizes; callers pass the
## colour (theme muted text) and the pixel size.
func info_icon_texture(color: Color, size: int = 22) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size) * 0.5
	var radius := c - 2.0
	var stroke := 1.5
	var dot_r := radius * 0.13
	var stem_r := radius * 0.105
	var stem_y0 := radius * 0.02
	var stem_y1 := radius * 0.53
	for y in size:
		for x in size:
			var p := Vector2(float(x) + 0.5 - c, float(y) + 0.5 - c)
			var a := 0.0
			# Circle outline.
			a = maxf(a, clampf(stroke * 0.5 + 0.5 - absf(p.length() - radius), 0.0, 1.0))
			# "i" dot (upper).
			a = maxf(a, clampf(dot_r + 0.5 - (p - Vector2(0.0, -radius * 0.44)).length(), 0.0, 1.0))
			# "i" stem (capsule below the dot).
			var stem := Vector2(p.x, p.y - clampf(p.y, stem_y0, stem_y1))
			a = maxf(a, clampf(stem_r + 0.5 - stem.length(), 0.0, 1.0))
			img.set_pixel(x, y, Color(color.r, color.g, color.b, a))
	return ImageTexture.create_from_image(img)

# --- the canonical icon button ------------------------------------------------

## The one icon button. Flat, no focus ring, consistent sizing, shared hover
## treatment, optional selectable (toggle) state and optional filled stylebox
## (for floating / emphasised buttons). Everything a button needs is an opt;
## behaviour (pressed/toggled handlers) is wired by the caller.
##
## opts (all optional except `text`):
##   text, tooltip            String
##   size                     int            square minimum size (default 44)
##   min_size                 Vector2        override for non-square (e.g. tabs)
##   font_size                int            (default 18)
##   shrink_center            bool           (default true)
##   hover                    String         "fade" (default) | "none"
##   rest_alpha               float          hover-fade rest opacity (0.5)
##   toggle                   bool           selectable button (toggle_mode)
##   font_color, hover_font_color          Color
##   bg_color, hover_bg_color              Color   filled stylebox (both = filled)
##   border_color, hover_border_color      Color
##   border_width             int            (default 1)
##   corner_radius            int            (default 6)
##   shadow_size              int, shadow_color Color
##   margin_lr, margin_tb     int            stylebox content margins
func icon_button(opts: Dictionary) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.text = String(opts.get("text", ""))
	button.tooltip_text = String(opts.get("tooltip", ""))
	if opts.has("min_size"):
		button.custom_minimum_size = opts["min_size"]
	else:
		var s := int(opts.get("size", 44))
		button.custom_minimum_size = Vector2(s, s)
	if bool(opts.get("shrink_center", true)):
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.toggle_mode = bool(opts.get("toggle", false))
	button.add_theme_font_size_override("font_size", int(opts.get("font_size", 18)))

	# Filled stylebox (normal/hover/pressed/focus) when the button carries a
	# background, border, shadow, or explicit corner — i.e. anything beyond the
	# bare flat icon.
	var wants_box := opts.has("bg_color") or opts.has("border_color") \
		or opts.has("shadow_size") or opts.has("corner_radius")
	if wants_box:
		var corner := int(opts.get("corner_radius", 6))
		var margin_lr := int(opts.get("margin_lr", 3))
		var margin_tb := int(opts.get("margin_tb", 4))
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(opts.get("bg_color", Color(0, 0, 0, 0)))
		normal.set_corner_radius_all(corner)
		normal.content_margin_left = margin_lr
		normal.content_margin_right = margin_lr
		normal.content_margin_top = margin_tb
		normal.content_margin_bottom = margin_tb
		if opts.has("border_color"):
			normal.border_color = Color(opts["border_color"])
			normal.set_border_width_all(int(opts.get("border_width", 1)))
		if opts.has("shadow_size"):
			normal.shadow_size = int(opts["shadow_size"])
			normal.shadow_color = Color(opts.get("shadow_color", Color(0, 0, 0, 0.25)))
		var hover := normal.duplicate()
		if opts.has("hover_bg_color"):
			hover.bg_color = Color(opts["hover_bg_color"])
		if opts.has("hover_border_color"):
			hover.border_color = Color(opts["hover_border_color"])
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		button.add_theme_stylebox_override("focus", normal)

	if opts.has("font_color"):
		button.add_theme_color_override("font_color", Color(opts["font_color"]))
	if opts.has("hover_font_color"):
		button.add_theme_color_override("font_hover_color", Color(opts["hover_font_color"]))

	if String(opts.get("hover", "fade")) == "fade":
		apply_hover_fade(button, float(opts.get("rest_alpha", ICON_REST_ALPHA)))
	return button

# --- chips ---------------------------------------------------------------------

## The shared chip look (attachment previews, tags): a softly rounded, faintly
## bordered panel. Callers build the chip body; this owns only its surface so
## every chip reads the same.
func chip_style(opts: Dictionary = {}) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(opts.get("bg_color", Color(0.11, 0.13, 0.17, 1.0)))
	if opts.has("border_color"):
		style.border_color = Color(opts["border_color"])
		style.set_border_width_all(int(opts.get("border_width", 1)))
	style.set_corner_radius_all(int(opts.get("corner_radius", 8)))
	var m := int(opts.get("margin", 6))
	style.content_margin_left = m
	style.content_margin_right = m
	style.content_margin_top = m
	style.content_margin_bottom = m
	return style