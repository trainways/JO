extends RefCounted

# JO model handler — THIN COORDINATOR after the decomposition (UI_AI.md §1:
# "ai_model_handler.gd → model_client.gd + agent_loop.gd", realised with the
# cohesive seams the code actually showed). Every line of behaviour lives in a
# domain module now; this file owns only:
#
#   - the FROZEN public contract ai_interface relies on (11 signals, the
#     query/lifecycle methods, and the http_request handle jo_flow_probe uses),
#   - request queueing + busy/cancel policy,
#   - auth-capture replay (401 redirect following),
#   - response POLICY routing (retry / fail / succeed) on the client's events,
#   - wiring: modules are instantiated here and injected with callbacks.
#
# Where the logic went:
#   scripts/model/model_client.gd   HTTP mechanics, extraction statics
#   scripts/model/model_eval.gd     response evaluation, failure vocabulary
#   scripts/model/model_messages.gd conversation building, provider transforms
#   scripts/model/model_text.gd     display sanitising, response heuristics
#   scripts/model/model_prompts.gd  system-prompt layers, bootstrap context
#   scripts/model/agent_loop.gd     the _agent_* state machine
#   scripts/model/model_sampler.gd  isolated structured sampling
#
# Equivalence discipline: bodies moved VERBATIM (transcript-checked against the
# pre-refactor file); the dormant editor-tool husk inside the loop stayed
# untouched; dead-but-preserved state (_active_user_language) is noted at its
# last home. Anything cleverer than a move is a separate, approved task.

signal query_started(provider_id: String)
signal query_completed(success: bool, text: String)
signal query_failed(error_message: String)
signal query_cancelled()
signal queue_updated(queue_size: int)
signal request_dequeued(user_prompt: String, options: Dictionary)
signal agent_step_update(step: int, max_steps: int, summary: String)
signal agent_log_updated(text: String, step: int, max_steps: int)
signal agent_paused_for_user(question: String)
signal response_retry_attempt(attempt: int, max_attempts: int, reason: String)
signal query_meta(meta: Dictionary)

const ModelClient := preload("res://scripts/model/model_client.gd")
const ModelEval := preload("res://scripts/model/model_eval.gd")
const ModelMessages := preload("res://scripts/model/model_messages.gd")
const ModelText := preload("res://scripts/model/model_text.gd")
const ModelPrompts := preload("res://scripts/model/model_prompts.gd")
const AgentLoop := preload("res://scripts/model/agent_loop.gd")
const ModelSampler := preload("res://scripts/model/model_sampler.gd")
const ToolingCatalog := preload("res://scripts/tooling/tooling_catalog.gd")
const ToolingAffordances := preload("res://scripts/tooling/tooling_affordances.gd")

var config_manager: RefCounted = null
var project_context: RefCounted = null
var skills_manager: RefCounted = null
var project_index: RefCounted = null

## Mirror of the client's HTTPRequest node — jo_flow_probe connects to it
## directly, so the handle stays part of the frozen surface.
var http_request: HTTPRequest = null

var client: RefCounted = null
var loop: RefCounted = null
var prompts: RefCounted = null
var sampler: RefCounted = null

## The capability registry (tooling_registry), attached by the shell once
## routing is live (TOOLING.md phase 3b). Null keeps the capabilities prompt
## section dormant — zero behaviour drift until something attaches it.
var tooling_registry: RefCounted = null

var _pending_enable_tools: bool = false
var _pending_options: Dictionary = {}
var _active_provider_id: String = ""
var _active_provider_cfg: Dictionary = {}
var _active_user_prompt: String = ""
## Dead but preserved: written per request, never read (English-only app).
var _active_user_language: String = "en"
var _request_started_ms: int = 0
var _last_response_usage: Dictionary = {}
var _request_queue: Array = []
var _is_processing: bool = false
var _cancel_requested: bool = false
var _response_retry_count: int = 0

# Last request args, kept so the auth-capture retry can replay verbatim.
var _last_request := {}
var _owner: Node = null
var _auth_capture: RefCounted = null

