extends RefCounted

## The agent-loop state machine — extracted verbatim from ai_model_handler.gd
## during the decomposition (UI_AI.md §1: ai_model_handler.gd → model_client
## + agent_loop). Owns every _agent_* state variable, the step/stall/pause
## machinery and the nudge vocabulary. Policy above the line lives in the
## handler facade: it injects the collaborators below and re-emits these
## signals under their frozen public names.
##
## Equivalence notes (verified against the transcript):
## - `enable_tools` arrives as a parameter to handle_response(); the facade
##   assigns it at the exact sites that originally wrote _pending_enable_tools
##   (request start from options; resume forces true), so the nudge gate at
##   the bottom of the decision tree reads the same value as before.
## - The dormant editor-tool husk inside handle_response (empty tool_results,
##   used_native_tools=false) is preserved EXACTLY — cleaning dead scaffolding
##   is a separate approved task, not a side effect of this move.
## - _active_user_language writes stayed with the facade (dead, never-read
##   state); this module neither writes nor reads it.

const ModelText := preload("res://scripts/model/model_text.gd")
const ModelEval := preload("res://scripts/model/model_eval.gd")
const ModelMessages := preload("res://scripts/model/model_messages.gd")

signal step_update(step: int, max_steps: int, summary: String)
signal log_updated(text: String, step: int, max_steps: int)
signal paused_for_user(question: String)

var config_manager: RefCounted = null
var prompts: RefCounted = null

var _dispatch_cb := Callable()   # (provider_id, provider_cfg, system_prompt, messages) -> void
var _success_cb := Callable()    # (success: bool, text: String) -> void
var _failure_cb := Callable()    # (message: String) -> void
var _retry_cb := Callable()      # (reason: String) -> bool
var _idle_hook := Callable()     # () -> void — clears processing/in-flight before pause emits

# --- agent state (verbatim ownership transfer) ---
var _agent_active: bool = false
var _agent_step: int = 0
var _agent_max_steps: int = 24
var _agent_paused: bool = false
var _agent_pause_question: String = ""
var _agent_messages: Array = []
var _agent_system_prompt: String = ""
var _agent_provider_id: String = ""
var _agent_provider_cfg: Dictionary = {}
var _agent_log: PackedStringArray = []
var _agent_stall_count: int = 0
var _agent_last_response_signature: String = ""
var _agent_tools_executed: int = 0
var _agent_act_nudges: int = 0
var _agent_model_tool_batches: int = 0
var _agent_failed_batches: int = 0
var _agent_empty_tag_streak: int = 0
var _agent_verify_streak: int = 0
var _agent_had_mutation: bool = false
var _agent_unparsed_tool_steps: int = 0
var _agent_script_verify_clean: bool = false
var _agent_runtime_checked: bool = false
var _agent_code_only: bool = false
var _agent_read_only_streak: int = 0
var _agent_plain_mode: bool = false
var _agent_plain_text: String = ""

func setup(
	p_config_manager: RefCounted,
	p_prompts: RefCounted,
	dispatch_cb: Callable,
	success_cb: Callable,
	failure_cb: Callable,
	retry_cb: Callable,
	idle_hook: Callable
) -> void:
	config_manager = p_config_manager
	prompts = p_prompts
	_dispatch_cb = dispatch_cb
	_success_cb = success_cb
	_failure_cb = failure_cb
	_retry_cb = retry_cb
	_idle_hook = idle_hook

# --- public surface used by the facade ---

func is_active() -> bool:
	return _agent_active

func is_paused() -> bool:
	return _agent_paused

func get_pause_question() -> String:
	return _agent_pause_question

func get_step() -> int:
	return _agent_step

func get_max_steps() -> int:
	return _agent_max_steps

func get_messages_snapshot() -> Array:
	return _agent_messages.duplicate(true)

func get_provider_id() -> String:
	return _agent_provider_id

func get_provider_cfg() -> Dictionary:
	return _agent_provider_cfg

func get_system_prompt() -> String:
	return _agent_system_prompt

