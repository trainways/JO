extends RefCounted

## Routing machinery (TOOLING.md §7) — the PURE half of live routing.
## Consumes a response text plus the epoch-stamped catalogue snapshot its
## request was built with, and produces a route plan: what happens to each
## model-emitted call, which envelopes travel back, and whether the turn may
## continue. No IO, no nodes, no state — the rider (facade/shell) owns the
## counters and the provider sends; this file owns the policy.
##
## Envelope taxonomy (canonical home of the `role=tool` data envelopes §4
## refers to — every terminal path answers the model, L8/rule 4):
##
##   {"type": "data", "status": <status>, "text": <readable line>, …}
##
##   status      meaning                        extra fields
##   ok          tool ran, result conforms      name, result
##   declined    user/Esc/retire refused it     name, reason[, detail]
##   opened      affordance dispatched          name, action, viewer, target, title
##   activated   skill became the active skill  name, skill
##   error       named fault                    name, code ("tooling.*"), detail
##
## `text` is always a complete English sentence (model-facing prose follows
## R2 like the rest of the catalogue serializers — chrome-i18n does not apply
## to the data channel). Fields ride alongside so structured consumers never
## need to parse prose.
##
## Carrier law: messages go through ModelMessages.transform_messages_for_provider,
## which DROPS role="tool" messages lacking a tool_call_id. Every envelope
## therefore leaves here as {"role":"tool","tool_call_id":…,"content":JSON}.
## Native-tool providers must later correlate with the API's own assistant
## tool_calls ids (wiring-day concern); text-catalogue families only need a
## stable correlation token, which suggest_call_id provides.
##
## Two documented boundaries, both deliberate:
## - extract_calls normalises non-object params to {} before classification,
##   so invalid_params_shape is a guard for DIRECT classify callers; the
##   planner never sees it (nothing is lost — a coerced {} fails the tool's
##   required-input rules at approval, loudly, per-field).
## - The agent loop stays byte-untouched (R15.1): continuation and stall
##   compatibility are PREDICATES here; who consults them is the rider's job.

const ToolingCatalog := preload("res://scripts/tooling/tooling_catalog.gd")
const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")

# --- vocabulary -------------------------------------------------------------

const STATUS_OK := "ok"
const STATUS_DECLINED := "declined"
const STATUS_OPENED := "opened"
const STATUS_ACTIVATED := "activated"
const STATUS_ERROR := "error"

## Decline reasons (§7 rule 2 / D3). "user" = Decline button, "cancelled" =
## Esc/STOP, "stale_epoch" = retired proposal, "closed" = early-close remainders.
const REFUSED_USER := "user"
const REFUSED_CANCELLED := "cancelled"
const REFUSED_STALE := "stale_epoch"
const REFUSED_CLOSED := "closed"

## §8 viewer labels for ack envelopes (model-facing naming only).
const ACK_VIEWERS := {
	"view_image": "lightbox",
	"play_audio": "jukebox",
	"open_bookmark": "browser",
}

## Bounded continuation (§7 rule 5): exactly ONE extra send per request turn,
## independent of agent_mode — the signature deliberately has no mode input.
const CONTINUATION_LIMIT := 1

## Repeated identical faults trip the failed-batch budget (§4 closing law):
## the same code+name signature seen this many times ends continuation.
const REPEAT_FAULT_TRIP := 2

const CALL_ID_PREFIX := "jo_route_"

# --- plan -------------------------------------------------------------------

