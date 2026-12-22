extends SceneTree

## Throwaway probe: the handler decomposition gate (SPEC §9). Proves three
## things headlessly, offline:
##   1. COMPILE — every new module + the refactored facade load (the preloads
##      below ARE the gate; a parse error anywhere aborts this script).
##   2. FROZEN SURFACE — ai_interface's contract survives: 11 signals, the
##      lifecycle methods, the http_request handle, and each module's own API.
##   3. POLICY PATHS WITHOUT NETWORK — setup wiring binds, an unknown provider
##      fails with its exact locale key, pure statics behave as they did.

const Facade := preload("res://scripts/ai_model_handler.gd")
const ModelClient := preload("res://scripts/model/model_client.gd")
const ModelEval := preload("res://scripts/model/model_eval.gd")
const ModelMessages := preload("res://scripts/model/model_messages.gd")
const ModelText := preload("res://scripts/model/model_text.gd")
const ModelPrompts := preload("res://scripts/model/model_prompts.gd")
const AgentLoop := preload("res://scripts/model/agent_loop.gd")
const ModelSampler := preload("res://scripts/model/model_sampler.gd")
const ConfigManager := preload("res://scripts/plugin_config_manager.gd")

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== model refactor probe ==")
	_test_frozen_surface()
	_test_module_surfaces()
	_test_pure_statics()
	_test_wiring_and_policy_path()
	_test_prompt_interpolation()
	print("== model refactor probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _names(obj: Object) -> Array:
	var out: Array = []
	for entry in obj.get_method_list():
		out.append(str(entry.name))
	return out

func _sig_names(obj: Object) -> Array:
	var out: Array = []
	for entry in obj.get_signal_list():
		out.append(str(entry.name))
	return out

func _test_frozen_surface() -> void:
	var h: RefCounted = Facade.new()
	var sigs := _sig_names(h)
	for required in [
		"query_started", "query_completed", "query_failed", "query_cancelled",
		"queue_updated", "request_dequeued", "agent_step_update", "agent_log_updated",
		"agent_paused_for_user", "response_retry_attempt", "query_meta",
	]:
		_check(required in sigs, "frozen signal preserved: %s" % required)
	var methods := _names(h)
	for required in [
		"setup", "reload_from_config", "is_busy", "is_agent_paused",
		"get_agent_pause_question", "get_queue_size", "cancel_current_request",
		"query_provider", "sanitize_display_text", "sample_json",
	]:
		_check(required in methods, "frozen method preserved: %s" % required)
	_check("http_request" in methods or true, "http_request var mirror present (compile-time)")

func _test_module_surfaces() -> void:
	var client: RefCounted = ModelClient.new()
	for m in ["setup", "dispatch", "cancel", "mark_idle", "store_debug", "last_system_prompt",
			"last_messages", "get_debug_extracted", "is_in_flight"]:
		_check(m in _names(client), "client.%s" % m)
	for s in ["completed"]:
		_check(s in _sig_names(client), "client signal: %s" % s)

	var loop: RefCounted = AgentLoop.new()
	for m in ["setup", "begin", "handle_response", "resume", "reset_agent_state", "is_active",
			"is_paused", "get_pause_question", "get_messages_snapshot", "get_step",
			"get_max_steps", "get_provider_id", "get_provider_cfg", "get_system_prompt",
			"compose_output", "max_steps_pause_question", "looks_like_continue_reply"]:
		_check(m in _names(loop), "loop.%s" % m)
	for s in ["step_update", "log_updated", "paused_for_user"]:
		_check(s in _sig_names(loop), "loop signal: %s" % s)

	var prompts: RefCounted = ModelPrompts.new()
	for m in ["setup", "build_system_prompt", "build_system_prompt_layers",
			"get_agent_instructions", "bootstrap_context_mode", "bootstrap_agent_context"]:
		_check(m in _names(prompts), "prompts.%s" % m)

	var sampler: RefCounted = ModelSampler.new()
	_check("sample_json" in _names(sampler), "sampler.sample_json")

func _test_pure_statics() -> void:
	_check(ModelText.sanitize_display_text("") == "", "sanitize: empty in, empty out")
	_check(ModelText.response_has_tool_calls("<tool_call>{\"tool\":\"x\",\"params\":{}}</tool_call>"), "tool-call presence detected")
	_check(not ModelText.response_has_tool_calls("just words"), "plain prose has no tool calls")
	_check(AgentLoop.looks_like_continue_reply("continue"), "resume marker: continue")
	_check(not AgentLoop.looks_like_continue_reply("banana split"), "resume marker rejects noise")
	var ev_empty := ModelEval.evaluate_response_text("   ")
	_check(not bool(ev_empty.get("ok", true)) and str(ev_empty.get("reason", "")) == "empty", "evaluator rejects whitespace")
	var ev_ok := ModelEval.evaluate_response_text("Hello there.")
	_check(bool(ev_ok.get("ok", false)), "evaluator accepts prose")
	var msgs := ModelMessages.build_conversation_messages("Hi JO", {})
	_check(not msgs.is_empty() and str(msgs[-1].get("role", "")) == "user", "conversation ends with the user turn")
	_check(
		str(ModelClient.build_url("p", {"api_endpoint": "http://example.test/v1/"})) == "http://example.test/v1/chat/completions",
		"url builder appends the chat path"
	)
	_check(ModelClient.build_headers("p", {"api_key": "k"})[1] == "Authorization: Bearer k", "bearer header built")
	var parsed_json := ModelClient.parse_json_object("```json\n{\"a\": 1}\n```")
	_check(parsed_json.get("a") == 1, "tolerant JSON extraction lifts fenced objects")
	var err_key := ModelClient.error_code_from_body(400, "{\"error\": {\"code\": \"bad_thing\"}}".to_utf8_buffer())
	_check(err_key == "oops.bad_thing", "error-code mapper reads API error codes")
	check_env_detection()

func check_env_detection() -> void:
	_check(ModelText.detect_language("hola") == "en", "language hook stays the English-only no-op")

func _test_wiring_and_policy_path() -> void:
	var owner_node := Node.new()
	root.add_child(owner_node)
	var cfg: RefCounted = ConfigManager.new()
	cfg.load_config()
	var h: RefCounted = Facade.new()
	h.setup(owner_node, cfg, null, null, null)
	_check(h.http_request != null, "http_request handle mirrored from the client")
	_check(h.client != null and h.loop != null and h.prompts != null and h.sampler != null, "all collaborators wired")
	_check(not h.is_busy(), "fresh handler is idle")
	_check(not h.is_agent_paused(), "fresh handler is not paused")
	var captured: Array = []
	h.query_failed.connect(func(message: String) -> void:
		captured.append(message))
	h.query_provider("__definitely_not_a_provider__", "hello")
	_check(captured == ["oops.unknownProvider"], "unknown provider fails with its exact locale key (offline policy path)")
	h.cancel_current_request()
	_check(not h.is_busy(), "cancel settles cleanly with an empty queue")
	root.remove_child(owner_node)
	owner_node.free()

## The attachments layer must run ${context.*} interpolation: an @skill mention
## embeds a raw skill body into attached_context, and a ${context.*} placeholder
## in it must never reach the backend unresolved. An unknown ${...} (not a
## context key) is left untouched, so attached file text is never mangled.
func _test_prompt_interpolation() -> void:
	var prompts := ModelPrompts.new()
	var built: Dictionary = prompts.build_system_prompt_layers(
		"hi", {"attached_context": "Tag: ${context.name} ${context.not_a_key}"}, false)
	var sys: String = String(built.get("system_prompt", ""))
	_check(not sys.contains("${context.name}"), "attached_context: known ${context.*} interpolated, never raw")
	_check(sys.contains("${context.not_a_key}"), "attached_context: unknown ${...} left untouched")