# --- lifecycle ---

func begin(provider_id: String, provider_cfg: Dictionary, user_prompt: String, options: Dictionary) -> void:
	_agent_active = true
	_agent_step = 1
	_agent_max_steps = int(options.get(
		"max_agent_steps",
		config_manager.get_setting("agent_max_steps", 24)
	))
	_agent_max_steps = maxi(_agent_max_steps, 1)
	_agent_provider_id = provider_id
	_agent_provider_cfg = provider_cfg
	_agent_log.clear()
	_agent_stall_count = 0
	_agent_last_response_signature = ""
	_agent_tools_executed = 0
	_agent_act_nudges = 0
	_agent_model_tool_batches = 0
	_agent_failed_batches = 0
	_agent_empty_tag_streak = 0
	_agent_verify_streak = 0
	_agent_had_mutation = false
	_agent_unparsed_tool_steps = 0
	_agent_script_verify_clean = false
	_agent_runtime_checked = false
	_agent_code_only = ModelText.user_wants_code_only(user_prompt)
	_agent_read_only_streak = 0
	_agent_plain_mode = not bool(options.get("agent_mode", true))
	_agent_plain_text = ""
	_agent_system_prompt = prompts.build_system_prompt(user_prompt, options, not _agent_plain_mode)
	if _agent_code_only:
		_agent_system_prompt += (
			"\n\n## Code-only request\n"
			+ "The user wants GDScript code to paste manually — do NOT call create_script or other write tools. "
			+ "Reply with a complete ```gdscript code block using exact node paths from @ mentions / attachments. "
			+ "At most ONE inspect tool if a path is truly unknown, then answer with code and short steps."
		)
	_agent_messages = ModelMessages.build_conversation_messages(user_prompt, options)
	var bootstrap_context: String = prompts.bootstrap_agent_context(user_prompt, _agent_code_only)
	if not bootstrap_context.is_empty():
		var bootstrap_mode: String = prompts.bootstrap_context_mode()
		var bootstrap_label: String = (
			"Minimal context — use tools (search_project_index, get_scene_snapshot, etc.) as needed."
			if bootstrap_mode == "minimal"
			else "Preloaded context (project index + spatial profile when applicable)."
		)
		_agent_log.append("### Bootstrap\n%s" % bootstrap_label)
		_agent_messages.append({
			"role": "user",
			"content": bootstrap_context + ModelText.language_hint_suffix(),
		})
	step_update.emit(_agent_step, _agent_max_steps, "Starting agent loop...")
	_send_agent_request()

