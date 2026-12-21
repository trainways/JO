extends RefCounted

## HTTP transport mechanics — the thin rider of the decomposition
## (UI_AI.md §1: ai_model_handler.gd → model_client + agent_loop, extracted
## verbatim). Owns the HTTPRequest node, the dispatch echoes, the debug
## previews and the response-envelope extraction statics. POLICY stays above:
## this module emits one `completed` event per response and lets the handler
## decide retry / fail / succeed.
##
## Micro-ordering note: the handler emits query_started BEFORE calling
## dispatch(); originally the pending echoes were set before the emit. Nothing
## observable changed (synchronous build, no re-entrancy), recorded for honesty.

const ThinkingTags := preload("res://scripts/thinking_tags.gd")
const ModelMessages := preload("res://scripts/model/model_messages.gd")

# Providers that accept native OpenAI tool schemas in the payload. The local
# Quadra setup uses text-based <tool_call> tags, so this stays empty; add a
# provider id here if a future backend supports native tool calling.
const NATIVE_TOOL_PROVIDERS: Array[String] = []

signal completed(event: Dictionary)

var config_manager: RefCounted = null
var http_request: HTTPRequest = null

var _in_flight := false
var _pending_provider_id := ""
var _pending_system_prompt := ""
var _pending_messages: Array = []
var _last_api_body_preview := ""
var _last_extracted_text := ""

func setup(owner: Node, p_config_manager: RefCounted) -> void:
	config_manager = p_config_manager
	if http_request != null:
		return
	http_request = HTTPRequest.new()
	owner.add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)

func is_in_flight() -> bool:
	return _in_flight

## Cancel semantics mirror the original handler cancel: clear the echoes,
## stop the client, never touch the queue (Stop cancels the active run only).
func cancel() -> void:
	_in_flight = false
	_pending_provider_id = ""
	if http_request != null and http_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		http_request.cancel_request()

func mark_idle() -> void:
	_in_flight = false

## Debug previews (verbatim move): the last response body/text heads, kept for
## the warning log — never for the UI.
func store_debug(body_text: String, extracted_text: String) -> void:
	_last_api_body_preview = body_text.substr(0, 1200)
	_last_extracted_text = extracted_text.substr(0, 1200)

func last_system_prompt() -> String:
	return _pending_system_prompt

func last_messages() -> Array:
	return _pending_messages.duplicate(true)

func get_debug_body() -> String:
	return _last_api_body_preview

func get_debug_extracted() -> String:
	return _last_extracted_text

## Returns the engine result of HTTPRequest.request() so the caller can run
## its own failure policy (verbatim oops.httpStart path lives upstream).
func dispatch(provider_id: String, provider_cfg: Dictionary, system_prompt: String, messages: Array, options: Dictionary, enable_tools: bool) -> int:
	_pending_provider_id = provider_id
	_pending_system_prompt = system_prompt
	_pending_messages = messages.duplicate(true)
	var payload: Dictionary = _build_payload(provider_id, provider_cfg, system_prompt, messages, options, enable_tools)
	var headers: PackedStringArray = build_headers(provider_id, provider_cfg)
	var url: String = build_url(provider_id, provider_cfg)
	_in_flight = true
	var result: int = http_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if result != OK:
		_in_flight = false
		_pending_provider_id = ""
	return result

## Failure cleanup for a dispatch that could not even start (mirrors the
## original inline branch).
func note_dispatch_failure() -> void:
	_in_flight = false
	_pending_provider_id = ""

func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_in_flight = false
	var provider_id: String = _pending_provider_id
	_pending_provider_id = ""
	var body_text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(body_text) if response_code >= 200 and response_code < 300 else null
	completed.emit({
		"result": result,
		"response_code": response_code,
		"headers": headers,
		"body": body,
		"body_text": body_text,
		"parsed": parsed,
		"provider_id": provider_id,
	})

# --- payload construction ---

func _should_use_native_tools(provider_id: String, enable_tools: bool) -> bool:
	if not enable_tools:
		return false
	if config_manager != null and not bool(config_manager.get_setting("enable_native_tool_calling", true)):
		return false
	if provider_id not in NATIVE_TOOL_PROVIDERS:
		return false
	return true

func _append_native_tools_to_payload(payload: Dictionary, provider_id: String, enable_tools: bool) -> void:
	if not _should_use_native_tools(provider_id, enable_tools):
		return
	# No native tool schemas available (editor tools removed).
	return

func _build_payload(provider_id: String, provider_cfg: Dictionary, system_prompt: String, messages: Array, options: Dictionary, enable_tools: bool) -> Dictionary:
	var temperature: float = float(config_manager.get_setting("temperature", 0.7))
	var max_tokens: int = int(config_manager.get_setting("max_tokens", 4096))
	var model_name: String = String(provider_cfg.get("model", "default"))
	var api_messages: Array = ModelMessages.transform_messages_for_provider(provider_id, messages)
	var payload: Dictionary = {
		"model": model_name,
		"max_tokens": max_tokens,
		"temperature": temperature,
		"messages": prepend_system_message(system_prompt, api_messages),
	}
	_append_native_tools_to_payload(payload, provider_id, enable_tools)
	return payload

