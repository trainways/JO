extends RefCounted

## Pure schema vocabulary and validators for JO's capability system.
## Design contract: TOOLING.md §3–4. No IO, no nodes, no locales — faults and
## violations carry structured rules so riders can phrase them their own way
## (wizard warnings, error envelopes, panel labels).
##
## The control language is the one proven by the config-first onboarding
## wizard and the tooling-mode form renderer: one question vocabulary
## everywhere. Phase 6 converges onboarding.gd's internal validators onto
## this module so the vocabulary has a single owner (onboarding depends on
## tooling, never the reverse).

const CONTROLS := ["text", "number", "long_text", "choice", "toggle"]
const TEXT_CONTROLS := ["text", "long_text"]
const OUTPUT_FORMATS := ["text", "number", "bool", "markdown", "url", "image", "audio", "json"]
const AUDIENCES := ["user", "operator", "both"]

## Tools are operator-facing unless they explicitly declare otherwise.
const DEFAULT_AUDIENCE := "operator"

static var _id_regex: RegEx = null
static var _key_regex: RegEx = null

## Capability ids: lowercase alphanumerics with dashes/underscores. Spaces,
## capitals and colons are excluded by construction (parser law + the reserved
## affordance namespace image:/audio:/bookmark: can never be claimed).
static func is_valid_id(id: String) -> bool:
	if _id_regex == null:
		_id_regex = RegEx.new()
		_id_regex.compile("^[a-z][a-z0-9_-]*$")
	return _id_regex.search(id) != null

## Argument/context keys: dotted lowercase paths ("operator.name" nests under
## context.operator, matching the hello.md merge convention).
static func is_valid_key(key: String) -> bool:
	if _key_regex == null:
		_key_regex = RegEx.new()
		_key_regex.compile("^[a-z][a-z0-9_]*(\\.[a-z][a-z0-9_]*)*$")
	return _key_regex.search(key) != null

static func make_fault(code: String, detail: String = "") -> Dictionary:
	return {"code": code, "detail": detail}

## Lenient boolean coercion (frontmatter arrives as strings: "true", "yes", 1).
static func as_bool(v: Variant) -> bool:
	if v is bool:
		return v
	if v is int or v is float:
		return int(v) != 0
	var s := str(v).strip_edges().to_lower()
	return s == "true" or s == "yes" or s == "on" or s == "1"

## Numeric coercion; NAN when the value is not a real number.
static func as_num(v: Variant) -> float:
	if v is bool:
		return 1.0 if v else 0.0
	if v is int:
		return float(v)
	if v is float:
		return v
	var s := str(v).strip_edges()
	if s.is_empty() or not s.is_valid_float():
		return NAN
	return s.to_float()

## NaN guard — this engine build exposes no global isnan().
static func _nan_check(v: float) -> bool:
	return v != v

## Strict toggle acceptance: booleans, 0/1, and the honest word forms.
## Anything else is a wrong_type violation — "maybe" is not an answer.
static func is_toggle_value(v: Variant) -> bool:
	if v is bool:
		return true
	if v is int or v is float:
		return int(v) == 0 or int(v) == 1
	var s := str(v).strip_edges().to_lower()
	return s in ["true", "false", "yes", "no", "on", "off", "0", "1"]

static func _known_controls() -> String:
	return ", ".join(PackedStringArray(CONTROLS))

static func _known_formats() -> String:
	return ", ".join(PackedStringArray(OUTPUT_FORMATS))

