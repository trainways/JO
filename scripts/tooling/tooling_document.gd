extends RefCounted

## Parses and validates ONE tool markdown document (TOOLING.md §3.1, §4).
## Pure: text in, typed result out — discovery, file IO and cross-document
## uniqueness belong to the registry rider.
##
## Result shape:
##   { ok: bool, faults: [{code, detail}], doc: {...}, source: String }
## `doc` is populated even on failure so authors see what did parse.
##
## Parser law stands (skills_manager's mini-YAML): no colons in scalars,
## space indentation. Two conventions this layer owns:
##   - "[]" is the explicit empty-schema marker — a bare "inputSchema:" with
##     no children is indistinguishable from an absent key to the parser, so
##     presence stays enforceable only when empties are written as [].
##   - handler references are colon-free "path/to/file.gd#function" strings.

const Schema := preload("res://scripts/tooling/tooling_schema.gd")
const MiniYaml := preload("res://scripts/skills_manager.gd")

const REQUIRED_TEXT_FIELDS := ["id", "title", "description", "handler"]

var _yaml: RefCounted = null

func parse(text: String, source: String = "") -> Dictionary:
	var result := {"ok": false, "faults": [] as Array, "doc": {} as Dictionary, "source": source}
	var t := String(text).replace("\r\n", "\n")
	if not t.begins_with("---\n"):
		result.faults.append(Schema.make_fault("malformed_frontmatter", "document must open with a --- fence"))
		return result
	var close := t.find("\n---", 4)
	if close == -1:
		result.faults.append(Schema.make_fault("malformed_frontmatter", "frontmatter fence never closed"))
		return result
	if _yaml == null:
		_yaml = MiniYaml.new()
	var parsed: Dictionary = _yaml.parse_skill_document(t)
	var front: Dictionary = parsed.get("front", {})
	if front.is_empty():
		var fm_text := t.substr(4, close - 4)
		var detail := "frontmatter is empty" if fm_text.strip_edges().is_empty() else "frontmatter could not be parsed"
		result.faults.append(Schema.make_fault("malformed_frontmatter", detail))
		return result

	var faults: Array = []
	var doc := {
		"id": "", "title": "", "description": "", "handler": "",
		"audience": Schema.DEFAULT_AUDIENCE,
		"input": [] as Array, "output": [] as Array,
		"greetings": [] as Array,
		"body": String(parsed.get("body", "")),
		"front": front,
	}

	# kind — the discriminator; wrong values are named, never guessed past.
	var kind := str(front.get("kind", ""))
	if kind.strip_edges().is_empty():
		faults.append(Schema.make_fault("missing_field", "kind (expected 'tool')"))
	elif kind != "tool":
		faults.append(Schema.make_fault("invalid_field", "kind — expected 'tool', got '%s'" % kind))

	# Required text fields.
	for field in REQUIRED_TEXT_FIELDS:
		var v := str(front.get(field, "")).strip_edges()
		if v.is_empty():
			faults.append(Schema.make_fault("missing_field", field))
	doc.id = str(front.get("id", "")).strip_edges()
	doc.title = str(front.get("title", "")).strip_edges()
	doc.description = str(front.get("description", "")).strip_edges()
	doc.handler = str(front.get("handler", "")).strip_edges()

	# Identity.
	if not doc.id.is_empty() and not Schema.is_valid_id(doc.id):
		faults.append(Schema.make_fault("invalid_id", "'%s' — ids are lowercase letters, digits, dashes, underscores" % doc.id))

	# Handler reference syntax (existence of file/function is the loader's job).
	if not doc.handler.is_empty():
		var hdetail := _handler_syntax_fault(doc.handler)
		if not hdetail.is_empty():
			faults.append(Schema.make_fault("handler_unresolved", "%s — %s" % [doc.handler, hdetail]))

	# Schemas: presence enforced; "[]" marks an explicit empty list.
	var in_raw: Variant = front.get("inputSchema", null)
	doc.input = _coerce_schema_entries(in_raw, "inputSchema", faults, true)
	var out_raw: Variant = front.get("outputSchema", null)
	doc.output = _coerce_schema_entries(out_raw, "outputSchema", faults, false)

	# Audience (default: operator — tools stay admin-gated unless declared).
	var aud := str(front.get("audience", "")).strip_edges()
	if aud.is_empty():
		doc.audience = Schema.DEFAULT_AUDIENCE
	elif aud in Schema.AUDIENCES:
		doc.audience = aud
	else:
		faults.append(Schema.make_fault("invalid_field", "audience — expected one of user/operator/both, got '%s'" % aud))

	# Greetings are optional but, when present, must be a list.
	var graw: Variant = front.get("greetings", null)
	if graw == null:
		doc.greetings = []
	elif graw is Array:
		doc.greetings = graw
	else:
		faults.append(Schema.make_fault("invalid_field", "greetings — must be a list of role/content blocks"))

	result.ok = faults.is_empty()
	result.faults = faults
	result.doc = doc
	return result

## One schema field → validated Array (or [] for the "[]" marker), appending
## named faults for every way it can be wrong.
func _coerce_schema_entries(raw: Variant, label: String, faults: Array, is_input: bool) -> Array:
	if raw == null:
		faults.append(Schema.make_fault("missing_field", "%s (write [] for none)" % label))
		return []
	if raw is Array:
		var violations: Array
		violations = Schema.validate_input_entries(raw) if is_input else Schema.validate_output_entries(raw)
		for v in violations:
			faults.append(Schema.make_fault("invalid_schema", "%s — %s" % [label, str(v.get("detail", v.get("rule", "")))]))
		return raw
	if str(raw) == "[]":
		return []
	faults.append(Schema.make_fault("invalid_schema", "%s — must be a list of entries or []" % label))
	return []

## Colon-free "path.gd#function" contract, checked syntactically here; the
## registry/loader turns existence into the same fault family later.
static func _handler_syntax_fault(ref: String) -> String:
	var r := ref.strip_edges()
	if " " in r:
		return "references cannot contain spaces"
	if ":" in r:
		return "colons break the frontmatter parser law — keep the reference colon-free"
	var hash_at := r.find("#")
	if hash_at == -1:
		return "missing '#function' separator"
	var path := r.substr(0, hash_at)
	var func_name := r.substr(hash_at + 1)
	if path.is_empty():
		return "no script path before '#'"
	if not path.ends_with(".gd"):
		return "script path must end in .gd"
	if func_name.is_empty():
		return "no function name after '#'"
	var first := func_name.unicode_at(0)
	if not ((first >= 97 and first <= 122) or (first >= 65 and first <= 90) or first == 95):
		return "function name must start with a letter or underscore"
	for i in range(func_name.length()):
		var c := func_name.unicode_at(i)
		var ok := (c >= 97 and c <= 122) or (c >= 65 and c <= 90) or (c >= 48 and c <= 57) or c == 95
		if not ok:
			return "function name '%s' has illegal characters" % func_name
	return ""