func handle_response(text: String, api_parsed: Dictionary, provider_id: String, native_calls: Array, enable_tools: bool) -> void:
	var evaluation: Dictionary = ModelEval.evaluate_response_text(text)
	if not bool(evaluation.get("ok", false)):
		if _retry_cb.is_valid() and bool(_retry_cb.call(String(evaluation.get("reason", "unusable")))):
			return
		reset_agent_state()
		_failure_cb.call(ModelEval.failure_key_for_reason(String(evaluation.get("reason", "unusable"))))
		return
	var parsed: Dictionary = evaluation.get("parsed", ModelEval.process_model_text(text))
	var content: String = String(evaluation.get("content", String(parsed.get("content", text))))
	if _agent_plain_mode:
		# Conversational requests finish with the model's visible reply,
		# not the step log.
		_agent_plain_text = content
	var tool_source: String = ModelText.tool_source_text(parsed, content, text)
	var display_parsed: Dictionary = ModelText.parsed_for_display(parsed, content)
	var formatted: String = ModelEval.format_model_output(display_parsed)
	formatted = ModelText.sanitize_display_text(formatted)
	_agent_log.append("### Step %d\n%s" % [_agent_step, formatted])

	var used_native_tools: bool = false
	if used_native_tools:
		_agent_messages.append(
			ModelMessages.build_native_assistant_history_message(
				provider_id if not provider_id.is_empty() else _agent_provider_id,
				api_parsed,
				content,
				parsed,
				native_calls
			)
		)
	else:
		_agent_messages.append({"role": "assistant", "content": ModelText.content_for_agent_context(content, parsed)})
	log_updated.emit(compose_output(), _agent_step, _agent_max_steps)

	var signature: String = ModelText.agent_response_signature(content, parsed)
	var repeated: bool = not signature.is_empty() and signature == _agent_last_response_signature
	_agent_last_response_signature = signature

	var tool_calls_detected: bool = false
	var empty_tool_tags: bool = false
	var tool_results: Array = []

	# Count tool calls that actually changed/inspected the scene without error.
	var ok_tool_count: int = 0
	for result in tool_results:
		if result is Dictionary and bool(result.get("result", {}).get("ok", false)):
			ok_tool_count += 1
	_agent_tools_executed += ok_tool_count

	if tool_calls_detected and tool_results.is_empty():
		_agent_unparsed_tool_steps += 1
		_agent_log.append(
			"### Tool parse warning (step %d)\nThe model's tool markup could not be executed "
			+ "(JSON/XML). Check the format." % _agent_step
		)
		if _agent_step < _agent_max_steps:
			_agent_messages.append({
				"role": "user",
				"content": (
					"ERROR: Your tool markup was NOT executed. Use ONE of these formats NOW:\n"
					+ "1) Native tool_calls from the API, OR\n"
					+ "2) <tool_call>{\"tool\":\"get_scene_snapshot\",\"params\":{}}</tool_call>, OR\n"
					+ "3) <tool name=\"read_script\"><param name=\"path\">res://scripts/player.gd</param></tool>\n"
					+ "Do NOT repeat the plan — execute tools immediately."
					+ ModelText.language_hint_suffix()
				),
			})
			_agent_step += 1
			step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_retry_tools")
			_send_agent_request()
			return
	elif empty_tool_tags and tool_results.is_empty():
		_agent_empty_tag_streak += 1
		_agent_log.append("### Tool parse warning (step %d)\nFound an empty <tool_call></tool_call> — missing JSON inside the tag. (streak: %d)" % [_agent_step, _agent_empty_tag_streak])
		if _agent_empty_tag_streak >= 3:
			# 3+ empty tags in a row: strip the model's last message to remove the
			# broken pattern, inject a concrete example, and give one last chance.
			_agent_messages.append({
				"role": "user",
				"content": (
					"LAST CHANCE: You have sent empty <tool_call></tool_call> %d times. " % _agent_empty_tag_streak
					+ "The tags are NOT optional formatting — they MUST wrap JSON. "
					+ "Copy this EXACT pattern, replacing only the values:\n"
					+ "<tool_call>{\"tool\":\"get_scene_snapshot\",\"params\":{}}</tool_call>\n"
					+ "<tool_call>{\"tool\":\"inspect_node\",\"params\":{\"node_path\":\"MainMenu\"}}</tool_call>\n"
					+ "<tool_call>{\"tool\":\"set_node_property\",\"params\":{\"node_path\":\"MainMenu\",\"property\":\"visible\",\"value\":true}}</tool_call>\n"
					+ "If you truly have nothing to do, write ONLY a plain text summary with NO <tool_call> tags at all."
					+ ModelText.language_hint_suffix()
				),
			})
			_agent_step += 1
			step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_last_attempt")
			_send_agent_request()
			return
		if _agent_empty_tag_streak >= 5:
			finish_agent_loop(false, "oops.stallEmptyTools")
			return
		if _agent_step < _agent_max_steps:
			_agent_messages.append({
				"role": "user",
				"content": (
					"ERROR: Your <tool_call></tool_call> tag was EMPTY (attempt %d). " % _agent_empty_tag_streak
					+ "You MUST put JSON inside the tags on a SINGLE LINE with no line breaks. Example:\n"
					+ "<tool_call>{\"tool\":\"inspect_node\",\"params\":{\"node_path\":\"MainMenu\"}}</tool_call>\n"
					+ "Do it NOW — one line, no spaces before/after the JSON."
					+ ModelText.language_hint_suffix()
				),
			})
			_agent_step += 1
			step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_fix_empty")
			_send_agent_request()
			return

	if not tool_results.is_empty():
		_agent_model_tool_batches += 1
		var compact_results: String = JSON.stringify(tool_results, "\t")
		_agent_log.append("### Tool results (step %d)\n%s" % [_agent_step, compact_results])

	for entry in tool_results:
		if entry is Dictionary:
			var tool_result: Variant = entry.get("result", {})
			if tool_result is Dictionary and bool(tool_result.get("awaiting_user", false)):
				pause_agent_for_user(String(tool_result.get("question", "")), true)
				return

	if _agent_code_only and ModelText.response_has_code_block(content):
		finish_agent_loop(true, compose_output())
		return

	var batch_read_only: bool = false
	var verify_only: bool = false
	var clean_scripts: bool = false
	if batch_read_only:
		_agent_read_only_streak += 1
	elif ok_tool_count > 0:
		_agent_read_only_streak = 0
	if ok_tool_count > 0:
		_agent_had_mutation = true
		_agent_script_verify_clean = false
		_agent_runtime_checked = false
	if verify_only and clean_scripts:
		_agent_verify_streak += 1

	# Track batches where every tool call failed; stop after two such batches
	# instead of burning all steps re-trying the same broken plan.
	var all_failed: bool = not tool_results.is_empty() and ok_tool_count == 0
	if ok_tool_count > 0:
		_agent_stall_count = 0
		_agent_failed_batches = 0
		_agent_empty_tag_streak = 0

	if verify_only and _agent_had_mutation and _agent_script_verify_clean and _agent_runtime_checked:
		finish_agent_loop(
			true,
			compose_output()
			+ "\n\n---\nVerification complete (0 script and debugger errors). "
			+ "Play-test (F5) if you changed gameplay. If something fails, paste the console error."
		)
		return
	elif all_failed:
		if try_recover_from_tool_errors(tool_results):
			return
		_agent_failed_batches += 1

	if _agent_failed_batches >= 2:
		finish_agent_loop(false, "oops.stallToolFailures")
		return

	var visible_turn: String = ModelText.visible_response_text(content, parsed)
	var had_mutation: bool = false
	if ModelText.has_degenerate_repetition(visible_turn) and not had_mutation and not empty_tool_tags:
		if _agent_tools_executed == 0 and ModelText.response_has_tool_calls(tool_source):
			_agent_messages.append({
				"role": "user",
				"content": (
					"STOP repeating the plan. You already said what you will do — "
					+ "call the tools NOW (get_scene_snapshot, read_script, create_script, set_node_property)."
					+ ModelText.language_hint_suffix()
				),
			})
			_agent_step += 1
			step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_force_tools")
			_send_agent_request()
			return
		finish_agent_loop(
			true,
			compose_output()
			+ "\n\n---\nEl agente se detuvo: respuesta repetitiva detectada."
		)
		return

	# 1) Tools executed -> feed compact results back, continue.
	# Read-only batches (list/find/inspect) do NOT consume an agent step.
	if not tool_results.is_empty() and (_agent_step < _agent_max_steps or batch_read_only or verify_only):
		if ok_tool_count > 0:
			if ModelText.looks_like_task_complete(visible_turn) and not needs_verify_before_finish():
				finish_agent_loop(true, compose_output())
				return
		if used_native_tools:
			for entry in tool_results:
				if not entry is Dictionary:
					continue
				var tool_call_id: String = String(entry.get("tool_call_id", "")).strip_edges()
				if tool_call_id.is_empty():
					continue
				var compact_entry: String = JSON.stringify(entry.get("result", entry))
				if compact_entry.strip_edges().is_empty():
					compact_entry = "{}"
				_agent_messages.append({
					"role": "tool",
					"tool_call_id": tool_call_id,
					"content": compact_entry,
				})
		else:
			var followup: String = build_tool_followup(tool_results)
			_agent_messages.append({"role": "user", "content": followup})
		if not batch_read_only and not verify_only:
			_agent_step += 1
		var summary: String = "ui.agent_step_tools_ran"
		if batch_read_only:
			summary = "ui.agent_step_explore"
		elif verify_only:
			summary = "ui.agent_step_verify"
		elif _agent_read_only_streak >= 2:
			summary = "ui.agent_step_repeat_inspect"
		step_update.emit(_agent_step, _agent_max_steps, summary)
		_send_agent_request()
		return

	if not tool_results.is_empty() and _agent_step >= _agent_max_steps:
		pause_agent_for_user(max_steps_pause_question(), true)
		return

	# 2) No tools this turn — decide: is the response a complete answer or stalling?
	var visible_text: String = ModelText.visible_response_text(content, parsed)
	var looks_done: bool = ModelText.looks_like_task_complete(visible_text)
	var is_substantial: bool = ModelText.response_is_substantial(visible_text)

	# A) If the response looks complete OR is substantial text without tools,
	#    finish immediately — no nudges, no extra steps.
	#    Covers: informational Q&A, final summaries, explanations.
	if looks_done or (is_substantial and not ModelText.response_is_narration_only(content, parsed)):
		if block_hallucinated_summary(visible_text) and push_summary_blocked_nudge():
			return
		if needs_verify_before_finish() and push_verify_nudge([]):
			return
		finish_agent_loop(true, compose_output())
		return
	if (looks_done or repeated) and _agent_tools_executed > 0:
		if block_hallucinated_summary(visible_text) and push_summary_blocked_nudge():
			return
		if needs_verify_before_finish() and push_verify_nudge([]):
			return
		finish_agent_loop(true, compose_output())
		return

	if repeated and _agent_tools_executed == 0:
		_agent_stall_count += 1
	if agent_response_is_stalled(content, parsed):
		_agent_stall_count += 1
	else:
		_agent_stall_count = 0

	if _agent_stall_count >= 2:
		finish_agent_loop(false, "oops.stallNoAction")
		return

	if _agent_step >= _agent_max_steps:
		pause_agent_for_user(max_steps_pause_question(), true)
		return

	if enable_tools:
		var nudge: String
		if _agent_code_only and _agent_read_only_streak >= 1:
			nudge = (
				"You have already inspected the scene. Reply NOW with the complete ```gdscript block "
				+ "and brief steps. Do not use more tools."
			)
		elif _agent_model_tool_batches == 0:
			_agent_act_nudges += 1
			var needs_example: bool = empty_tool_tags or ModelText.response_is_narration_only(content, parsed)
			if _agent_act_nudges > 3:
				finish_agent_loop(
					_agent_tools_executed > 0 or is_substantial,
					"" if is_substantial else "oops.stallNoAction"
				)
				return
			nudge = act_now_nudge(needs_example)
		else:
			nudge = (
				"No tool calls were detected in your last response. "
				+ "If the task requires more scene edits, emit <tool_call> blocks now. "
				+ "If the task is already complete, reply with a short final summary only."
			)
		_agent_messages.append({"role": "user", "content": nudge + ModelText.language_hint_suffix()})
		_agent_step += 1
		step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_waiting")
		_send_agent_request()
		return

	finish_agent_loop(true, compose_output())

