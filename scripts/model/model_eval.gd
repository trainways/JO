extends RefCounted

## Response evaluation and the failure vocabulary — PURE statics.
## Extracted verbatim from ai_model_handler.gd during the decomposition
## (UI_AI.md §1). Retry ORCHESTRATION (state, re-dispatch, signals) stays with
## the handler; this module owns the judgement calls: is a response usable,
## what does a rejection sound like to the model, which locale key names it.

const ThinkingTags := preload("res://scripts/thinking_tags.gd")
const ModelText := preload("res://scripts/model/model_text.gd")

const DEFAULT_RESPONSE_RETRIES := 2

static func process_model_text(raw_text: String) -> Dictionary:
	return parse_model_response(raw_text)

static func parse_model_response(raw_text: String) -> Dictionary:
	var parsed: Dictionary = ThinkingTags.extract_all_thinking(raw_text)
	return {
		"thinking": String(parsed.get("thinking", "")),
		"content": String(parsed.get("content", "")),
		"raw": raw_text
	}

static func format_model_output(parsed: Dictionary) -> String:
	return format_for_display(parsed)

static func format_for_display(parsed: Dictionary) -> String:
	var thinking: String = String(parsed.get("thinking", ""))
	var content: String = String(parsed.get("content", ""))
	var combined: String = content
	if not thinking.is_empty():
		combined = "[Thinking]\n%s\n[/Thinking]\n\n%s" % [thinking, content]
	return ModelText.sanitize_display_text(combined)

## clampi(configured, 0, 5) — the configured value arrives from the caller so
## this module stays config-free.
static func max_response_retries(configured_value: int) -> int:
	return clampi(configured_value, 0, 5)

static func retry_nudge_message(reason: String = "empty") -> String:
	match reason:
		"thinking_only":
			return (
				"Your last reply contained only internal reasoning. "
				+ "Reply again with a visible answer for the user in the same language. "
				+ "Use <tool_call> blocks if you need editor actions."
			)
		"unusable":
			return (
				"Your last reply could not be parsed. "
				+ "Reply with plain text for the user, or valid <tool_call>{\"tool\":\"...\",\"params\":{...}}</tool_call> blocks."
			)
		_:
			return (
				"Your last reply was empty. "
				+ "Answer the user's latest request with a clear, non-empty message in the same language as the user."
			)

static func evaluate_response_text(text: String) -> Dictionary:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "reason": "empty"}
	var parsed: Dictionary = process_model_text(trimmed)
	var content: String = String(parsed.get("content", trimmed)).strip_edges()
	if content.is_empty():
		content = trimmed
	return {"ok": true, "parsed": parsed, "content": content}

## Returns a locale key; the UI error strip translates it. Debug previews stay
## in the warning log / response debug store, never in the UI. The extracted
## preview is passed in (it lives in the client's state now).
static func failure_key_for_reason(reason: String, extracted_preview: String = "") -> String:
	var key: String
	match reason:
		"empty":
			key = "oops.emptyResponse"
		"unusable":
			key = "oops.unusableResponse"
		"thinking_only":
			key = "oops.thinkingOnly"
		"invalid_json":
			key = "oops.invalidJson"
		_:
			key = "oops.responseError"
	push_warning("JO: model response rejected (%s). Extracted: %s" % [reason, extracted_preview])
	return key