func setup(
	owner: Node,
	config_mgr: RefCounted,
	context_builder: RefCounted,
	skills: RefCounted,
	index_svc: RefCounted = null
) -> void:
	_owner = owner
	config_manager = config_mgr
	project_context = context_builder
	skills_manager = skills
	project_index = index_svc

	client = ModelClient.new()
	client.setup(owner, config_manager)
	client.completed.connect(_on_transport_completed)
	http_request = client.http_request

	prompts = ModelPrompts.new()
	prompts.setup(config_manager, skills_manager, project_context, project_index, Callable(self, "_capability_section"))

	loop = AgentLoop.new()
	loop.setup(
		config_manager,
		prompts,
		func(provider_id: String, provider_cfg: Dictionary, system_prompt: String, messages: Array) -> void:
			_dispatch_request(provider_id, provider_cfg, system_prompt, messages),
		func(success: bool, text: String) -> void:
			_handle_request_success(success, text),
		func(message: String) -> void:
			_handle_request_failure(message),
		func(reason: String) -> bool:
			return _try_retry_response(reason),
		func() -> void:
			_is_processing = false
			client.mark_idle()
	)
	loop.step_update.connect(func(step: int, max_steps: int, summary: String) -> void:
		agent_step_update.emit(step, max_steps, summary))
	loop.log_updated.connect(func(text: String, step: int, max_steps: int) -> void:
		agent_log_updated.emit(text, step, max_steps))
	loop.paused_for_user.connect(func(question: String) -> void:
		agent_paused_for_user.emit(question))

	sampler = ModelSampler.new()
	sampler.setup(owner, config_manager)

func reload_from_config() -> void:
	if config_manager:
		config_manager.load_config()

func is_busy() -> bool:
	if _is_processing:
		return true
	if client != null and client.is_in_flight():
		return true
	return false

func is_agent_paused() -> bool:
	return loop != null and loop.is_paused()

func get_agent_pause_question() -> String:
	return loop.get_pause_question() if loop != null else ""

func get_queue_size() -> int:
	return _request_queue.size()

func cancel_current_request() -> void:
	_cancel_requested = true
	_response_retry_count = 999
	# Do NOT clear _request_queue — Stop cancels only the active run; queued prompts stay.
	client.cancel()
	loop.reset_agent_state()
	_is_processing = false
	query_cancelled.emit()
	_finish_request_cycle()

func query_provider(provider_id: String, user_prompt: String, options: Dictionary = {}) -> void:
	if client == null or client.http_request == null:
		query_failed.emit("HTTPRequest not initialized")
		return

	var request_item: Dictionary = {
		"provider_id": provider_id,
		"user_prompt": user_prompt,
		"options": options.duplicate(true)
	}
	if is_busy():
		_request_queue.append(request_item)
		_emit_queue_updated()
		return
	_start_request(request_item)

func _start_request(request_item: Dictionary) -> void:
	var provider_id: String = String(request_item.get("provider_id", ""))
	var user_prompt: String = String(request_item.get("user_prompt", ""))
	var options: Dictionary = request_item.get("options", {})
	_cancel_requested = false
	if loop.is_paused():
		# Mirrors the original _resume_agent_loop prologue: processing back on,
		# tools forced enabled for the resumed run, options refreshed.
		_is_processing = true
		_pending_enable_tools = true
		_pending_options = options
		loop.resume(user_prompt, provider_id, options)
		return
	_is_processing = true

	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id).duplicate(true)
	if provider_cfg.is_empty():
		_finish_request_cycle()
		query_failed.emit("oops.unknownProvider")
		return
	if not provider_cfg.get("enabled", false):
		_finish_request_cycle()
		query_failed.emit("oops.providerDisabled")
		return

	if options.has("model_id"):
		provider_cfg["model"] = String(options.get("model_id"))

	# Key requirement is schema-driven: providers declaring
	# "api_auth": "bearer" need a token; the legacy quadra id keeps its old gate.
	var needs_key: bool = String(provider_cfg.get("api_auth", "")) == "bearer" \
		or provider_id in ["quadra"]
	if needs_key and String(provider_cfg.get("api_key", "")).strip_edges().is_empty():
		_finish_request_cycle()
		query_failed.emit("oops.needsKey")
		return

	# JO chat is conversational: the agent loop (tool nudges) only runs when
	# the caller explicitly asks for agent mode.
	_pending_enable_tools = bool(options.get("agent_mode", true))
	_pending_options = options
	_active_provider_id = provider_id
	_active_provider_cfg = provider_cfg.duplicate(true)
	_active_user_prompt = user_prompt
	_active_user_language = ModelText.detect_language(user_prompt)
	_request_started_ms = Time.get_ticks_msec()
	_last_response_usage = {}
	_response_retry_count = 0

	loop.begin(provider_id, provider_cfg, user_prompt, options)