## Structural validation of ONE input entry. Returns violation dicts
## ({rule, detail[, key]}) — an empty array means the entry is sound.
## Frontmatter scalars arrive as strings, so bounds are compared numerically.
static func validate_input_entry(entry: Variant, index: int = -1) -> Array:
	var out: Array = []
	var where := ("input entry %d" % index) if index >= 0 else "input entry"
	if not (entry is Dictionary):
		out.append({"rule": "not_a_mapping", "detail": "%s must be a key/control block" % where})
		return out
	var e: Dictionary = entry
	var key := str(e.get("key", ""))
	if key.is_empty():
		out.append({"rule": "missing_key", "detail": "%s needs a 'key'" % where, "key": ""})
	elif not is_valid_key(key):
		out.append({"rule": "bad_key", "detail": "'%s' is not a valid dotted key" % key, "key": key})
	var control := str(e.get("control", ""))
	if control.is_empty():
		out.append({"rule": "missing_control", "detail": "%s needs a 'control'" % where, "key": key})
	elif not (control in CONTROLS):
		out.append({
			"rule": "unknown_control",
			"detail": "%s control '%s' — known controls: %s" % [where, control, _known_controls()],
			"key": key,
		})
	else:
		var has_len := e.has("minLength") or e.has("maxLength")
		var has_rng := e.has("minimum") or e.has("maximum")
		if has_len and not (control in TEXT_CONTROLS):
			out.append({
				"rule": "misplaced_length_bound",
				"detail": "%s minLength/maxLength belong to text controls, not '%s'" % [where, control],
				"key": key,
			})
		if has_rng and control != "number":
			out.append({
				"rule": "misplaced_numeric_bound",
				"detail": "%s minimum/maximum belong to the number control, not '%s'" % [where, control],
				"key": key,
			})
		if has_len:
			var lo := as_num(e.get("minLength", 0))
			var hi := as_num(e.get("maxLength", 0))
			if not (_nan_check(lo) or _nan_check(hi)) and hi < lo:
				out.append({"rule": "bad_bounds", "detail": "%s maxLength is below minLength" % where, "key": key})
		if has_rng:
			var nlo := as_num(e.get("minimum", 0))
			var nhi := as_num(e.get("maximum", 0))
			if not (_nan_check(nlo) or _nan_check(nhi)) and nhi < nlo:
				out.append({"rule": "bad_bounds", "detail": "%s maximum is below minimum" % where, "key": key})
		if control == "choice":
			var opts: Variant = e.get("options", null)
			if not (opts is Array) or (opts as Array).is_empty():
				out.append({
					"rule": "choice_without_options",
					"detail": "%s is a choice control and needs a non-empty 'options' list" % where,
					"key": key,
				})
	return out

## Validates a whole input schema (must be an Array; the "[]" empty marker is
## resolved by the document layer before we get here).
static func validate_input_entries(entries: Variant) -> Array:
	var out: Array = []
	if not (entries is Array):
		out.append({"rule": "not_a_list", "detail": "inputSchema must be a list of entries"})
		return out
	var seen := {}
	for i in (entries as Array).size():
		var violations := validate_input_entry(entries[i], i)
		if violations.is_empty() and (entries[i] is Dictionary):
			var k := str((entries[i] as Dictionary).get("key", ""))
			if seen.has(k):
				violations = [{"rule": "duplicate_key", "detail": "input key '%s' appears twice" % k, "key": k}]
			else:
				seen[k] = true
		out.append_array(violations)
	return out

## Validates a whole output schema (same list discipline, render vocabulary).
static func validate_output_entries(entries: Variant) -> Array:
	var out: Array = []
	if not (entries is Array):
		out.append({"rule": "not_a_list", "detail": "outputSchema must be a list of entries"})
		return out
	var seen := {}
	for i in (entries as Array).size():
		var entry: Variant = entries[i]
		var where := "output entry %d" % i
		if not (entry is Dictionary):
			out.append({"rule": "not_a_mapping", "detail": "%s must be a key/format block" % where})
			continue
		var e: Dictionary = entry
		var key := str(e.get("key", ""))
		if key.is_empty():
			out.append({"rule": "missing_key", "detail": "%s needs a 'key'" % where})
		elif not is_valid_key(key):
			out.append({"rule": "bad_key", "detail": "'%s' is not a valid dotted key" % key})
		elif seen.has(key):
			out.append({"rule": "duplicate_key", "detail": "output key '%s' appears twice" % key})
		else:
			seen[key] = true
		var format := str(e.get("format", ""))
		if format.is_empty():
			out.append({"rule": "missing_format", "detail": "%s needs a 'format'" % where})
		elif not (format in OUTPUT_FORMATS):
			out.append({
				"rule": "unknown_format",
				"detail": "%s format '%s' — known formats: %s" % [where, format, _known_formats()],
			})
	return out

