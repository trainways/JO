extends RefCounted

## Pure request-time assembly for the capability system (TOOLING.md §6–7).
## No IO beyond the two documented duck-typed readers below: mode flags,
## snapshots with epoch stamps, classification, model-side call extraction,
## and both provider serializers live here as statics — fully headless-
## testable. Wiring (who attaches the registry, who routes proposals) is the
## rider's job and stays above.
##
## Session-mode note (§5): --admin is RUNTIME state, never persisted — a
## child's app must not wake up in operator mode by accident.

const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")

const MAX_DESC_CHARS := 160

static var _session_admin := false
static var _epoch_counter := 0

# ------------------------------------------------------------- session mode

static func wants_admin(args: Array) -> bool:
	for a in args:
		if String(a) == "--admin":
			return true
	return false

## Reads the process command lines once (onboarding.gd's arg pattern) and
## latches the session flag. Returns the resulting mode.
static func read_session_mode() -> bool:
	var args: Array = []
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	_session_admin = wants_admin(args)
	return _session_admin

static func set_admin_mode(value: bool) -> void:
	_session_admin = value

static func is_admin_mode() -> bool:
	return _session_admin

# ------------------------------------------------------------ epoch stamps

static func current_epoch() -> int:
	return _epoch_counter

## Snapshots bind a capability list to a monotonic epoch (§7): a proposal can
## only be routed against the snapshot its request was built with, and a late
## answer for a retired epoch is structurally ignorable (is_stale).
static func make_snapshot(caps: Array) -> Dictionary:
	_epoch_counter += 1
	var by_id := {}
	for cap_v in caps:
		if cap_v is Dictionary:
			by_id[String(cap_v.get("id", ""))] = cap_v
	return {"epoch": _epoch_counter, "caps": caps, "by_id": by_id}

