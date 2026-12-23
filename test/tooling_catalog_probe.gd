extends SceneTree

## Throwaway probe: the catalogue pure core (TOOLING.md phase 3 acceptance).
## Proves headlessly, offline: the mode matrix (user/admin × offering × every
## capability kind), ordering and gating, snapshot epochs and staleness,
## classification incl. both law-breaking shapes, tolerant call extraction
## with named failure reasons, derivation rules, the duck-typed manager
## adapter, and both serializers.

const ToolingCatalog := preload("res://scripts/tooling/tooling_catalog.gd")
const ToolingAffordances := preload("res://scripts/tooling/tooling_affordances.gd")
const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")

## Duck-typed stand-in exposing exactly what skill_records reads.
class FakeManager:
	extends RefCounted
	var skills := {}
	func get_skill_ids() -> Array:
		return skills.keys()

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== tooling catalog probe ==")
	_test_session_flags()
	_test_derivation()
	_test_adapter()
	_test_assembly_matrix()
	_test_snapshots_and_classification()
	_test_extract_calls()
	_test_serializers()
	ToolingCatalog.set_admin_mode(false)
	print("== tooling catalog probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

# ---------------------------------------------------------------- fixtures

func _skill_record(id: String = "trains", title: String = "", desc: String = "", body: String = "") -> Dictionary:
	if body.is_empty():
		body = "# Trains\n\nA helper mode for train lovers.\n"
	return {"id": id, "title": title, "description": desc, "body": body}

func _tool_record(id: String = "weather_now", audience: String = "operator") -> Dictionary:
	return {
		"id": id,
		"path": "res://defaults/tools/%s.md" % id,
		"source": "bundled",
		"doc": {
			"id": id, "title": "Today's weather",
			"description": "Fetches the current weather",
			"handler": "tool_handlers/weather_run.gd#on_call",
			"input": [
				{"key": "place", "control": "text", "title": "Which place?", "required": true, "minLength": 2, "maxLength": 60},
				{"key": "loud", "control": "toggle"},
			],
			"output": [{"key": "summary", "format": "text"}],
			"audience": audience,
			"greetings": [],
			"body": "", "front": {},
		},
	}

func _active_front() -> Dictionary:
	return {
		"title": "Trains and Tracks",
		"images": [{"title": "Thomas the little blue engine", "uri": "thomas/01.webp"}],
		"audio": [{"title": "Thomas's Train Radio", "uri": "trains.m3u"}],
		"bookmarks": [{"title": "National Railway Museum", "url": "https://example.test/nrm"}],
	}

func _opts(admin: bool, offering: bool, with_tools: bool = true, with_acts: bool = true) -> Dictionary:
	return {
		"skills": [_skill_record()],
		"tools": [_tool_record()] if with_tools else [],
		"affordances": ToolingAffordances.derive("trains", _active_front()) if with_acts else [],
		"admin_mode": admin,
		"skills_offering": offering,
	}

func _kinds(caps: Array) -> Array:
	var out: Array = []
	for c in caps:
		out.append(str(c.get("kind", "")))
	return out

# ------------------------------------------------------------- session mode

func _test_session_flags() -> void:
	_check(ToolingCatalog.wants_admin(["godot", "--path", ".", "--admin"]), "--admin detected among args")
	_check(not ToolingCatalog.wants_admin(["godot", "--path", "."]), "no flag, no admin")
	_check(not ToolingCatalog.wants_admin([]), "empty args, no admin")
	ToolingCatalog.set_admin_mode(true)
	_check(ToolingCatalog.is_admin_mode(), "session latch holds")
	ToolingCatalog.set_admin_mode(false)
	_check(not ToolingCatalog.is_admin_mode(), "session unlatches (default user mode)")

# --------------------------------------------------------------- derivation

func _test_derivation() -> void:
	# This build's capitalize() is title-case ("Train Love"); skills_manager's
	# _humanize_skill_name uses the identical expression, so catalog labels
	# match existing skill labels by construction — the expectation encodes THAT.
	_check(ToolingCatalog.humanize_id("train_love") == "Train Love", "humanise mirrors skills_manager exactly")
	var meta := ToolingCatalog.derive_skill_meta("trains", "", "", "# H\n\nFirst real paragraph here.\n## Next\n")
	_check(meta.title == "Trains", "title falls back to humanised id")
	_check(meta.description == "First real paragraph here.", "description lifts the first body paragraph, skipping headings")
	var long_body := "x".repeat(300)
	var truncated := ToolingCatalog.derive_skill_meta("t", "", "", long_body)
	_check(truncated.description.length() == ToolingCatalog.MAX_DESC_CHARS and truncated.description.ends_with("..."), "over-long description truncates with ellipsis")
	_check(ToolingCatalog.first_body_paragraph("\n\n# only headings\n").is_empty(), "heading-only body yields empty description")
	var explicit := ToolingCatalog.derive_skill_meta("t", "Front Title", "Front says it all", "body ignored")
	_check(explicit.title == "Front Title" and explicit.description == "Front says it all", "explicit frontmatter wins over derivation")

# ------------------------------------------------------------------ adapter

func _test_adapter() -> void:
	var mgr := FakeManager.new()
	mgr.skills["trains"] = {
		"id": "trains", "name": "Trains", "content": "raw",
		"front": {"title": "Trains and Tracks", "description": ""},
		"body": "# Trains\n\nA helper mode for train lovers.\n",
	}
	mgr.skills["lego"] = {
		"id": "lego", "name": "Lego", "content": "raw",
		"front": {},
		"body": "Bricks galore await.\n",
	}
	var records := ToolingCatalog.skill_records(mgr)
	_check(records.size() == 2, "adapter reads every managed skill")
	var by_id := {}
	for r in records:
		by_id[r.id] = r
	_check(by_id.get("trains", {}).get("title") == "Trains and Tracks", "frontmatter title rides through")
	_check(by_id.get("lego", {}).get("body") == "Bricks galore await.\n", "adapter carries the raw body (derivation happens at capability-build)")
	var lego_cap := ToolingCatalog.skill_capability(by_id.get("lego", {}))
	_check(lego_cap.get("description") == "Bricks galore await.", "bare skill's description derives from its body paragraph")
	_check(ToolingCatalog.skill_records(null).is_empty(), "null manager yields nothing, loudly safe")

# --------------------------------------------------------- assembly matrix

func _test_assembly_matrix() -> void:
	# §5 matrix: affordances ride in BOTH modes (they derive from the active
	# skill, not from admin status); the toggle gates SKILLS only; tools are
	# admin-gated wholesale.
	var user_on := ToolingCatalog.assemble(_opts(false, true))
	_check(_kinds(user_on) == ["skill", "affordance", "affordance", "affordance"], "user + offering on: skills then affordances, no tools")
	var user_off := ToolingCatalog.assemble(_opts(false, false))
	_check(_kinds(user_off) == ["affordance", "affordance", "affordance"], "user + offering off: skills withheld, affordances remain")
	var admin_off := ToolingCatalog.assemble(_opts(true, false))
	_check(_kinds(admin_off) == ["tool", "affordance", "affordance", "affordance"], "admin + offering off: tools then derived affordances")
	var admin_on := ToolingCatalog.assemble(_opts(true, true))
	_check(_kinds(admin_on)[0] == "skill", "order: skills lead")
	_check("tool" in _kinds(admin_on) and _kinds(admin_on).count("affordance") == 3, "admin + on: tools and all three affordance kinds present")
	# Affordance ids are deterministic and namespaced.
	var act_ids: Array = []
	for c in admin_on:
		if str(c.get("kind", "")) == "affordance":
			act_ids.append(str(c.get("id", "")))
	_check(act_ids == ["image:0", "audio:0", "bookmark:0"], "affordance ids deterministic per media kind")
	# Identity guard: a smuggled duplicate never lands twice.
	var dup_opts := _opts(true, true)
	dup_opts["tools"] = [_tool_record("trains")]
	var guarded := ToolingCatalog.assemble(dup_opts)
	var trains_count := 0
	for c in guarded:
		if str(c.get("id", "")) == "trains":
			trains_count += 1
	_check(trains_count == 1, "duplicate-id guard keeps the first claim only")
	# Tool payload carries what the handler contract needs (the handler reads greetings).
	var tool_cap: Dictionary = {}
	for c in admin_on:
		if str(c.get("kind", "")) == "tool":
			tool_cap = c
	_check(tool_cap.get("payload", {}).get("handler") == "tool_handlers/weather_run.gd#on_call", "tool payload carries the handler ref")
	_check(tool_cap.get("payload", {}).get("doc_dir") == "res://defaults/tools", "tool payload carries its document dir")
	_check("greetings" in tool_cap.get("payload", {}), "tool payload carries greetings for ctx.tool")

# ------------------------------------------- snapshots, resolve, classify

func _test_snapshots_and_classification() -> void:
	var caps := ToolingCatalog.assemble(_opts(true, true))
	var snap := ToolingCatalog.make_snapshot(caps)
	_check(snap.get("epoch") == ToolingCatalog.current_epoch(), "snapshot stamps the current epoch")
	_check(not ToolingCatalog.is_stale(snap), "fresh snapshot is not stale")
	var older := snap
	ToolingCatalog.make_snapshot([])
	_check(ToolingCatalog.is_stale(older), "a newer snapshot retires the old one structurally")
	_check(ToolingCatalog.resolve(snap, "trains").get("kind") == "skill", "resolve finds a skill")
	_check(ToolingCatalog.resolve(snap, "weather_now").get("kind") == "tool", "resolve finds a tool")
	_check(ToolingCatalog.resolve(snap, "image:0").get("kind") == "affordance", "resolve finds an affordance")
	_check(ToolingCatalog.resolve(snap, "ghost").is_empty(), "unknown name resolves to nothing")

	var skill_call := ToolingCatalog.classify(snap, "trains", {})
	_check(skill_call.get("status") == "skill", "parameterless skill call routes as skill")
	var skill_with_params := ToolingCatalog.classify(snap, "trains", {"mood": "happy"})
	_check(skill_with_params.get("status") == "violation" and skill_with_params.get("code") == "skill_params_unexpected", "params on a skill are a named violation")
	var bad_shape := ToolingCatalog.classify(snap, "trains", "not-an-object")
	_check(bad_shape.get("status") == "violation" and bad_shape.get("code") == "invalid_params_shape", "non-object params are a named violation")
	var tool_call := ToolingCatalog.classify(snap, "weather_now", {"place": "Sydney"})
	_check(tool_call.get("status") == "tool" and tool_call.get("capability", {}).get("id") == "weather_now", "tool call routes with its capability attached")
	var act_call := ToolingCatalog.classify(snap, "bookmark:0", null)
	_check(act_call.get("status") == "affordance", "affordance call routes (null params tolerated)")
	var unknown := ToolingCatalog.classify(snap, "make_me_sandwiches", {})
	_check(unknown.get("status") == "unknown" and unknown.get("code") == "unknown_capability", "invented names are refused by name")

# ----------------------------------------------------------- call extraction

func _test_extract_calls() -> void:
	var single := ToolingCatalog.extract_calls('Sure!\n<tool_call>{"tool":"trains","params":{}}</tool_call>\nDone.')
	_check(single.size() == 1 and single[0].ok and single[0].name == "trains", "well-formed call extracted around prose")
	var multi := ToolingCatalog.extract_calls('<tool_call>{"tool":"a"}</tool_call><tool_call>{"tool":"b","params":{"x":1}}</tool_call>')
	_check(multi.size() == 2 and multi[0].name == "a" and multi[1].params.get("x") == 1, "multiple calls keep order and params")
	_check(multi[0].params.is_empty(), "missing params default to empty object")
	var empty_tag := ToolingCatalog.extract_calls("<tool_call>   </tool_call>")
	_check(empty_tag.size() == 1 and not empty_tag[0].ok and empty_tag[0].reason == "empty_tag", "empty tag named, not dropped silently")
	var broken_json := ToolingCatalog.extract_calls("<tool_call>{not json at all}</tool_call>")
	_check(broken_json.size() == 1 and broken_json[0].reason == "malformed_json", "unparseable JSON named malformed_json")
	var no_name := ToolingCatalog.extract_calls('<tool_call>{"params":{}}</tool_call>')
	_check(no_name.size() == 1 and no_name[0].reason == "missing_name", "nameless call named missing_name")
	_check(ToolingCatalog.extract_calls("plain prose, no tags").is_empty(), "prose without tags extracts nothing")

# ---------------------------------------------------------------- serializers

func _test_serializers() -> void:
	_check(ToolingCatalog.to_text_catalogue([]).is_empty(), "empty catalogue serialises to nothing")
	var caps := ToolingCatalog.assemble(_opts(true, true))
	var text := ToolingCatalog.to_text_catalogue(caps)
	_check(text.contains("## Capabilities"), "teaching header present")
	_check(text.contains("- trains — Trains:"), "skill line carries id, derived title, description")
	_check(text.contains("call with no parameters"), "parameterless phrasing teaches the convention")
	_check(text.contains("place (text, required, 2-60 chars)"), "text bounds render compactly")
	_check(text.contains("loud (toggle)"), "optional toggle renders without noise")
	_check(text.contains("### Skill actions"), "affordance section present when derived")
	var user_text := ToolingCatalog.to_text_catalogue(ToolingCatalog.assemble(_opts(false, true)))
	_check(not user_text.contains("### Tools"), "user mode catalogue hides the tools section entirely")

	var native := ToolingCatalog.to_native_tools(caps)
	_check(native.size() == caps.size(), "one function def per capability")
	var weather_fn: Dictionary = {}
	for f in native:
		if f.get("function", {}).get("name") == "weather_now":
			weather_fn = f
	_check(not weather_fn.is_empty(), "native array carries the tool")
	var params: Dictionary = weather_fn.get("function", {}).get("parameters", {})
	_check(params.get("type") == "object", "parameters root is an object schema")
	var props: Dictionary = params.get("properties", {})
	_check(props.get("place", {}).get("type") == "string", "text maps to string")
	_check(props.get("place", {}).get("minLength") == 2, "bounds ride into the JSON schema")
	_check(params.get("required") == ["place"], "required collection preserved")
	var trains_fn: Dictionary = {}
	for f in native:
		if f.get("function", {}).get("name") == "trains":
			trains_fn = f
	var trains_params: Dictionary = trains_fn.get("function", {}).get("parameters", {})
	_check(not trains_fn.is_empty() and (trains_params.get("properties", {}) as Dictionary).is_empty()
		and (trains_params.get("required", []) as Array).is_empty(),
		"parameterless skill serialises as an empty-object schema")