## Routes everything the response emitted. Returns:
##   {stale: bool,                       # snapshot dead → plan refuses to route
##    has_calls: bool,                   # any <tool_call> markup or parse fault
##    entries: Array,                    # per call, in response order:
##      {route: "parse_fault", index, reason, raw, envelope}
##      {route: "reject",      index, code, name, detail, envelope}
##      {route: "skill",       index, name, capability}
##      {route: "affordance",  index, name, directive:{action,target,title}, capability}
##      {route: "tool",        index, name, proposal:{capability, call}}
##    immediate_envelopes: Array,        # faults/rejects — answer NOW
##    proposals: Array,                  # tool-kind, sequential queue order (§7 rule 2)
##    activations: Array,                # skill-kind, awaiting the R12 path
##    directives: Array,                 # affordance-kind, dispatch payloads
##    effects: bool }                    # anything happened worth answering for
static func plan_response(text: String, snapshot: Dictionary) -> Dictionary:
	var plan := {
		"stale": false,
		"has_calls": false,
		"entries": [],
		"immediate_envelopes": [],
		"proposals": [],
		"activations": [],
		"directives": [],
		"effects": false,
	}
	if snapshot.is_empty() or ToolingCatalog.is_stale(snapshot):
		# §7 rule 1: a dead epoch routes nothing. Structural, logged by the
		# rider — NOT a fault envelope (the taxonomy keeps stale_epoch out of
		# the model channel; the proposal renders inert where it lies).
		plan.stale = true
		return plan
	var extracted: Array = ToolingCatalog.extract_calls(String(text))
	plan.has_calls = not extracted.is_empty()
	var index := 0
	for item_v in extracted:
		var item: Dictionary = item_v
		index += 1
		if not bool(item.get("ok", false)):
			var reason := String(item.get("reason", ""))
			var env := envelope_parse_fault(reason, str(item.get("raw", "")))
			plan.entries.append({
				"route": "parse_fault",
				"index": index,
				"code": "malformed_call",
				"reason": reason,
				"raw": str(item.get("raw", "")),
				"envelope": env,
			})
			plan.immediate_envelopes.append(env)
			continue
		var call_name := String(item.get("name", ""))
		var verdict: Dictionary = ToolingCatalog.classify(snapshot, call_name, item.get("params", {}))
		var status := String(verdict.get("status", ""))
		match status:
			"unknown", "violation":
				var code := String(verdict.get("code", "unknown_capability"))
				var detail := String(verdict.get("detail", ""))
				var err_env := envelope_fault(code, call_name, detail)
				plan.entries.append({
					"route": "reject",
					"index": index,
					"code": code,
					"name": call_name,
					"detail": detail,
					"envelope": err_env,
				})
				plan.immediate_envelopes.append(err_env)
			"skill":
				var cap: Dictionary = verdict.get("capability", {})
				plan.entries.append({"route": "skill", "index": index, "name": call_name, "capability": cap})
				plan.activations.append({"name": call_name, "capability": cap})
			"affordance":
				var acap: Dictionary = verdict.get("capability", {})
				var payload: Dictionary = acap.get("payload", {})
				var directive := {
					"action": str(payload.get("action", "")),
					"target": str(payload.get("target", "")),
					"title": str(payload.get("title", "")),
				}
				plan.entries.append({
					"route": "affordance",
					"index": index,
					"name": call_name,
					"directive": directive,
					"capability": acap,
				})
				plan.directives.append({
					"name": call_name,
					"action": directive.action,
					"target": directive.target,
					"title": directive.title,
					"capability": acap,
				})
			"tool":
				var tcap: Dictionary = verdict.get("capability", {})
				var proposal := {
					"capability": tcap,
					"call": {"name": call_name, "params": item.get("params", {})},
				}
				plan.entries.append({"route": "tool", "index": index, "name": call_name, "proposal": proposal})
				plan.proposals.append(proposal)
	var entries_out: Array = plan.entries
	plan.effects = not entries_out.is_empty()
	return plan

## Terminal-outcome envelopes for a tool proposal's queue (D3): early close
## declines the remainders so the model is informed about every call it made.
## from_index is 1-based into `names`; returns one refusal per remaining name.
static func refusals_from(names: Array, from_index: int, reason: String) -> Array:
	var out: Array = []
	var start: int = maxi(from_index, 1)
	for i in range(start - 1, names.size()):
		out.append(envelope_refusal(String(names[i]), reason))
	return out

# --- continuation & stall predicates ----------------------------------------

## Bounded (+1), mode-independent BY SIGNATURE (rule 5): plain chat that
## emits a call still earns exactly one continuation; so does agent mode.
static func continuation_allowed(used: int) -> bool:
	return used < CONTINUATION_LIMIT

## The rider consults this BEFORE touching stall counters: a routed response
## answered by any envelope or side-effect is an action — no false
## stallNoAction (§4 closing law).
static func counts_as_action(plan: Dictionary) -> bool:
	return bool(plan.get("effects", false))

## Stable signature for repeat accounting (§4): identical code+name across
## batches means the model is not learning; the budget decides, not vibes.
static func fault_signature(entry: Dictionary) -> String:
	var route := String(entry.get("route", ""))
	if route == "parse_fault" or route == "reject":
		return "%s|%s" % [String(entry.get("code", "")), String(entry.get("name", entry.get("reason", "")))]
	return ""

## True once ANY signature reached the trip threshold — caller stops the
## bounded continuation and lets the ordinary failure/budget paths stand.
static func trips_repeat_budget(signature_counts: Dictionary) -> bool:
	for sig_v in signature_counts.values():
		if int(sig_v) >= REPEAT_FAULT_TRIP:
			return true
	return false

# --- envelope builders (pure) ------------------------------------------------

static func envelope_result(name: String, result: Dictionary) -> Dictionary:
	return {
		"type": "data",
		"status": STATUS_OK,
		"name": name,
		"result": result,
		"text": "'%s' executed successfully — the result rides in the 'result' field." % name,
	}