## Validates CALL ARGUMENTS against an already-structurally-sound input schema.
## Violations: {key, rule, …} with rule ∈ required | too_short | too_long |
## out_of_range | not_in_options | wrong_type. Riders wrap them as
## tooling.args_invalid faults; the panel phrases them per-field.
static func validate_args(args: Dictionary, entries: Array) -> Array:
	var out: Array = []
	for entry_v in entries:
		if not (entry_v is Dictionary):
			continue
		var e: Dictionary = entry_v
		var key := str(e.get("key", ""))
		if key.is_empty():
			continue
		var control := str(e.get("control", ""))
		var raw: Variant = args.get(key, null)
		var missing := raw == null or (raw is String and String(raw).strip_edges().is_empty())
		if as_bool(e.get("required", false)) and missing:
			out.append({"key": key, "rule": "required"})
			continue
		if missing:
			continue
		match control:
			"text", "long_text":
				var s := str(raw)
				var min_l := as_num(e.get("minLength", 0))
				var max_l := as_num(e.get("maxLength", 0))
				if not _nan_check(min_l) and s.length() < int(min_l):
					out.append({"key": key, "rule": "too_short", "min": int(min_l)})
				elif not _nan_check(max_l) and s.length() > int(max_l):
					out.append({"key": key, "rule": "too_long", "max": int(max_l)})
			"number":
				var n := as_num(raw)
				if _nan_check(n):
					out.append({"key": key, "rule": "wrong_type", "want": "number"})
					continue
				var lo := as_num(e.get("minimum", NAN))
				var hi := as_num(e.get("maximum", NAN))
				if not _nan_check(lo) and n < lo:
					out.append({"key": key, "rule": "out_of_range", "min": lo})
				elif not _nan_check(hi) and n > hi:
					out.append({"key": key, "rule": "out_of_range", "max": hi})
			"choice":
				var opts: Array = e.get("options", [])
				var strings: Array = []
				for o in opts:
					strings.append(str(o))
				if not (str(raw) in strings):
					out.append({"key": key, "rule": "not_in_options", "options": strings})
			"toggle":
				if not is_toggle_value(raw):
					out.append({"key": key, "rule": "wrong_type", "want": "true/false"})
	return out

## Validates a handler RESULT against an output schema. Violations:
## {key, rule: missing_key | wrong_type, detail}. Declared keys must be
## present and coerce to their format; extra keys pass through (D4 lenient).
static func validate_result(result: Variant, entries: Array) -> Array:
	var out: Array = []
	if not (result is Dictionary):
		return [{"key": "", "rule": "wrong_type", "detail": "result must be a Dictionary"}]
	var res: Dictionary = result
	for entry_v in entries:
		if not (entry_v is Dictionary):
			continue
		var e: Dictionary = entry_v
		var key := str(e.get("key", ""))
		if key.is_empty():
			continue
		if not res.has(key):
			out.append({"key": key, "rule": "missing_key", "detail": "output key '%s' absent" % key})
			continue
		var v: Variant = res[key]
		match str(e.get("format", "")):
			"text", "markdown", "url", "image", "audio":
				if not (v is String):
					out.append({"key": key, "rule": "wrong_type", "detail": "'%s' wants text, got %s" % [key, _type_name(v)]})
			"number":
				if _nan_check(as_num(v)):
					out.append({"key": key, "rule": "wrong_type", "detail": "'%s' wants a number, got %s" % [key, _type_name(v)]})
			"bool":
				if not is_toggle_value(v):
					out.append({"key": key, "rule": "wrong_type", "detail": "'%s' wants true/false, got %s" % [key, _type_name(v)]})
			"json":
				var ok_json := v is Dictionary or v is Array
				if not ok_json and v is String:
					ok_json = JSON.parse_string(String(v)) != null
				if not ok_json:
					out.append({"key": key, "rule": "wrong_type", "detail": "'%s' wants JSON, got %s" % [key, _type_name(v)]})
	return out

static func _type_name(v: Variant) -> String:
	if v == null:
		return "null"
	return type_string(typeof(v))

## Maps an input schema to the OpenAI-style parameters object used by the
## native tools-array serializer (TOOLING.md §6). Dotted keys ride through
## as property names verbatim.
static func input_to_json_schema(entries: Array) -> Dictionary:
	var props := {}
	var required: Array = []
	for entry_v in entries:
		if not (entry_v is Dictionary):
			continue
		var e: Dictionary = entry_v
		var key := str(e.get("key", ""))
		if key.is_empty():
			continue
		var prop := {}
		match str(e.get("control", "")):
			"text", "long_text":
				prop["type"] = "string"
				var min_l := as_num(e.get("minLength", NAN))
				var max_l := as_num(e.get("maxLength", NAN))
				if not _nan_check(min_l):
					prop["minLength"] = int(min_l)
				if not _nan_check(max_l):
					prop["maxLength"] = int(max_l)
			"number":
				prop["type"] = "number"
				var lo := as_num(e.get("minimum", NAN))
				var hi := as_num(e.get("maximum", NAN))
				if not _nan_check(lo):
					prop["minimum"] = lo
				if not _nan_check(hi):
					prop["maximum"] = hi
			"choice":
				prop["type"] = "string"
				var enums: Array = []
				for o in e.get("options", []):
					enums.append(str(o))
				prop["enum"] = enums
			"toggle":
				prop["type"] = "boolean"
			_:
				prop["type"] = "string"
		var desc := str(e.get("description", ""))
		if desc.is_empty():
			desc = str(e.get("title", ""))
		if not desc.is_empty():
			prop["description"] = desc
		props[key] = prop
		if as_bool(e.get("required", false)):
			required.append(key)
	return {"type": "object", "properties": props, "required": required}