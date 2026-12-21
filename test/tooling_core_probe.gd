extends SceneTree

## Throwaway probe: the tooling pure core (SPEC §9 — probes live in test/,
## never in production scripts). Exercises headlessly, per TOOLING.md phase 1:
## identity/key vocabularies, entry validators (input + output), argument
## validation, the JSON-schema mapping, and full document parsing against the
## fixtures in test/fixtures/tooling/ plus synthetic edge-case documents.

const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")
const ToolingDocument := preload("res://scripts/tooling/tooling_document.gd")

const FIXTURE_DIR := "res://test/fixtures/tooling/"

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== tooling core probe ==")
	_test_ids_and_keys()
	_test_entry_validation()
	_test_output_validation()
	_test_args_validation()
	_test_json_schema_mapping()
	_test_documents()
	_test_synthetic_documents()
	print("== tooling core probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var t := f.get_as_text()
	f.close()
	return t

func _codes(result: Dictionary) -> Array:
	var out: Array = []
	for fault in result.get("faults", []):
		out.append(String(fault.get("code", "")))
	return out

func _has_fault(result: Dictionary, code: String, contains: String = "") -> bool:
	for fault in result.get("faults", []):
		if String(fault.get("code", "")) == code:
			if contains.is_empty() or contains in String(fault.get("detail", "")):
				return true
	return false

func _count_faults(result: Dictionary, code: String) -> int:
	var n := 0
	for c in _codes(result):
		if c == code:
			n += 1
	return n

# ---------------------------------------------------------------- identities

func _test_ids_and_keys() -> void:
	for good_id in ["a", "weather_now", "hello-world", "x9", "a_b-c"]:
		_check(ToolingSchema.is_valid_id(good_id), "id accepted: '%s'" % good_id)
	for bad_id in ["", "Abc", "1x", "-start", "_start", "a b", "image:3", "book mark", "日本語"]:
		_check(not ToolingSchema.is_valid_id(bad_id), "id rejected: '%s'" % bad_id)
	for good_key in ["place", "operator.name", "a.b.c", "x1_y"]:
		_check(ToolingSchema.is_valid_key(good_key), "key accepted: '%s'" % good_key)
	for bad_key in ["", "Place", "op..name", ".lead", "trail.", "a b", "with-dash"]:
		_check(not ToolingSchema.is_valid_key(bad_key), "key rejected: '%s'" % bad_key)

# ----------------------------------------------------------- entry validators

func _entry(control: String, extra: Dictionary = {}) -> Dictionary:
	var e := {"key": "field_x", "control": control}
	for k in extra:
		e[k] = extra[k]
	return e

func _rule_names(violations: Array) -> Array:
	var out: Array = []
	for v in violations:
		out.append(str(v.get("rule", "")))
	return out

func _test_entry_validation() -> void:
	var S := ToolingSchema
	_check(S.validate_input_entry(_entry("text"), 0).is_empty(), "text entry is sound")
	_check(S.validate_input_entry(_entry("long_text"), 0).is_empty(), "long_text entry is sound")
	_check(S.validate_input_entry(_entry("toggle"), 0).is_empty(), "toggle entry is sound")
	_check("unknown_control" in _rule_names(S.validate_input_entry(_entry("sparkle"), 0)), "unknown control named")
	_check("missing_control" in _rule_names(S.validate_input_entry({"key": "k"}, 0)), "missing control named")
	_check("missing_key" in _rule_names(S.validate_input_entry({"control": "text"}, 0)), "missing key named")
	_check("bad_key" in _rule_names(S.validate_input_entry({"key": "Bad Key", "control": "text"}, 0)), "bad key named")
	_check("choice_without_options" in _rule_names(S.validate_input_entry(_entry("choice"), 0)), "option-less choice named")
	_check(S.validate_input_entry(_entry("choice", {"options": ["a", "b"]}), 0).is_empty(), "choice with options is sound")
	_check("misplaced_length_bound" in _rule_names(S.validate_input_entry(_entry("number", {"minLength": 1}), 0)),
		"length bound on number named")
	_check("misplaced_numeric_bound" in _rule_names(S.validate_input_entry(_entry("text", {"minimum": 1}), 0)),
		"numeric bound on text named")
	_check("bad_bounds" in _rule_names(S.validate_input_entry(_entry("text", {"minLength": 5, "maxLength": 2}), 0)),
		"inverted length bounds named")
	_check("bad_bounds" in _rule_names(S.validate_input_entry(_entry("number", {"minimum": 5, "maximum": 2}), 0)),
		"inverted number bounds named")
	_check("not_a_mapping" in _rule_names(S.validate_input_entry("just a string", 3)), "non-mapping entry named")
	# List-level rules.
	_check("not_a_list" in _rule_names(S.validate_input_entries("nope")), "non-list schema named")
	var dupes := [{"key": "same", "control": "text"}, {"key": "same", "control": "text"}]
	_check("duplicate_key" in _rule_names(S.validate_input_entries(dupes)), "duplicate input keys named")

func _test_output_validation() -> void:
	var S := ToolingSchema
	var good_out := [{"key": "summary", "format": "text"}, {"key": "temp", "format": "number"}]
	_check(S.validate_output_entries(good_out).is_empty(), "output entries sound")
	_check("unknown_format" in _rule_names(S.validate_output_entries([{"key": "k", "format": "smoke"}])), "unknown format named")
	_check("missing_format" in _rule_names(S.validate_output_entries([{"key": "k"}])), "missing format named")
	_check("not_a_list" in _rule_names(S.validate_output_entries(7)), "non-list output schema named")
	_check("duplicate_key" in _rule_names(S.validate_output_entries(
		[{"key": "k", "format": "text"}, {"key": "k", "format": "url"}])), "duplicate output keys named")
	for fmt in S.OUTPUT_FORMATS:
		_check(S.validate_output_entries([{"key": "k", "format": fmt}]).is_empty(),
			"format known: %s" % fmt)

# ----------------------------------------------------------------- arguments

func _args(entries: Array, args: Dictionary) -> Array:
	return ToolingSchema.validate_args(args, entries)

func _test_args_validation() -> void:
	var text_entry := {"key": "place", "control": "text", "required": true, "minLength": 2, "maxLength": 4}
	var num_entry := {"key": "count", "control": "number", "minimum": 1, "maximum": 10}
	var choice_entry := {"key": "colour", "control": "choice", "options": ["red", "blue"]}
	var toggle_entry := {"key": "loud", "control": "toggle"}
	var optional := {"key": "note", "control": "text"}

	_check(_args([text_entry], {}).size() == 1 and _args([text_entry], {})[0].get("rule") == "required",
		"missing required named")
	_check(_args([text_entry], {"place": "   "}).size() == 1, "whitespace-only required counts as missing")
	_check(_args([text_entry], {"place": "ok"}).is_empty(), "valid text passes")
	var short := _args([text_entry], {"place": "x"})
	_check(short.size() == 1 and short[0].get("rule") == "too_short" and short[0].get("min") == 2, "too_short carries its bound")
	var long := _args([text_entry], {"place": "way too long now"})
	_check(long.size() == 1 and long[0].get("rule") == "too_long", "too_long named")
	_check(_args([num_entry], {"count": "3"}).is_empty(), "numeric string coerces and passes")
	var low := _args([num_entry], {"count": 0})
	_check(low.size() == 1 and low[0].get("rule") == "out_of_range" and low[0].get("min") == 1.0, "out_of_range low named")
	_check(_args([num_entry], {"count": 11}).size() == 1, "out_of_range high named")
	_check(_args([num_entry], {"count": "abc"})[0].get("rule") == "wrong_type", "non-numeric number named")
	_check(_args([choice_entry], {"colour": "red"}).is_empty(), "choice member passes")
	var wrong_colour := _args([choice_entry], {"colour": "purple"})
	_check(wrong_colour.size() == 1 and wrong_colour[0].get("rule") == "not_in_options", "choice outsider named")
	_check(_args([toggle_entry], {"loud": true}).is_empty(), "toggle boolean passes")
	_check(_args([toggle_entry], {"loud": "yes"}).is_empty(), "toggle 'yes' passes")
	_check(_args([toggle_entry], {"loud": 0}).is_empty(), "toggle 0 passes")
	_check(_args([toggle_entry], {"loud": "maybe"}).size() == 1, "toggle 'maybe' rejected")
	_check(_args([optional], {}).is_empty(), "absent optional passes silently")
	_check(_args([optional], {"note": null}).is_empty(), "explicit null optional passes")

# ------------------------------------------------------------ json serializer

func _test_json_schema_mapping() -> void:
	var entries := [
		{"key": "place", "control": "text", "required": true, "minLength": 2, "maxLength": 60,
			"description": "A city or town name"},
		{"key": "count", "control": "number", "minimum": 1, "maximum": 10},
		{"key": "colour", "control": "choice", "options": ["red", "blue"], "title": "Pick one"},
		{"key": "loud", "control": "toggle"},
	]
	var schema := ToolingSchema.input_to_json_schema(entries)
	_check(schema.get("type") == "object", "root type object")
	var props: Dictionary = schema.get("properties", {})
	var place: Dictionary = props.get("place", {})
	_check(place.get("type") == "string" and place.get("minLength") == 2 and place.get("maxLength") == 60,
		"text maps to bounded string")
	_check(place.get("description") == "A city or town name", "description carried")
	var count: Dictionary = props.get("count", {})
	_check(count.get("type") == "number" and count.get("minimum") == 1.0 and count.get("maximum") == 10.0,
		"number maps with bounds")
	var colour: Dictionary = props.get("colour", {})
	_check(colour.get("enum") == ["red", "blue"] and colour.get("description") == "Pick one",
		"choice maps to enum, title becomes description")
	_check(props.get("loud", {}).get("type") == "boolean", "toggle maps to boolean")
	var required: Array = schema.get("required", [])
	_check(required == ["place"], "only required keys collected")

# --------------------------------------------------------------- fixtures

func _parse_fixture(name: String) -> Dictionary:
	var doc := ToolingDocument.new()
	return doc.parse(_read_text(FIXTURE_DIR + name), name)

func _test_documents() -> void:
	var weather := _parse_fixture("good_weather.md")
	_check(weather.get("ok") == true, "good_weather parses clean (%s)" % [str(_codes(weather))])
	var wdoc: Dictionary = weather.get("doc", {})
	_check(wdoc.get("id") == "weather_now", "weather id extracted")
	_check((wdoc.get("input") as Array).size() == 1, "weather input schema has one entry")
	_check((wdoc.get("output") as Array).size() == 2, "weather output schema has two entries")
	_check(wdoc.get("audience") == "operator", "weather defaults to operator audience")
	_check(String(wdoc.get("body", "")).strip_edges().begins_with("Human-facing"), "body separated from frontmatter")
	var first_in: Dictionary = (wdoc.get("input") as Array)[0]
	_check(first_in.get("control") == "text" and str(first_in.get("minLength")) == "2",
		"string scalars ride through for later coercion")

	var minimal := _parse_fixture("good_minimal.md")
	_check(minimal.get("ok") == true, "good_minimal parses clean (%s)" % [str(_codes(minimal))])
	var mdoc: Dictionary = minimal.get("doc", {})
	_check((mdoc.get("input") as Array).is_empty() and (mdoc.get("output") as Array).is_empty(),
		"'[]' marker yields explicit empty schemas")

	var missing := _parse_fixture("bad_missing_fields.md")
	_check(missing.get("ok") == false, "missing-fields document rejected")
	_check(_count_faults(missing, "missing_field") == 4, "all four absent fields named (%d)" % _count_faults(missing, "missing_field"))
	_check(_has_fault(missing, "missing_field", "handler"), "handler absence named specifically")

	var malformed := _parse_fixture("bad_malformed.md")
	_check(malformed.get("ok") == false and _has_fault(malformed, "malformed_frontmatter"), "unclosed fence named")

	var bad_id := _parse_fixture("bad_invalid_id.md")
	_check(bad_id.get("ok") == false and _has_fault(bad_id, "invalid_id"), "invalid id named")
	_check(_count_faults(bad_id, "invalid_id") == 1, "exactly one identity fault")

	var sinner := _parse_fixture("bad_invalid_schema.md")
	_check(sinner.get("ok") == false, "schema-sinner document rejected")
	_check(_count_faults(sinner, "invalid_schema") >= 3, "three entry faults named (%d)" % _count_faults(sinner, "invalid_schema"))

	var shape := _parse_fixture("bad_schema_shape.md")
	_check(shape.get("ok") == false and _has_fault(shape, "invalid_schema", "list of entries"), "stray-word schema named")

	var hashless := _parse_fixture("bad_bad_handler.md")
	_check(hashless.get("ok") == false and _has_fault(hashless, "handler_unresolved", "#function"), "hash-less handler named")

	var wrong_kind := _parse_fixture("bad_wrong_kind.md")
	_check(wrong_kind.get("ok") == false and _has_fault(wrong_kind, "invalid_field", "kind"), "wrong kind named")

# -------------------------------------------------------------- synthetics

func _synth_doc(handler_value: String) -> String:
	return """---
kind: tool
id: synth_tool
title: Synth
description: Synthetic document used by the probe
handler: %s
inputSchema: []
outputSchema: []
---

Body.
""" % handler_value

func _test_synthetic_documents() -> void:
	var docmod := ToolingDocument.new()

	var no_fence := docmod.parse("Hello\n---\nkind: tool\n", "synthetic")
	_check(no_fence.get("ok") == false and _has_fault(no_fence, "malformed_frontmatter", "open with"), "missing opening fence named")

	var empty_front := docmod.parse("---\n\n---\nBody.\n", "synthetic")
	_check(empty_front.get("ok") == false and _has_fault(empty_front, "malformed_frontmatter", "empty"), "empty frontmatter named")

	for bad_ref in ["no_hash_here", "dir/script.txt#on_call", "dir/script.gd#", "dir/script.gd#9bad", "di r/x.gd#on_call"]:
		var r := docmod.parse(_synth_doc(bad_ref), "synthetic")
		_check(r.get("ok") == false and _has_fault(r, "handler_unresolved", bad_ref), "handler syntax rejected: '%s'" % bad_ref)

	# Colon refs never survive the frontmatter parse (parser law truncates them
	# at the second colon), so they're checked at the syntax layer directly —
	# and through parse() they still fail fast, just with a truncated echo.
	_check("colon" in ToolingDocument._handler_syntax_fault("res://x.gd#on_call"),
		"colon refs named illegal by the syntax layer")
	var colon_parse := docmod.parse(_synth_doc("res://x.gd#on_call"), "synthetic")
	_check(colon_parse.get("ok") == false and _count_faults(colon_parse, "handler_unresolved") == 1,
		"colon ref still rejected end-to-end (truncated by parser law)")

	var good_refs := ["tool_handlers/a_run.gd#on_call", "handlers/deep/b_run.gd#run2"]
	for good_ref in good_refs:
		var g := docmod.parse(_synth_doc(good_ref), "synthetic")
		_check(g.get("ok") == true, "handler syntax accepted: '%s'" % good_ref)

	var bad_aud := docmod.parse(_synth_doc("x/y.gd#f").replace("kind: tool", "kind: tool\naudience: wizard"), "synthetic")
	_check(bad_aud.get("ok") == false and _has_fault(bad_aud, "invalid_field", "audience"), "unknown audience named")

	var user_aud := docmod.parse(_synth_doc("x/y.gd#f").replace("kind: tool", "kind: tool\naudience: user"), "synthetic")
	_check(user_aud.get("ok") == true and user_aud.get("doc", {}).get("audience") == "user", "declared audience honoured")

	var bad_greet := docmod.parse(_synth_doc("x/y.gd#f").replace("kind: tool", "kind: tool\ngreetings: hello"), "synthetic")
	_check(bad_greet.get("ok") == false and _has_fault(bad_greet, "invalid_field", "greetings"), "non-list greetings named")

	var crlf := _synth_doc("x/y.gd#f").replace("\n", "\r\n")
	var parsed_crlf := docmod.parse(crlf, "synthetic")
	_check(parsed_crlf.get("ok") == true, "CRLF line endings normalised")

	var no_id := docmod.parse(_synth_doc("x/y.gd#f").replace("id: synth_tool\n", ""), "synthetic")
	_check(no_id.get("ok") == false and _has_fault(no_id, "missing_field", "id"), "absent id named")