static func envelope_refusal(name: String, reason: String, detail: String = "") -> Dictionary:
	var why := String(reason)
	if why.is_empty():
		why = REFUSED_USER
	var line := "'%s' was not run — declined (%s)." % [name, why]
	var env := {
		"type": "data",
		"status": STATUS_DECLINED,
		"name": name,
		"reason": why,
		"text": line,
	}
	if not detail.is_empty():
		env["detail"] = detail
	return env

static func envelope_ack(action: String, target: String, title: String, name: String = "") -> Dictionary:
	if not ACK_VIEWERS.has(action):
		# Fail loud: a directive we cannot label is a fault, never a fake ack.
		return envelope_fault("unknown_action", name, "no viewer mapping for action '%s'" % action)
	var viewer := String(ACK_VIEWERS[action])
	return {
		"type": "data",
		"status": STATUS_OPENED,
		"name": name,
		"action": action,
		"viewer": viewer,
		"target": target,
		"title": title,
		"text": "Opened \"%s\" in the %s." % [title, viewer],
	}

static func envelope_activation(name: String, skill_id: String) -> Dictionary:
	return {
		"type": "data",
		"status": STATUS_ACTIVATED,
		"name": name,
		"skill": skill_id,
		"text": "Skill '%s' is now the active skill; its greetings and media apply from here on." % skill_id,
	}

static func envelope_fault(code: String, name: String, detail: String, key: String = "") -> Dictionary:
	var namespaced := String(code)
	if not namespaced.begins_with("tooling."):
		namespaced = "tooling." + namespaced
	var headline := "'%s' could not be called: %s" % [name, detail] if not name.is_empty() else "Tool call refused: %s" % detail
	var env := {
		"type": "data",
		"status": STATUS_ERROR,
		"name": name,
		"code": namespaced,
		"detail": detail,
		"text": headline,
	}
	if not key.is_empty():
		env["key"] = key
	return env

## Parse-layer faults (§ extraction vocabulary): the model emitted markup we
## could not read. Corrected, not spammed — the SAME signature repeating is
## what trips the budget, never the first offence.
static func envelope_parse_fault(reason: String, raw: String) -> Dictionary:
	var words := "the <tool_call> block was empty"
	match reason:
		"empty_tag":
			words = "the <tool_call> block was empty — JSON must sit inside the tags on one line"
		"malformed_json":
			words = "the <tool_call> content was not parseable JSON — copy the exact pattern shown in the capabilities section"
		"missing_name":
			words = "the <tool_call> JSON had no 'tool' name — every call names its capability"
		_:
			words = "unrecognised tool-call markup (reason: %s)" % reason
	return envelope_fault("malformed_call", "", words + ". Raw fragment: %s" % String(raw).left(200))

## Composes the FINAL envelope for a tool execution (§7 tool branch):
## invoke_response is the handlers.invoke trap output ({ok,result} or {ok,fault});
## output_entries is the capability's output schema. Faults pass through named;
## a passing shape still faces outputSchema conformance (the typed-{} trap from
## §10 lore degrades HERE, to a named output_invalid, never to a blank ack).
static func finalize_tool_outcome(name: String, output_entries: Array, invoke_response: Dictionary) -> Dictionary:
	if not bool(invoke_response.get("ok", false)):
		var fault: Dictionary = invoke_response.get("fault", {})
		return envelope_fault(str(fault.get("code", "handler_failed")), name, str(fault.get("detail", "")))
	var violations: Array = ToolingSchema.validate_result(invoke_response.get("result", {}), output_entries)
	if not violations.is_empty():
		var v: Dictionary = violations[0]
		var key := String(v.get("key", ""))
		var detail := String(v.get("detail", ""))
		if key.is_empty():
			detail = "result did not conform to the output schema (%s)" % detail
			return envelope_fault("output_invalid", name, detail)
		return envelope_fault("output_invalid", name, detail, key)
	return envelope_result(name, invoke_response.get("result", {}))

# --- carrier ------------------------------------------------------------------

## Correlation token for text-catalogue families (native providers substitute
## their own ids at wiring time — documented above). Sequence-stable.
static func suggest_call_id(seq: int) -> String:
	return "%s%d" % [CALL_ID_PREFIX, seq]

## Envelope → conversation message. The tool_call_id is MANDATORY downstream:
## transform_messages_for_provider drops id-less tool messages, so an empty id
## would silently break rule 4. Rather than fabricate nothing, we fall back to
## a deterministic unassigned token and keep the payload — loud in the log,
## lossless on the wire.
static func to_message(envelope: Dictionary, call_id: String = "") -> Dictionary:
	var id := String(call_id).strip_edges()
	if id.is_empty():
		push_error("JO: tooling envelope built without a call id — auto-correlating (payload preserved)")
		id = CALL_ID_PREFIX + "auto_%d" % Time.get_ticks_msec()
	return {
		"role": "tool",
		"tool_call_id": id,
		"content": JSON.stringify(envelope),
	}