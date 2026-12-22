extends RefCounted
## Organism-level widget factories: grouped controls (form rows and their field
## labels) so layouts stay consistent and DRY across the app. Complements
## ui_widgets.gd (the atom layer).
##
## These are palette-agnostic — colours and sizes arrive through `opts` — so
## they are static (no theme wiring) and usable from any screen. Callers build
## and style the control; these own the shared label look + row geometry so
## every settings row columns up the same way.

## A settings form-row label: the field name that sits beside its control.
## Fixed minimum width so the label column aligns; muted by default.
## opts: min_width (168), font_size (12), color, align_right (false), autowrap (false)
static func field_label(text: String, opts: Dictionary = {}) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = float(opts.get("min_width", 168.0))
	label.add_theme_font_size_override("font_size", int(opts.get("font_size", 12)))
	if opts.has("color"):
		label.add_theme_color_override("font_color", opts["color"])
	if bool(opts.get("align_right", false)):
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if bool(opts.get("autowrap", false)):
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

## A labelled settings row in a GridContainer: [field label][control], both
## expand-filled so the columns line up. The control is built and styled by the
## caller (its look is palette-specific); this owns the shared row geometry.
## opts: min_height (0 = leave the control's own height). The control's existing
## minimum WIDTH is preserved — only the height is set — so a styled control
## (e.g. an OptionButton with a 180px floor) keeps its width.
static func form_row(grid: GridContainer, label: Label, control: Control, opts: Dictionary = {}) -> void:
	grid.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var min_h := float(opts.get("min_height", 0.0))
	if min_h > 0.0:
		control.custom_minimum_size = Vector2(control.custom_minimum_size.x, min_h)
	grid.add_child(control)