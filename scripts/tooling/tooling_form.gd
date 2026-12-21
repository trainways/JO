extends VBoxContainer

## ToolingForm — renders a whole inputSchema as one stack of labelled fields
## (TOOLING.md §9, §11). The control language mirrors scripts/onboarding_wizard.gd
## exactly — same widgets, same collection shapes, same forgiving-validation
## tone — so JO has ONE question vocabulary everywhere (phase 6 converges the
## wizard onto this builder; until then the languages are kept identical by hand).
##
## The form owns widgets and collection ONLY: validation rules live in
## ToolingSchema, phrasing lives in the panel (which owns the locale). Field
## warning labels are plumbed but phrasing-free — set_field_warning takes ready
## text.
##
## Widget map (mirrors the wizard): text→LineEdit, long_text→TextEdit,
## number→SpinBox, choice→OptionButton, toggle→CheckBox. A choice with no
## pre-fill match gets a disabled "" placeholder first, marked by meta, so
## approving can never fabricate an answer the user did not pick.

const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")

const PLACEHOLDER_META := "jo_tooling_placeholder"

const FIELD_SPACING := 14
const LONG_TEXT_MIN_HEIGHT := 72
const WARN_FONT_SIZE := 12
const TITLE_FONT_SIZE := 15
const DESC_FONT_SIZE := 13

var _fields: Array = []  # [{key, entry, control, warning: Label}]

func build(entries: Array, values: Dictionary = {}) -> void:
	clear_fields()
	add_theme_constant_override("separation", FIELD_SPACING)
	for entry_v in entries:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var key := str(entry.get("key", ""))
		if key.is_empty():
			continue
		var block := _build_field(entry, values.get(key, null))
		_fields.append(block)
		add_child(block.root)

func clear_fields() -> void:
	_fields.clear()
	for child in get_children():
		child.queue_free()

func get_values() -> Dictionary:
	var out := {}
	for f in _fields:
		out[f.key] = _collect(f.control)
	return out

func set_interactive(on: bool) -> void:
	for f in _fields:
		var c: Control = f.control
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE if not on else Control.MOUSE_FILTER_STOP
		if c is LineEdit:
			(c as LineEdit).editable = on
		elif c is TextEdit:
			(c as TextEdit).editable = on
		elif c is SpinBox:
			(c as SpinBox).editable = on
		elif c is OptionButton:
			(c as OptionButton).disabled = not on
		elif c is CheckBox:
			(c as CheckBox).disabled = not on

func set_field_warning(key: String, text: String) -> void:
	for f in _fields:
		if f.key == key:
			(f.warning as Label).text = text
			(f.warning as Label).visible = not text.is_empty()
			return

func clear_warnings() -> void:
	for f in _fields:
		(f.warning as Label).visible = false
		(f.warning as Label).text = ""

func field_count() -> int:
	return _fields.size()

# --- internals ---

func _build_field(entry: Dictionary, prefill: Variant) -> Dictionary:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)

	var title := str(entry.get("title", ""))
	if title.is_empty():
		title = str(entry.get("key", ""))
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(title_label)

	var desc := str(entry.get("description", ""))
	if not desc.is_empty():
		var desc_label := Label.new()
		desc_label.text = desc
		desc_label.add_theme_font_size_override("font_size", DESC_FONT_SIZE)
		desc_label.modulate.a = 0.75
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		root.add_child(desc_label)

	var control := _build_control(entry, prefill)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(control)

	var warning := Label.new()
	warning.add_theme_font_size_override("font_size", WARN_FONT_SIZE)
	warning.visible = false
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(warning)

	return {"key": str(entry.get("key", "")), "entry": entry, "control": control, "warning": warning, "root": root}

func _build_control(entry: Dictionary, prefill: Variant) -> Control:
	match str(entry.get("control", "")):
		"long_text":
			var te := TextEdit.new()
			te.custom_minimum_size.y = LONG_TEXT_MIN_HEIGHT
			te.text = str(prefill) if prefill != null else ""
			return te
		"number":
			var sb := SpinBox.new()
			sb.step = 1.0
			var lo := ToolingSchema.as_num(entry.get("minimum", NAN))
			var hi := ToolingSchema.as_num(entry.get("maximum", NAN))
			sb.min_value = -1e9 if _nan(lo) else lo
			sb.max_value = 1e9 if _nan(hi) else hi
			var start := ToolingSchema.as_num(prefill) if prefill != null else NAN
			if _nan(start):
				start = 0.0 if _nan(lo) else float(lo)
			sb.value = clampf(float(start), sb.min_value, sb.max_value)
			return sb
		"choice":
			var ob := OptionButton.new()
			var strings: Array = []
			for o in entry.get("options", []):
				strings.append(str(o))
			var want := str(prefill) if prefill != null else ""
			var match_idx := strings.find(want) if not want.is_empty() else -1
			if match_idx == -1:
				# No honest pre-fill: lead with a disabled placeholder so the
				# first real option is never silently "chosen" by default.
				ob.add_item("")
				ob.set_item_disabled(0, true)
				ob.set_meta(PLACEHOLDER_META, true)
				for s in strings:
					ob.add_item(s)
				ob.select(0)
			else:
				for s in strings:
					ob.add_item(s)
				ob.select(match_idx)
			return ob
		"toggle":
			var cb := CheckBox.new()
			cb.button_pressed = ToolingSchema.as_bool(prefill) if prefill != null else false
			return cb
		_:
			var le := LineEdit.new()
			le.text = str(prefill) if prefill != null else ""
			return le

func _collect(control: Control) -> Variant:
	if control is LineEdit:
		return (control as LineEdit).text
	if control is TextEdit:
		return (control as TextEdit).text
	if control is SpinBox:
		return (control as SpinBox).value
	if control is CheckBox:
		return (control as CheckBox).button_pressed
	if control is OptionButton:
		var ob := control as OptionButton
		var idx := ob.get_selected_id()
		var offset := 1 if ob.has_meta(PLACEHOLDER_META) else 0
		if idx - offset < 0:
			return null  # placeholder (or nothing) is not an answer
		return ob.get_item_text(idx)
	return null

static func _nan(v: float) -> bool:
	return v != v