# --- loop helpers (verbatim moves) ---

func try_recover_from_tool_errors(tool_results: Array) -> bool:
	if _agent_step >= _agent_max_steps or tool_results.is_empty():
		return false
	var hints: PackedStringArray = []
	for entry in tool_results:
		if not entry is Dictionary:
			continue
		var err: String = String(entry.get("result", {}).get("error", ""))
		var lower: String = err.to_lower()
		if "property not found" in lower and "mesh" in lower:
			hints.append(
				"Use create_cylinder_mesh on the parent (e.g. Player) — NOT set_node_property mesh/height."
			)
		elif err.contains("create_cylinder_mesh"):
			hints.append(err)
	if hints.is_empty():
		return false
	var nudge: String = (
		"Tool error — retry with the correct tool:\n- "
		+ "\n- ".join(hints)
		+ "\nFor a visible player body: "
		+ "<tool_call>{\"tool\":\"create_cylinder_mesh\",\"params\":{\"parent_node_path\":\"Player\",\"node_name\":\"Body\",\"radius\":0.4,\"height\":1.8,\"color\":[0.2,0.6,1.0]}}</tool_call>"
	)
	_agent_messages.append({"role": "user", "content": nudge + ModelText.language_hint_suffix()})
	_agent_step += 1
	step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_fix_tool")
	_send_agent_request()
	return true

