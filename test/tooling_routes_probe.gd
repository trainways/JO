extends SceneTree

## Throwaway probe: the pure routing machinery (TOOLING.md §7). Proves the
## policy layer end-to-end WITHOUT any provider or node: response text in,
## route plans + envelopes out, continuation/stall predicates consulted.
## The carrier law gets its proof against REAL engine code — envelopes must
## survive ModelMessages.transform_messages_for_provider instead of being
## dropped for want of a tool_call_id (§carrier law, rule 4).

const ToolingRoutes := preload("res://scripts/tooling/tooling_routes.gd")
const ToolingCatalog := preload("res://scripts/tooling/tooling_catalog.gd")
const ToolingAffordances := preload("res://scripts/tooling/tooling_affordances.gd")
const ModelMessages := preload("res://scripts/model/model_messages.gd")

var _checks := 0
var _failures := 0

var _snapshot := {}
var _cap_ids: PackedStringArray = PackedStringArray()

func _init() -> void:
	print("== tooling routes probe ==")
	_build_snapshot()
	_test_plan_plain_text()
	_test_plan_skill_route()
	_test_plan_rejects()
	_test_plan_tool_routes_and_queue_order()
	_test_plan_affordance_directives()
	_test_plan_parse_faults()
	_test_plan_mixed_response()
	_envelope_shapes()
	_envelope_refusals_and_acks()
	_envelope_fault_naming()
	_carrier_law()
	_finalize_tool_outcome()
	_continuation_and_stall()
	_repeat_trip()
	_refusal_remainders()
	_test_stale_snapshots_last()
	print("== tooling routes probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

# ---------------------------------------------------------------- fixtures

func _build_snapshot() -> void:
	var skill_rec := {
		"id": "storytime",
		"title": "Story Time",
		"description": "Tells cosy stories",
		"body": "",
	}
	var skill_cap := ToolingCatalog.skill_capability(skill_rec)
	var tool_cap := {
		"kind": "tool",
		"id": "weather_now",
		"title": "Today's weather",
		"description": "Fetches the current weather for a place",
		"input": [
			{"key": "place", "control": "text", "title": "Which place?", "required": true, "minLength": 2, "maxLength": 60},
		],
		"output": [
			{"key": "summary", "format": "text", "title": "Summary"},
			{"key": "temperature_c", "format": "number", "title": "Degrees"},
		],
		"audience": "operator",
		"payload": {
			"handler": "tool_handlers/weather_run.gd#on_call",
			"doc_dir": "res://defaults/tools",
			"path": "res://defaults/tools/weather_now.md",
			"source": "bundled",
			"greetings": [],
		},
	}
	var front := {
		"images": [{"uri": "pictures/sunset.webp", "title": "Sunset"}],
		"audio": [{"uri": "music/hum.mp3"}],
		"bookmarks": [{"url": "https://example.test/page", "title": "The page"}],
	}
	var derived := ToolingAffordances.derive_with_faults("storytime", front)
	_check(bool(derived.get("faults", []).is_empty()), "fixture affordances derive clean")
	var caps: Array = [skill_cap, tool_cap]
	caps.append_array(derived.get("caps", []))
	_snapshot = ToolingCatalog.make_snapshot(caps)
	for c in caps:
		_cap_ids.append(str((c as Dictionary).get("id", "")))
	_check(_snapshot.get("epoch", 0) > 0, "snapshot stamped with an epoch")
	_check(_cap_ids.size() == 5, "fixture catalogue carries skill+tool+3 affordances (got %d)" % _cap_ids.size())

# ------------------------------------------------------------- plan basics

func _test_plan_plain_text() -> void:
	var plan := ToolingRoutes.plan_response("Just chatting — no markup here.", _snapshot)
	_check(not bool(plan.has_calls), "plain text: no calls seen")
	_check((plan.entries as Array).is_empty(), "plain text: empty entries")
	_check(not bool(plan.effects), "plain text: no effects — loop may finish on first reply (rule 5)")
	_check(not bool(plan.stale), "plain text: fresh snapshot routes normally")

func _test_plan_skill_route() -> void:
	var text := 'Sure!\n<tool_call>{"tool":"storytime","params":{}}</tool_call>'
	var plan := ToolingRoutes.plan_response(text, _snapshot)
	_check(bool(plan.effects), "skill call registers an effect")
	var entries: Array = plan.entries
	_check(entries.size() == 1 and str(entries[0].route) == "skill", "skill call routes via kind=skill")
	var activations: Array = plan.activations
	_check(activations.size() == 1 and str(activations[0].name) == "storytime", "activation queued for the R12 path")
	_check((plan.immediate_envelopes as Array).is_empty(), "skill needs no immediate fault envelope")

func _test_plan_rejects() -> void:
	# Params on a parameterless skill — named violation, never silent ignore.
	var v1 := ToolingRoutes.plan_response('<tool_call>{"tool":"storytime","params":{"mood":"cosy"}}</tool_call>', _snapshot)
	var e1: Dictionary = v1.entries[0]
	_check(str(e1.route) == "reject" and str(e1.code) == "skill_params_unexpected", "skill-with-params rejected by name")
	var env1: Dictionary = v1.immediate_envelopes[0]
	_check(str(env1.code) == "tooling.skill_params_unexpected" and str(env1.status) == "error", "violation answers the model as a namespaced fault envelope")
	# Unknown id — invented names are refused.
	var v2 := ToolingRoutes.plan_response('<tool_call>{"tool":"fly_to_moon","params":{}}</tool_call>', _snapshot)
	var e2: Dictionary = v2.entries[0]
	_check(str(e2.route) == "reject" and str(e2.code) == "unknown_capability", "invented id rejected")
	var env2: Dictionary = v2.immediate_envelopes[0]
	_check(str(env2.name) == "fly_to_moon" and "fly_to_moon" in str(env2.detail), "refusal names the invention")
	_check(str(env2.code) == "tooling.unknown_capability", "unknown ids carry their taxonomy code")

func _test_plan_tool_routes_and_queue_order() -> void:
	var text := (
		'<tool_call>{"tool":"weather_now","params":{"place":"Sydney"}}</tool_call>'
		+ " then maybe Perth too.\n"
		+ '<tool_call>{"tool":"weather_now","params":{"place":"Perth"}}</tool_call>'
	)
	var plan := ToolingRoutes.plan_response(text, _snapshot)
	var proposals: Array = plan.proposals
	_check(proposals.size() == 2, "two tool calls become two proposals")
	var p0: Dictionary = proposals[0]
	var p1: Dictionary = proposals[1]
	_check(str(p0.call.params.place) == "Sydney" and str(p1.call.params.place) == "Perth", "queue keeps response order (sequential, never a pile — rule 2)")
	_check(str(p0.capability.id) == "weather_now" and str(p0.capability.payload.handler).ends_with("#on_call"), "proposal carries the full capability incl. handler ref")
	_check((plan.immediate_envelopes as Array).is_empty(), "pending approvals produce no premature envelopes")

func _test_plan_affordance_directives() -> void:
	var plan_img := ToolingRoutes.plan_response('<tool_call>{"tool":"image:0","params":{}}</tool_call>', _snapshot)
	var d0: Dictionary = plan_img.directives[0]
	_check(str(d0.action) == "view_image" and str(d0.target) == "pictures/sunset.webp", "image affordance dispatches view_image at its uri")
	_check(str(d0.title) == "Sunset", "affordance title rides the directive")
	var plan_aud := ToolingRoutes.plan_response('<tool_call>{"tool":"audio:0","params":{}}</tool_call>', _snapshot)
	_check(str(plan_aud.directives[0].action) == "play_audio", "audio affordance dispatches play_audio")
	var plan_bm := ToolingRoutes.plan_response('<tool_call>{"tool":"bookmark:0","params":{}}</tool_call>', _snapshot)
	_check(str(plan_bm.directives[0].action) == "open_bookmark" and str(plan_bm.directives[0].target) == "https://example.test/page", "bookmark affordance dispatches open_bookmark")

func _test_plan_parse_faults() -> void:
	var broken := ToolingRoutes.plan_response("<tool_call>{oops not json}</tool_call>", _snapshot)
	var b0: Dictionary = broken.entries[0]
	_check(str(b0.route) == "parse_fault" and str(b0.reason) == "malformed_json", "unparseable JSON named malformed_json")
	var env_b: Dictionary = broken.immediate_envelopes[0]
	_check(str(env_b.code) == "tooling.malformed_call", "parse faults answer immediately as malformed_call")
	_check("Raw fragment" in str(env_b.text) and "oops" in str(env_b.text), "the raw fragment travels so the model can correct itself")
	var empty := ToolingRoutes.plan_response("<tool_call></tool_call>", _snapshot)
	_check(str(empty.entries[0].reason) == "empty_tag", "empty tag named")
	var noname := ToolingRoutes.plan_response('<tool_call>{"params":{}}</tool_call>', _snapshot)
	_check(str(noname.entries[0].reason) == "missing_name", "nameless call named")
	_check(str(noname.entries[0].envelope.text).begins_with("Tool call refused"), "nameless faults phrase without empty quotes")

func _test_plan_mixed_response() -> void:
	var text := (
		"Let me set the scene.\n"
		+ '<tool_call>{"tool":"storytime","params":{}}</tool_call>\n'
		+ '<tool_call>{"tool":"nope","params":{}}</tool_call>\n'
		+ '<tool_call>{"tool":"weather_now","params":{"place":"Sydney"}}</tool_call>'
	)
	var plan := ToolingRoutes.plan_response(text, _snapshot)
	var entries: Array = plan.entries
	_check(entries.size() == 3, "mixed response yields one entry per call, in order")
	_check(str(entries[0].route) == "skill" and str(entries[1].route) == "reject" and str(entries[2].route) == "tool", "routes classified independently per call")
	_check((plan.immediate_envelopes as Array).size() == 1, "only the reject answers immediately — skill/tool wait for their outcomes")
	_check(plan.proposals.size() == 1 and plan.activations.size() == 1, "side-effect lists stay separate from each other")

# ------------------------------------------------------------ envelope shapes

func _roundtrip(env: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(env))
	return parsed if parsed is Dictionary else {}

func _envelope_shapes() -> void:
	var result_env := ToolingRoutes.envelope_result("weather_now", {"summary": "sunny", "temperature_c": 21.0})
	_check(str(result_env.type) == "data" and str(result_env.status) == "ok", "result envelope typed data/ok")
	_check(_roundtrip(result_env) == result_env, "result envelope survives JSON round-trip byte-equal")
	_check(not str(result_env.text).is_empty() and "weather_now" in str(result_env.text), "every envelope carries a readable line (legibility floor)")
	var res_v: Dictionary = result_env.result
	_check(float(res_v.temperature_c) == 21.0 and str(res_v.summary) == "sunny", "validated result rides whole — extras tolerated (D4)")

func _envelope_refusals_and_acks() -> void:
	for reason in [ToolingRoutes.REFUSED_USER, ToolingRoutes.REFUSED_CANCELLED, ToolingRoutes.REFUSED_STALE, ToolingRoutes.REFUSED_CLOSED]:
		var env := ToolingRoutes.envelope_refusal("weather_now", reason)
		_check(str(env.status) == "declined" and str(env.reason) == str(reason), "refusal states reason '%s'" % reason)
	_check(str(ToolingRoutes.envelope_refusal("x", "").reason) == "user", "empty refusal reason normalises to user (never blank)")
	var ack_img := ToolingRoutes.envelope_ack("view_image", "pictures/sunset.webp", "Sunset", "image:0")
	_check(str(ack_img.status) == "opened" and str(ack_img.viewer) == "lightbox", "view_image acks into the lightbox viewer")
	var ack_aud := ToolingRoutes.envelope_ack("play_audio", "music/hum.mp3", "Track 1", "audio:0")
	_check(str(ack_aud.viewer) == "jukebox", "play_audio acks into the jukebox")
	var ack_bm := ToolingRoutes.envelope_ack("open_bookmark", "https://example.test/page", "The page", "bookmark:0")
	_check(str(ack_bm.viewer) == "browser", "open_bookmark acks into the browser")
	_check(str(ack_img.target) == "pictures/sunset.webp" and str(ack_img.title) == "Sunset", "ack echoes target+title (§8 opened shape)")
	var bad_ack := ToolingRoutes.envelope_ack("dance", "nowhere", "?", "")
	_check(str(bad_ack.status) == "error" and str(bad_ack.code) == "tooling.unknown_action", "unmappable action fails loud — never a fake ack")
	var act := ToolingRoutes.envelope_activation("storytime", "storytime")
	_check(str(act.status) == "activated" and str(act.skill) == "storytime", "activation ack names the active skill")

func _envelope_fault_naming() -> void:
	var bare := ToolingRoutes.envelope_fault("handler_failed", "weather_now", "runner exploded")
	_check(str(bare.code) == "tooling.handler_failed", "bare codes get the taxonomy namespace")
	var prefixed := ToolingRoutes.envelope_fault("tooling.output_invalid", "weather_now", "bad shape")
	_check(str(prefixed.code) == "tooling.output_invalid", "prefixed codes pass through undoubled")
	var keyed := ToolingRoutes.envelope_fault("output_invalid", "weather_now", "absent", "summary")
	_check(str(keyed.key) == "summary", "key-level faults carry the offending key")
	var parse_env := ToolingRoutes.envelope_parse_fault("empty_tag", "")
	_check(str(parse_env.code) == "tooling.malformed_call", "parse faults share the malformed_call code")

# --------------------------------------------------------------- carrier law

func _carrier_law() -> void:
	var env := ToolingRoutes.envelope_result("weather_now", {"summary": "sunny"})
	var msg := ToolingRoutes.to_message(env, ToolingRoutes.suggest_call_id(3))
	_check(str(msg.role) == "tool" and str(msg.tool_call_id) == "jo_route_3", "message carries role=tool + correlation id")
	var content: Variant = JSON.parse_string(str(msg.content))
	_check(content is Dictionary and str((content as Dictionary).status) == "ok", "content round-trips to the envelope")
	# THE law: transform_messages_for_provider drops id-less tool messages.
	# With our id present, the envelope MUST survive the real engine transform.
	var transformed: Array = ModelMessages.transform_messages_for_provider("quadra", [msg])
	_check(transformed.size() == 1, "envelope SURVIVES the provider transform (not dropped for want of an id)")
	var t: Dictionary = transformed[0]
	_check(str(t.tool_call_id) == "jo_route_3" and str(t.content) == str(msg.content), "transform preserves id + payload verbatim")
	var lossless := ToolingRoutes.to_message(env, "")
	_check(str(lossless.tool_call_id).begins_with("jo_route_auto_"), "id-less construction auto-correlates instead of vanishing")
	_check(str(lossless.content) == str(msg.content), "auto-correlation stays lossless on the wire")

# ------------------------------------------------------ execution outcomes

func _finalize_tool_outcome() -> void:
	var output_entries: Array = _snapshot.by_id.weather_now.output
	# Handler trap output passes through NAMED.
	var f_env := ToolingRoutes.finalize_tool_outcome(
		"weather_now", output_entries,
		{"ok": false, "fault": {"code": "handler_failed", "detail": "tool_handlers/weather_run.gd#on_call — returned null"}}
	)
	_check(str(f_env.code) == "tooling.handler_failed" and "returned null" in str(f_env.detail), "handler faults ride through verbatim, named")
	# Conforming result → ok, extras tolerated (D4 leniency proven downstream too).
	var r_env := ToolingRoutes.finalize_tool_outcome(
		"weather_now", output_entries,
		{"ok": true, "result": {"summary": "sunny", "temperature_c": 21.0, "station_id": "S-9"}}
	)
	_check(str(r_env.status) == "ok", "conforming outcome becomes the result envelope")
	var rr: Dictionary = r_env.result
	_check(str(rr.station_id) == "S-9", "extra keys survive conformance (D4)")
	# Missing declared key → named output_invalid with the key.
	var m_env := ToolingRoutes.finalize_tool_outcome(
		"weather_now", output_entries,
		{"ok": true, "result": {"summary": "half a story"}}
	)
	_check(str(m_env.code) == "tooling.output_invalid" and str(m_env.key) == "temperature_c", "missing key named at the field")
	# Wrong type → same family, keyed.
	var w_env := ToolingRoutes.finalize_tool_outcome(
		"weather_now", output_entries,
		{"ok": true, "result": {"summary": "sunny", "temperature_c": "warm-ish"}}
	)
	_check(str(w_env.code) == "tooling.output_invalid" and str(w_env.key) == "temperature_c", "wrong-typed key named at the field")
	# The §10 lore trap end-to-end: typed-default {} degrades HERE, named.
	var t_env := ToolingRoutes.finalize_tool_outcome("weather_now", output_entries, {"ok": true, "result": {}})
	_check(str(t_env.code) == "tooling.output_invalid", "typed-{} trap caught by conformance, never a blank ack")
	# Opaque outputs ([] schema) pass anything through.
	var o_env := ToolingRoutes.finalize_tool_outcome("opaque_tool", [], {"ok": true, "result": {"anything": [1, 2]}})
	_check(str(o_env.status) == "ok", "opaque outputSchema [] accepts the pass-through")

# ------------------------------------------- continuation, stall, repetition

func _continuation_and_stall() -> void:
	_check(ToolingRoutes.CONTINUATION_LIMIT == 1, "the bound is exactly +1 (§7 rule 5)")
	_check(ToolingRoutes.continuation_allowed(0), "first continuation allowed")
	_check(not ToolingRoutes.continuation_allowed(1), "second continuation refused — bounded")
	_check(not ToolingRoutes.continuation_allowed(7), "far past the bound: still refused")
	# agent_mode independence is BY SIGNATURE: no mode input exists.
	var text := '<tool_call>{"tool":"weather_now","params":{"place":"Sydney"}}</tool_call>'
	var plan := ToolingRoutes.plan_response(text, _snapshot)
	_check(ToolingRoutes.counts_as_action(plan), "a routed proposal counts as an action (no false stallNoAction)")
	var plain := ToolingRoutes.plan_response("All good!", _snapshot)
	_check(not ToolingRoutes.counts_as_action(plain), "no calls → nothing to answer for → loop's own stall logic stands")
	var stale_plan := {"stale": true, "effects": false}
	_check(not ToolingRoutes.counts_as_action(stale_plan), "retired epochs are structural, not actions")
	# Fault-only responses also count (they answered the model).
	var rejects := ToolingRoutes.plan_response('<tool_call>{"tool":"nope","params":{}}</tool_call>', _snapshot)
	_check(ToolingRoutes.counts_as_action(rejects), "immediate fault envelopes are actions too")

func _repeat_trip() -> void:
	_check(ToolingRoutes.REPEAT_FAULT_TRIP == 2, "trip threshold mirrors the failed-batch budget (2)")
	var e1: Dictionary = ToolingRoutes.plan_response('<tool_call>{"tool":"nope","params":{}}</tool_call>', _snapshot).entries[0]
	var sig := ToolingRoutes.fault_signature(e1)
	_check(sig == "unknown_capability|nope", "signature pins code+name ('%s')" % sig)
	var counts := {}
	counts[sig] = 1
	_check(not ToolingRoutes.trips_repeat_budget(counts), "one offence: corrected, not spammed (§4 closing law)")
	counts[sig] = 2
	_check(ToolingRoutes.trips_repeat_budget(counts), "identical repeat trips the budget")
	var varied := {"unknown_capability|nope": 1, "tooling.skill_params_unexpected|storytime": 1}
	_check(not ToolingRoutes.trips_repeat_budget(varied), "distinct faults don't compound into a trip")
	var pf: Dictionary = ToolingRoutes.plan_response("<tool_call></tool_call>", _snapshot).entries[0]
	_check(ToolingRoutes.fault_signature(pf) == "malformed_call|empty_tag", "parse faults sign by code+reason")
	_check(ToolingRoutes.fault_signature({"route": "tool"}) == "", "routed entries carry no fault signature")

# ------------------------------------------------------- queue remainders

func _refusal_remainders() -> void:
	var names := ["weather_now", "weather_now", "storytime"]
	var rem := ToolingRoutes.refusals_from(names, 2, ToolingRoutes.REFUSED_CLOSED)
	_check(rem.size() == 2, "early close refuses every remainder (D3)")
	_check(str(rem[0].reason) == "closed" and str(rem[1].name) == "storytime", "remainders keep identity + reason")
	var none := ToolingRoutes.refusals_from(names, 9, ToolingRoutes.REFUSED_CLOSED)
	_check(none.is_empty(), "from beyond the queue: nothing to refuse")
	var all := ToolingRoutes.refusals_from(names, 0, ToolingRoutes.REFUSED_CANCELLED)
	_check(all.size() == 3, "index below range clamps to the full queue")

# ------------------------------------------------- staleness (LAST: bumps!)

func _test_stale_snapshots_last() -> void:
	# Bump the epoch with a fresh snapshot — everything above used the older one.
	ToolingCatalog.make_snapshot([])
	_check(ToolingCatalog.is_stale(_snapshot), "earlier snapshot is now retired")
	var plan := ToolingRoutes.plan_response('<tool_call>{"tool":"storytime","params":{}}</tool_call>', _snapshot)
	_check(bool(plan.stale), "late routing against a dead epoch refuses structurally")
	_check((plan.entries as Array).is_empty() and not bool(plan.effects), "dead epochs route NOTHING (rule 1) — logged, not enveloped")
	var empty_plan := ToolingRoutes.plan_response('<tool_call>{"tool":"storytime","params":{}}</tool_call>', {})
	_check(bool(empty_plan.stale), "empty snapshot is stale by definition")