func _finish_request_cycle() -> void:
	_is_processing = false
	_cancel_requested = false
	_process_next_queued_request()

func _process_next_queued_request() -> void:
	_emit_queue_updated()
	if _request_queue.is_empty():
		return
	var next_item: Dictionary = _request_queue.pop_front()
	_emit_queue_updated()
	request_dequeued.emit(String(next_item.get("user_prompt", "")), next_item.get("options", {}))
	_start_request(next_item)

func _emit_queue_updated() -> void:
	queue_updated.emit(_request_queue.size())

func _was_cancelled() -> bool:
	return _cancel_requested

func _handle_request_failure(error_message: String) -> void:
	client.mark_idle()
	if _was_cancelled():
		return
	if loop.is_active():
		loop.reset_agent_state()
	# Clear processing flag BEFORE emitting so is_busy() is false in the handler.
	_is_processing = false
	_cancel_requested = false
	query_failed.emit(error_message)
	_process_next_queued_request()

func _handle_request_success(success: bool, text: String) -> void:
	client.mark_idle()
	if _was_cancelled():
		return
	# Clear processing flag BEFORE emitting so is_busy() is false in the handler.
	_is_processing = false
	_cancel_requested = false
	query_completed.emit(success, text)
	query_meta.emit(_build_query_meta())
	_process_next_queued_request()

func _build_query_meta() -> Dictionary:
	var ms: int = maxi(0, Time.get_ticks_msec() - _request_started_ms)
	var out_tok := int(_last_response_usage.get("completion_tokens", 0))
	var in_tok := int(_last_response_usage.get("prompt_tokens", 0))
	var tps := 0.0
	if ms > 0 and out_tok > 0:
		tps = out_tok / (ms / 1000.0)
	return {
		# Message time (unix seconds) — the info popover renders it human-friendly.
		"time": Time.get_unix_time_from_system(),
		"ms": ms,
		"in_tokens": in_tok,
		"out_tokens": out_tok,
		"total_tokens": out_tok + in_tok,
		"tokens_per_s": tps,
		# Estimated when the API gave no usage counters.
		"estimated": out_tok == 0,
	}

func _send_single_request(provider_id: String, provider_cfg: Dictionary, user_prompt: String, options: Dictionary) -> void:
	if user_prompt.strip_edges().is_empty():
		_finish_request_cycle()
		_handle_request_failure("oops.emptyPrompt")
		return
	_last_request = {
		"provider_id": provider_id,
		"provider_cfg": provider_cfg.duplicate(true),
		"user_prompt": user_prompt,
		"options": options.duplicate(true),
	}
	var system_prompt: String = prompts.build_system_prompt(user_prompt, options, false)
	var messages: Array = ModelMessages.build_conversation_messages(user_prompt, options)
	_dispatch_request(provider_id, provider_cfg, system_prompt, messages)

func _dispatch_request(provider_id: String, provider_cfg: Dictionary, system_prompt: String, messages: Array) -> void:
	query_started.emit(provider_id)
	var result: int = client.dispatch(provider_id, provider_cfg, system_prompt, messages, _pending_options, _pending_enable_tools)
	if result != OK:
		client.note_dispatch_failure()
		if loop.is_active():
			loop.reset_agent_state()
		_handle_request_failure("oops.httpStart")

# --- transport policy: the verbatim _on_request_completed decision tree ---