func needs_verify_before_finish() -> bool:
	if not _agent_had_mutation or _agent_code_only:
		return false
	if not _agent_script_verify_clean:
		return true
	if _agent_runtime_checked or runtime_verify_optional():
		return false
	return true

func runtime_verify_optional() -> bool:
	# Runtime verification tools were removed with the editor tools; treat
	# runtime checks as optional so the loop never waits on them.
	return true

func push_verify_nudge(tool_results: Array) -> bool:
	if not needs_verify_before_finish():
		return false
	if _agent_step >= _agent_max_steps:
		return false
	var nudge: String
	if not _agent_script_verify_clean:
		nudge = (
			"STOP — do NOT give the final summary yet. You edited scripts/scenes. "
			+ "Call get_script_errors once to check parse/compile and debugger buffer."
		)
	elif not _agent_runtime_checked and not runtime_verify_optional():
		nudge = (
			"Script check passed. BEFORE final summary call get_runtime_errors once "
			+ "(debugger/console panel; ask user to F5 first if gameplay logic changed). "
			+ "If count is 0, then give a short final summary and note playtest if F5 was not run."
		)
	else:
		return false
	_agent_messages.append({"role": "user", "content": nudge + ModelText.language_hint_suffix()})
	_agent_step += 1
	step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_verify_required")
	_send_agent_request()
	return true