static func prepend_system_message(system_prompt: String, messages: Array) -> Array:
	var payload_messages: Array = [{"role": "system", "content": system_prompt}]
	payload_messages.append_array(messages)
	return payload_messages

static func build_headers(provider_id: String, provider_cfg: Dictionary) -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	var api_key: String = String(provider_cfg.get("api_key", ""))
	if not api_key.is_empty():
		headers.append("Authorization: Bearer %s" % api_key)
	return headers

static func build_url(provider_id: String, provider_cfg: Dictionary) -> String:
	var endpoint: String = String(provider_cfg.get("api_endpoint", "")).strip_edges().trim_suffix("/")
	# api_mode drives the paths: configs carry base URLs only.
	if endpoint.contains("/chat/completions") or endpoint.contains("/api/chat") or endpoint.contains("generateContent"):
		return endpoint
	return "%s/chat/completions" % endpoint

# --- response-envelope extraction (shared statics; sampler reuses them) ---

static func extract_native_tool_calls(parsed: Dictionary) -> Array:
	if parsed.is_empty():
		return []
	var choices: Array = parsed.get("choices", [])
	if choices.is_empty():
		return []
	var first: Variant = choices[0]
	if not first is Dictionary:
		return []
	var message: Variant = first.get("message", {})
	if not message is Dictionary:
		return []
	var tool_calls_openai: Variant = message.get("tool_calls", [])
	return tool_calls_openai if tool_calls_openai is Array else []

## The canonical content envelope for a model response: {"type": "text",
## "text": ...}. OpenAI hands back the content as a string (or a multimodal
## parts array); this normalizes it into the app's envelope so the handler and
## everything downstream sees one consistent shape.
static func extract_response_content(parsed: Variant) -> Dictionary:
	if not parsed is Dictionary:
		return {"type": "text", "text": str(parsed)}
	var choices: Array = parsed.get("choices", [])
	if choices.is_empty():
		return {"type": "text", "text": ""}
	var first: Variant = choices[0]
	if first is Dictionary:
		return {"type": "text", "text": openai_choice_to_text(first)}
	return {"type": "text", "text": ""}

static func extract_response_text(parsed: Variant) -> String:
	return String(extract_response_content(parsed).get("text", ""))

# Normalize OpenAI message content — a string, a multimodal parts array, or
# null — into plain text.
static func openai_content_text(content: Variant) -> String:
	if content is String:
		return String(content)
	if content is Array:
		var parts: Array = []
		for part in content:
			if part is Dictionary and String(part.get("type", "")) == "text":
				parts.append(String(part.get("text", "")))
		return "\n".join(parts)
	if content == null:
		return ""
	return str(content)

static func openai_choice_to_text(choice: Dictionary) -> String:
	if choice.has("message") and choice.message is Dictionary:
		var message: Dictionary = choice.message
		var content: String = openai_content_text(message.get("content")).strip_edges()
		var reasoning: String = String(message.get("reasoning_content", "")).strip_edges()
		if reasoning.is_empty():
			var extracted: Dictionary = ThinkingTags.extract_all_thinking(content)
			reasoning = String(extracted.get("thinking", "")).strip_edges()
			content = String(extracted.get("content", content)).strip_edges()
		if not reasoning.is_empty() and content.is_empty():
			return reasoning
		if not reasoning.is_empty() and not content.is_empty():
			return "<thinking>\n%s\n</thinking>\n\n%s" % [reasoning, content]
		return content
	return String(choice.get("text", "")).strip_edges()

static func error_code_from_body(response_code: int, body: PackedByteArray) -> String:
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary:
		var err: Variant = parsed.get("error", {})
		if err is Dictionary:
			# code may be null in API errors; fall back to type. Never String() a
			# Variant directly — String() has no constructor for null/Dictionary.
			var code: String = ""
			var code_variant: Variant = err.get("code", null)
			if code_variant != null:
				code = str(code_variant)
			if code.is_empty():
				var type_variant: Variant = err.get("type", null)
				if type_variant != null:
					code = str(type_variant)
			if not code.is_empty():
				return "oops." + code
		elif err is String and not String(err).is_empty():
			return "oops." + String(err)
	return "oops.http" + str(response_code)

# Tolerantly pull the first JSON object out of a model reply (code fences and
# surrounding chatter allowed).
static func parse_json_object(text: String) -> Dictionary:
	var t := text.strip_edges()
	if t.begins_with("```"):
		var first_nl := t.find("\n")
		if first_nl != -1:
			t = t.substr(first_nl + 1)
		if t.ends_with("```"):
			t = t.trim_suffix("```")
		t = t.strip_edges()
	var start := t.find("{")
	var end := t.rfind("}")
	if start != -1 and end != -1 and end > start:
		var parsed = JSON.parse_string(t.substr(start, end - start + 1))
		return parsed if parsed is Dictionary else {}
	return {}