func _on_transport_completed(event: Dictionary) -> void:
	if _was_cancelled():
		return
	var result: int = int(event.get("result", -1))
	var response_code: int = int(event.get("response_code", 0))
	var headers: PackedStringArray = event.get("headers", PackedStringArray())
	var body: PackedByteArray = event.get("body", PackedByteArray())
	var body_text: String = String(event.get("body_text", ""))
	var provider_id: String = String(event.get("provider_id", ""))

	if result != HTTPRequest.RESULT_SUCCESS:
		if loop.is_active():
			loop.reset_agent_state()
		_handle_request_failure("oops.network")
		return
	if response_code == 401:
		# The server refuses: follow its auth redirect instead of failing.
		var auth_url := _auth_url_from_response(headers, body)
		if not auth_url.is_empty() and _last_request.has("provider_id"):
			if loop.is_active():
				loop.reset_agent_state()
			_begin_auth_capture(String(_last_request.get("provider_id")), auth_url)
			return
	if response_code < 200 or response_code >= 300:
		if loop.is_active():
			loop.reset_agent_state()
		_handle_request_failure(ModelClient.error_code_from_body(response_code, body))
		return

	var parsed: Variant = event.get("parsed", null)
	if parsed == null:
		client.store_debug(body_text, "")
		if _try_retry_response("invalid_json"):
			return
		if loop.is_active():
			loop.reset_agent_state()
		_handle_request_failure(ModelEval.failure_key_for_reason("invalid_json", client.get_debug_extracted()))
		return

	if parsed is Dictionary and parsed.has("error"):
		client.store_debug(body_text, String(parsed.get("error", "")))
		_handle_request_failure("API error: %s" % String(parsed.get("error", "unknown")))
		return

	var api_dict: Dictionary = parsed if parsed is Dictionary else {}
	var text: String = String(ModelClient.extract_response_text(api_dict))
	var native_calls: Array = ModelClient.extract_native_tool_calls(api_dict)
	var usage_v: Variant = api_dict.get("usage", {})
	_last_response_usage = usage_v if usage_v is Dictionary else {}
	client.store_debug(body_text, text)
	if text.is_empty() and native_calls.is_empty():
		if _try_retry_response("empty"):
			return
		if loop.is_active():
			loop.reset_agent_state()
		_handle_request_failure(ModelEval.failure_key_for_reason("empty", client.get_debug_extracted()))
		return

	if loop.is_active():
		loop.handle_response(text, api_dict, provider_id, native_calls, _pending_enable_tools)
	else:
		_handle_single_response(text, api_dict, provider_id, native_calls)

func _handle_single_response(text: String, api_parsed: Dictionary = {}, provider_id: String = "", native_calls: Array = []) -> void:
	var evaluation: Dictionary = ModelEval.evaluate_response_text(text)
	if not bool(evaluation.get("ok", false)):
		if _try_retry_response(String(evaluation.get("reason", "unusable"))):
			return
		_handle_request_failure(ModelEval.failure_key_for_reason(String(evaluation.get("reason", "unusable")), client.get_debug_extracted()))
		return
	var parsed: Dictionary = evaluation.get("parsed", ModelEval.process_model_text(text))
	var content: String = String(evaluation.get("content", String(parsed.get("content", text))))
	var final_text: String = ModelEval.format_model_output(parsed)
	# Tool results never enter the chat text; they belong to the debug log.
	_handle_request_success(true, final_text)

func _try_retry_response(reason: String) -> bool:
	if _was_cancelled():
		return false
	var max_retries: int = ModelEval.max_response_retries(
		int(config_manager.get_setting("max_response_retries", ModelEval.DEFAULT_RESPONSE_RETRIES))
	)
	if _response_retry_count >= max_retries:
		return false
	_response_retry_count += 1
	response_retry_attempt.emit(_response_retry_count, max_retries, reason)
	var retry_messages: Array = _build_retry_messages(reason)
	if loop.is_active():
		agent_step_update.emit(
			loop.get_step(),
			loop.get_max_steps(),
			"Retry %d/%d" % [_response_retry_count, max_retries]
		)
		_dispatch_request(loop.get_provider_id(), loop.get_provider_cfg(), loop.get_system_prompt(), retry_messages)
	else:
		_dispatch_request(_active_provider_id, _active_provider_cfg, client.last_system_prompt(), retry_messages)
	return true

func _build_retry_messages(reason: String = "empty") -> Array:
	var messages: Array = []
	if loop.is_active():
		messages = loop.get_messages_snapshot()
	else:
		messages = client.last_messages()
		if messages.is_empty():
			messages = ModelMessages.build_conversation_messages(_active_user_prompt, _pending_options)
	messages.append({"role": "user", "content": ModelEval.retry_nudge_message(reason)})
	return messages