func block_hallucinated_summary(text: String) -> bool:
	if _agent_code_only or not ModelText.summary_claims_scene_edits(text):
		return false
	return not _agent_had_mutation and _agent_tools_executed == 0

func push_summary_blocked_nudge() -> bool:
	if _agent_step >= _agent_max_steps:
		return false
	_agent_messages.append({
		"role": "user",
		"content": (
			"STOP: You wrote a final summary claiming scene/script edits, but NO editor tool succeeded. "
			+ "Do NOT describe changes that did not happen. Execute tools NOW "
			+ "(create_cylinder_mesh, set_node_property, create_script, etc.) or admit failure."
			+ ModelText.language_hint_suffix()
		),
	})
	_agent_step += 1
	step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_summary_blocked")
	_send_agent_request()
	return true

func build_tool_followup(tool_results: Array) -> String:
	var compact: String = JSON.stringify(tool_results, "\t")
	var parts: PackedStringArray = [
		"Tool execution results (compact):",
		compact,
	]
	if _agent_read_only_streak >= 2:
		parts.append(
			"STOP inspecting repeatedly. You already have enough scene data. "
			+ "Either call create_script / set_node_property NOW to finish the task, "
			+ "or reply with a final ```gdscript code block if the user wanted code only."
		)
	parts.append(
		"Continue the task. Prefer ONE action per step. "
		+ "If the task is complete, reply with ONE short final summary only (max 8 lines, no emoji spam) "
		+ "and do NOT include <tool_call> blocks."
		+ ModelText.language_hint_suffix()
	)
	return "\n\n".join(parts)

func compose_output() -> String:
	if _agent_plain_mode:
		return _agent_plain_text
	return "\n\n".join(_agent_log)

func max_steps_pause_question() -> String:
	return (
		"Reached the %d-step edit limit. "
		% _agent_max_steps
		+ "Reply «continue» to keep working on the same task, or clarify what is still missing."
	)

static func looks_like_continue_reply(text: String) -> bool:
	var lower: String = text.to_lower().strip_edges()
	var markers: PackedStringArray = [
		"continuar", "continue", "adelante", "go ahead", "sí adelante", "si adelante",
		"yes continue", "keep going", "sigue", "proceed",
	]
	for marker in markers:
		if lower == marker or lower.begins_with(marker + " ") or lower.ends_with(" " + marker):
			return true
	return lower in ["sí", "si", "yes", "ok", "vale"]