static func is_stale(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return true
	return int(snapshot.get("epoch", 0)) < _epoch_counter

# ------------------------------------------------------- derivation (§2.1)

static func humanize_id(id: String) -> String:
	# Mirrors skills_manager._humanize_skill_name exactly.
	return id.replace("_", " ").capitalize()

static func derive_skill_meta(id: String, title_raw: String, description_raw: String, body: String) -> Dictionary:
	var title := String(title_raw).strip_edges()
	if title.is_empty():
		title = humanize_id(id)
	var description := String(description_raw).strip_edges()
	if description.is_empty():
		description = first_body_paragraph(body)
	return {"title": title, "description": description}

## First non-heading, non-blank body line — the skill's opening statement.
static func first_body_paragraph(body: String) -> String:
	for line in String(body).split("\n"):
		var trimmed := String(line).strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		if trimmed.length() > MAX_DESC_CHARS:
			return trimmed.substr(0, MAX_DESC_CHARS - 3) + "..."
		return trimmed
	return ""

## Duck-typed adapter over skills_manager: reads the public `skills` dict
## ({id, name, content, front, body} records) and get_skill_ids(). Documented
## coupling — the ONLY place the catalog touches manager internals, read-only.
static func skill_records(manager: RefCounted) -> Array:
	var out: Array = []
	if manager == null:
		return out
	if not manager.has_method("get_skill_ids"):
		return out
	for id in manager.get_skill_ids():
		var store: Variant = manager.skills.get(id, {}) if "skills" in manager else {}
		var rec: Dictionary = store if store is Dictionary else {}
		var front_v: Variant = rec.get("front", {})
		var front: Dictionary = front_v if front_v is Dictionary else {}
		out.append({
			"id": String(id),
			"title": String(front.get("title", "")),
			"description": String(front.get("description", "")),
			"body": String(rec.get("body", "")),
		})
	return out

# -------------------------------------------------- records → capabilities

static func skill_capability(record: Dictionary) -> Dictionary:
	var id := String(record.get("id", ""))
	var meta := derive_skill_meta(id, str(record.get("title", "")), str(record.get("description", "")), str(record.get("body", "")))
	return {
		"kind": "skill",
		"id": id,
		"title": meta.title,
		"description": meta.description,
		"input": [],
		"output": [],
		"audience": "user",
		"payload": {"skill_id": id},
	}

static func tool_capability(registry_record: Dictionary) -> Dictionary:
	var doc: Dictionary = registry_record.get("doc", {})
	var path := String(registry_record.get("path", ""))
	return {
		"kind": "tool",
		"id": String(doc.get("id", "")),
		"title": String(doc.get("title", "")),
		"description": String(doc.get("description", "")),
		"input": doc.get("input", []),
		"output": doc.get("output", []),
		"audience": String(doc.get("audience", ToolingSchema.DEFAULT_AUDIENCE)),
		"payload": {
			"path": path,
			"source": String(registry_record.get("source", "")),
			"handler": String(doc.get("handler", "")),
			"doc_dir": path.get_base_dir(),
			"greetings": doc.get("greetings", []),
		},
	}

# -------------------------------------------------------------- assembly

## opts: {skills: Array(records), tools: Array(registry records),
##        affordances: Array(caps), admin_mode: bool, skills_offering: bool}
## Order is fixed (§6): skills → tools → affordances. Gates apply per §5.
## Identity uniqueness is the registry's law (§3.4); the defensive seen-guard
## keeps assembly total even if a rogue caller smuggles duplicates.
static func assemble(opts: Dictionary) -> Array:
	var caps: Array = []
	var seen := {}
	if bool(opts.get("skills_offering", true)):
		for rec in opts.get("skills", []):
			_push_cap(caps, seen, skill_capability(rec))
	if bool(opts.get("admin_mode", false)):
		for trec in opts.get("tools", []):
			_push_cap(caps, seen, tool_capability(trec))
	for acap in opts.get("affordances", []):
		_push_cap(caps, seen, acap)
	return caps

static func _push_cap(caps: Array, seen: Dictionary, cap: Dictionary) -> void:
	if not (cap is Dictionary):
		return
	var id := String(cap.get("id", ""))
	if id.is_empty() or seen.has(id):
		return
	seen[id] = true
	caps.append(cap)

# ------------------------------------------------------- resolve & classify

static func resolve(snapshot: Dictionary, name: String) -> Dictionary:
	var by_id: Variant = snapshot.get("by_id", {})
	if by_id is Dictionary:
		var cap: Variant = (by_id as Dictionary).get(name, null)
		if cap is Dictionary:
			return cap
	return {}

## Classification is pure policy (§7): kind decides the route, and the two
## law-breaking shapes (params on a parameterless skill; params of the wrong
## shape at all) come back as named violations, never silent coercion.
static func classify(snapshot: Dictionary, call_name: String, params: Variant) -> Dictionary:
	var cap := resolve(snapshot, call_name)
	if cap.is_empty():
		return {
			"status": "unknown",
			"code": "unknown_capability",
			"name": call_name,
			"detail": "'%s' is not an available capability" % call_name,
		}
	if params != null and not (params is Dictionary):
		return {
			"status": "violation",
			"code": "invalid_params_shape",
			"name": call_name,
			"capability": cap,
			"detail": "params must be a JSON object",
		}
	var params_dict: Dictionary = params if params is Dictionary else {}
	if String(cap.get("kind", "")) == "skill" and not params_dict.is_empty():
		return {
			"status": "violation",
			"code": "skill_params_unexpected",
			"name": call_name,
			"capability": cap,
			"detail": "activating a skill takes no parameters",
		}
	return {"status": String(cap.get("kind", "")), "name": call_name, "capability": cap}

# --------------------------------------------------- model-side call parse

## Extracts proposed calls from the model's <tool_call> blocks. Tolerant of
## whitespace and multiple blocks; every failure shape is NAMED (never a
## silent drop — L8): empty_tag / malformed_json / missing_name.
static func extract_calls(text: String) -> Array:
	var out: Array = []
	var regex := RegEx.new()
	regex.compile("(?s)<tool_call>(.*?)</tool_call>")
	for m in regex.search_all(String(text)):
		var inner := String(m.get_string(1)).strip_edges()
		if inner.is_empty():
			out.append({"ok": false, "reason": "empty_tag", "raw": inner})
			continue
		var parsed: Variant = JSON.parse_string(inner)
		if not (parsed is Dictionary):
			out.append({"ok": false, "reason": "malformed_json", "raw": inner})
			continue
		var name := String((parsed as Dictionary).get("tool", "")).strip_edges()
		if name.is_empty():
			out.append({"ok": false, "reason": "missing_name", "raw": inner})
			continue
		var params_v: Variant = (parsed as Dictionary).get("params", null)
		out.append({
			"ok": true,
			"name": name,
			"params": params_v if params_v is Dictionary else {},
			"raw": inner,
		})
	return out

# ------------------------------------------------------------- serializers

## Compact param rendering for the text catalogue:
## "place (text, required, 2-60 chars); loud (toggle)".
static func describe_params(entries: Array) -> String:
	if entries.is_empty():
		return "none — call with {}"
	var parts: PackedStringArray = []
	for e_v in entries:
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v
		var key := str(e.get("key", ""))
		var control := str(e.get("control", ""))
		var bits: PackedStringArray = [control]
		if ToolingSchema.as_bool(e.get("required", false)):
			bits.append("required")
		match control:
			"text", "long_text":
				var lo := ToolingSchema.as_num(e.get("minLength", NAN))
				var hi := ToolingSchema.as_num(e.get("maxLength", NAN))
				if not _is_nan(lo) and not _is_nan(hi):
					bits.append("%d-%d chars" % [int(lo), int(hi)])
				elif not _is_nan(lo):
					bits.append("min %d chars" % int(lo))
				elif not _is_nan(hi):
					bits.append("max %d chars" % int(hi))
			"number":
				var nlo := ToolingSchema.as_num(e.get("minimum", NAN))
				var nhi := ToolingSchema.as_num(e.get("maximum", NAN))
				if not _is_nan(nlo) and not _is_nan(nhi):
					bits.append("%g-%g" % [nlo, nhi])
				elif not _is_nan(nlo):
					bits.append("min %g" % nlo)
				elif not _is_nan(nhi):
					bits.append("max %g" % nhi)
			"choice":
				var opts_str: PackedStringArray = []
				for o in e.get("options", []):
					opts_str.append(str(o))
				if not opts_str.is_empty():
					bits.append("one of: " + " | ".join(opts_str))
		parts.append("%s (%s)" % [key, ", ".join(bits)])
	return "; ".join(parts) if not parts.is_empty() else "none — call with {}"

static func _is_nan(v: float) -> bool:
	return v != v

## Text catalogue block appended to the system prompt (§6). Empty string when
## there is nothing to offer — callers skip the section entirely.
static func to_text_catalogue(caps: Array) -> String:
	if caps.is_empty():
		return ""
	var skills_sec: PackedStringArray = []
	var tools_sec: PackedStringArray = []
	var acts_sec: PackedStringArray = []
	for cap_v in caps:
		var cap: Dictionary = cap_v
		var line := "- %s — %s: %s" % [str(cap.get("id", "")), str(cap.get("title", "")), str(cap.get("description", ""))]
		match str(cap.get("kind", "")):
			"skill":
				skills_sec.append(line)
			"tool":
				tools_sec.append(line + "\n  params: " + describe_params(cap.get("input", [])))
			_:
				acts_sec.append(line)
	var sections: PackedStringArray = []
	sections.append(
		"## Capabilities\n"
		+ "Choose any capability below by replying with a <tool_call> block on ONE line:\n"
		+ "<tool_call>{\"tool\":\"<id>\",\"params\":{...}}</tool_call>\n"
		+ "Call at most what the task needs. Never invent ids — unknown names are refused. "
		+ "Never narrate a call; make it or reply plainly."
	)
	if not skills_sec.is_empty():
		sections.append("### Skills — activation only (call with no parameters)\n" + "\n".join(skills_sec))
	if not tools_sec.is_empty():
		sections.append("### Tools — executed with the operator's approval\n" + "\n".join(tools_sec))
	if not acts_sec.is_empty():
		sections.append("### Skill actions — direct viewer actions (call with no parameters)\n" + "\n".join(acts_sec))
	return "\n\n".join(sections)

## OpenAI-style function definitions for native-tool providers (§6).
static func to_native_tools(caps: Array) -> Array:
	var out: Array = []
	for cap_v in caps:
		var cap: Dictionary = cap_v
		out.append({
			"type": "function",
			"function": {
				"name": str(cap.get("id", "")),
				"description": "%s — %s" % [str(cap.get("title", "")), str(cap.get("description", ""))],
				"parameters": ToolingSchema.input_to_json_schema(cap.get("input", [])),
			},
		})
	return out