# --- auth capture (401 redirect following), verbatim move ---

# Pull an auth URL out of a 401: Location header first, then body fields.
func _auth_url_from_response(headers: PackedStringArray, body: PackedByteArray) -> String:
	for h in headers:
		var hl := String(h).to_lower()
		if hl.begins_with("location:"):
			return String(h).substr(9).strip_edges()
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary:
		for key in ["auth_url", "redirect_url", "authorization_url", "url"]:
			var v := String(parsed.get(key, ""))
			if v.begins_with("http"):
				return v
	return ""

func _begin_auth_capture(provider_id: String, auth_url: String) -> void:
	if _auth_capture != null:
		_handle_request_failure("Auth capture already in progress")
		return
	_auth_capture = preload("res://scripts/auth_capture.gd").new()
	_auth_capture.token_ready.connect(func(token: String) -> void:
		_on_auth_token(provider_id, token)
	)
	_auth_capture.failed.connect(func(message: String) -> void:
		_auth_capture = null
		_handle_request_failure(message)
	)
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id)
	if _owner == null:
		_auth_capture = null
		_handle_request_failure("Auth capture needs a UI owner")
		return
	_auth_capture.run(_owner.get_tree(), auth_url, provider_cfg)

func _on_auth_token(provider_id: String, token: String) -> void:
	_auth_capture = null
	var cfg: Dictionary = _last_request.get("provider_cfg", {}).duplicate(true)
	cfg["api_key"] = token
	config_manager.set_provider_config(provider_id, cfg)
	var replay: Dictionary = _last_request.duplicate(true)
	replay["provider_cfg"] = cfg
	replay["provider_id"] = provider_id
	_send_single_request(
		provider_id,
		cfg,
		String(replay.get("user_prompt", "")),
		replay.get("options", {})
	)

# --- delegated public utilities ---

func sanitize_display_text(text: String) -> String:
	return ModelText.sanitize_display_text(text)

func sample_json(prompt: String, context_messages: Array = [], callback: Callable = Callable()) -> void:
	if sampler == null:
		push_error("JO: sample_json requested before setup()")
		if callback.is_valid():
			callback.call({}, "handler not initialised")
		return
	sampler.sample_json(prompt, context_messages, callback)

# --- tooling seam (TOOLING.md §6): dormant until a registry is attached ---

## The shell calls this once routing is live; until then the capabilities
## prompt section stays empty and nothing about requests changes.
func attach_tooling(registry: RefCounted) -> void:
	tooling_registry = registry

## Builds the model-facing capabilities section: skills (toggle-gated), tools
## (admin-gated by the catalogue), and the active skill's own media-derived
## affordances (§5 matrix). Pure assembly + serialisation — see tooling_catalog.
func _capability_section() -> String:
	if tooling_registry == null or config_manager == null:
		return ""
	var records: Array = []
	var affordances: Array = []
	if skills_manager != null:
		records = ToolingCatalog.skill_records(skills_manager)
		var active_id := String(skills_manager.active_skill_id)
		if not active_id.is_empty():
			var derived := ToolingAffordances.derive_with_faults(active_id, skills_manager.get_active_skill_front())
			affordances = derived.get("caps", [])
			for fault in derived.get("faults", []):
				# L8: malformed skill media is named, never silently swallowed.
				# Full surfacing (Tools pane) lands with the phase-4 panel.
				push_warning("JO: %s — %s (%s)" % [active_id, str(fault.get("code", "")), str(fault.get("detail", ""))])
	var tool_records: Array = []
	if "docs" in tooling_registry:
		var docs_dict: Variant = tooling_registry.docs
		if docs_dict is Dictionary:
			tool_records = docs_dict.values()
	var caps := ToolingCatalog.assemble({
		"skills": records,
		"tools": tool_records,
		"affordances": affordances,
		"admin_mode": ToolingCatalog.is_admin_mode(),
		"skills_offering": bool(config_manager.get_setting("skills_tool_offering", true)),
	})
	return ToolingCatalog.to_text_catalogue(caps)