func pause_agent_for_user(question: String, partial_success: bool) -> void:
	if question.strip_edges().is_empty():
		question = max_steps_pause_question()
	_agent_paused = true
	_agent_pause_question = question.strip_edges()
	_agent_log.append("### Pausado\n%s" % _agent_pause_question)
	var output: String = (
		compose_output()
		+ "\n\n---\n**Waiting for your reply:** "
		+ _agent_pause_question
	)
	if _idle_hook.is_valid():
		_idle_hook.call()
	paused_for_user.emit(_agent_pause_question)
	_success_cb.call(partial_success, output)

func resume(user_reply: String, provider_id: String, options: Dictionary) -> void:
	_agent_paused = false
	_agent_pause_question = ""
	if looks_like_continue_reply(user_reply):
		var extension: int = int(config_manager.get_setting("agent_step_extension", 12))
		_agent_max_steps += maxi(extension, 1)
	_agent_messages.append({"role": "user", "content": user_reply.strip_edges() + ModelText.language_hint_suffix()})
	step_update.emit(_agent_step, _agent_max_steps, "ui.agent_step_resume")
	_send_agent_request()

func finish_agent_loop(success: bool, text: String) -> void:
	reset_agent_state()
	_success_cb.call(success, text)

func reset_agent_state() -> void:
	_agent_active = false
	_agent_paused = false
	_agent_pause_question = ""
	_agent_step = 0
	_agent_stall_count = 0
	_agent_last_response_signature = ""
	_agent_failed_batches = 0
	_agent_empty_tag_streak = 0
	_agent_verify_streak = 0
	_agent_had_mutation = false
	_agent_unparsed_tool_steps = 0
	_agent_script_verify_clean = false
	_agent_runtime_checked = false
	_agent_tools_executed = 0
	_agent_act_nudges = 0
	_agent_model_tool_batches = 0
	_agent_code_only = false
	_agent_plain_mode = false
	_agent_plain_text = ""
	_agent_read_only_streak = 0
	_agent_messages.clear()
	_agent_log.clear()
	_agent_provider_id = ""
	_agent_provider_cfg = {}
	_agent_system_prompt = ""

func agent_response_is_stalled(content: String, parsed: Dictionary) -> bool:
	var visible: String = ModelText.visible_response_text(content, parsed)
	if visible.is_empty():
		return true
	if visible.length() <= 4 and visible.begins_with("<"):
		return true
	if ModelText.response_has_tool_calls(content):
		return false
	return ModelText.response_asks_user_instead_of_acting(visible)

func act_now_nudge(force_example: bool = false) -> String:
	# Force the model to perform real edits instead of only inspecting/summarizing.
	var example: String = (
		"\n\nValid example (copy the format, do NOT leave <tool_call></tool_call> empty):\n"
		+ "<tool_call>{\"tool\":\"place_scene_builder_item\",\"params\":{"
		+ "\"item_path\":\"res://Data/SceneBuilder/Wall/Wall_08.tres\","
		+ "\"parent_node_path\":\"Floor_1_exit\",\"node_name\":\"Wall_n1\","
		+ "\"position\":[0,0,0],\"scale\":[100,100,100]}}</tool_call>"
	)
	return (
		"You have NOT executed valid tools yet. Do NOT narrate — EMIT <tool_call> JSON now. "
		+ "Do NOT repeat list_project_files from res://. Use preloaded context or find_project_paths. "
		+ "For maps: place_scene_builder_item / instance_scene. "
		+ "Exact format: <tool_call>{\"tool\":\"...\",\"params\":{...}}</tool_call>."
		+ (example if force_example else "")
	)

func _send_agent_request() -> void:
	_dispatch_cb.call(_agent_provider_id, _agent_provider_cfg, _agent_system_prompt, _agent_messages)