extends RefCounted

## System-prompt assembly and bootstrap context — service-injected instance.
## Extracted verbatim from ai_model_handler.gd during the decomposition
## (UI_AI.md §1). Services arrive via setup(); the module owns no request
## state and never touches the network. The redundant null-guards inside the
## layer builder are preserved exactly as they were — tidying dead guards is
## a separate, approved task, not a side effect of this move.

const ContextVars := preload("res://scripts/context_vars.gd")

var config_manager: RefCounted = null
var skills_manager: RefCounted = null
var project_context: RefCounted = null
var project_index: RefCounted = null

## Optional callable () -> String returning the capabilities section (TOOLING.md
## §6). Installed by the handler facade; dormant (empty string) until a tooling
## registry is attached — no behaviour drift without one.
var capability_cb := Callable()

func setup(p_config_manager: RefCounted, p_skills_manager: RefCounted, p_project_context: RefCounted, p_project_index: RefCounted = null, p_capability_cb: Callable = Callable()) -> void:
	config_manager = p_config_manager
	skills_manager = p_skills_manager
	project_context = p_project_context
	project_index = p_project_index
	capability_cb = p_capability_cb

func build_system_prompt(user_prompt: String, options: Dictionary, agent_mode: bool) -> String:
	var built: Dictionary = build_system_prompt_layers(user_prompt, options, agent_mode)
	var prompt: String = String(built.get("system_prompt", ""))
	var directive: String = (
		"## Language\n"
		+ "CRITICAL: Always respond in English across all steps, regardless of the language "
		+ "of tool results or scene context."
	)
	return "%s\n\n%s" % [directive, prompt]

func build_system_prompt_layers(user_prompt: String, options: Dictionary, agent_mode: bool) -> Dictionary:
	var layers: PackedStringArray = []
	var sections: PackedStringArray = []
	# One canonical variable table drives every ${context.*} substitution below.
	var vars := ContextVars.build(
		config_manager,
		String(skills_manager.get_active_skill_content()) if skills_manager != null else "",
		skills_manager.get_active_skill_front() if skills_manager != null else {}
	)
	if skills_manager:
		var catalog_text: String = ContextVars.interpolate(String(skills_manager.get_skills_catalog_prompt()), vars)
		if not catalog_text.is_empty():
			layers.append("skills")
			sections.append(catalog_text)
		var skill_text: String = ContextVars.interpolate(String(skills_manager.get_active_skill_content()), vars)
		if not skill_text.is_empty():
			layers.append("skill")
			sections.append("## Active skill\n%s" % skill_text)
	if capability_cb.is_valid():
		var cap_section: String = str(capability_cb.call())
		if not cap_section.is_empty():
			layers.append("capabilities")
			sections.append(cap_section)
	var attached_context: String = String(options.get("attached_context", ""))
	if not attached_context.is_empty():
		layers.append("attachments")
		# @skill mentions embed raw skill bodies here — interpolate them so a
		# ${context.*} placeholder can never reach the backend unresolved.
		sections.append(ContextVars.interpolate(attached_context, vars))
	if project_context:
			layers.append("context")
			# context_depth can arrive as int/float (message-window count) or a
			# depth-level string; String() has no float constructor, so convert safely.
			var depth_value: Variant = options.get("context_depth", "")
			var depth: String = ""
			if depth_value is int or depth_value is float:
				depth = "intermediate"
			elif depth_value != null:
				depth = str(depth_value)
			if depth.is_empty() or (depth.is_valid_int() and depth.to_int() >= 0):
				depth = "intermediate"
				if agent_mode and str(config_manager.get_setting("bootstrap_context_mode", "minimal")) == "minimal":
					depth = "basic"
			sections.append(String(project_context.build_context(depth)))
	if agent_mode:
		layers.append("agent")
		sections.append(get_agent_instructions())
	return {"system_prompt": "\n\n".join(sections), "layers": layers}

func get_agent_instructions() -> String:
	return get_full_agent_instructions()

func get_full_agent_instructions() -> String:
	return (
		"## Agent mode\n"
		+ "You act over multiple steps using editor tools to ACTUALLY perform the user's task.\n"
		+ "CRITICAL STEP EFFICIENCY:\n"
		+ "- If the user asks a QUESTION (not a task), answer it directly in ONE step. No tools needed.\n"
		+ "- Do NOT narrate plans, repeat system rules, or announce what you will do. ACT or ANSWER.\n"
		+ "- Do NOT output thinking/planning as visible text. Keep reasoning internal.\n"
		+ "- ONE step = ONE action batch or ONE direct answer. If no tools are needed, the loop ends.\n"
		+ "- When the user asks to find/download assets from the internet, ALWAYS call web_search immediately.\n"
		+ "Every step that needs data or edits MUST include at least one valid "
		+ "<tool_call>{\"tool\":\"...\",\"params\":{...}}</tool_call> with JSON inside — NEVER empty tags.\n"
		+ "Scripts: read_script to read, create_script to write/attach (attach_to \".\" = scene root).\n"
		+ "Internet assets: web_search (mode web|images) to find URLs, then download_file into res://.\n"
		+ "Do NOT loop save_scene + get_script_errors. Verify once, then give a final summary in the user's language.\n"
		+ "BEFORE the final summary (mandatory after script/scene edits): get_script_errors — parse/compile.\n"
		+ "Only reply with a final summary AFTER verification passes (max 8 lines, no emoji spam)."
	)

# --- bootstrap context ---

func bootstrap_context_mode() -> String:
	if config_manager == null:
		return "minimal"
	return String(config_manager.get_setting("bootstrap_context_mode", "minimal")).strip_edges().to_lower()

## code_only mirrors the caller's _agent_code_only decision (passed in so this
## module keeps no request state).
func bootstrap_agent_context(user_prompt: String, code_only: bool) -> String:
	if code_only:
		return ""
	var mode: String = bootstrap_context_mode()
	var lower: String = user_prompt.to_lower()
	if project_index != null and project_index.has_method("is_ready"):
		if bool(config_manager.get_setting("enable_project_index", true)) and project_index.is_ready():
			var indexed: String = String(project_index.build_agent_bootstrap(user_prompt, mode))
			if not indexed.is_empty():
				if mode == "full":
					indexed = append_spatial_bootstrap(indexed, lower)
				elif prompt_needs_spatial_mapping(lower):
					indexed += (
						"\n\nSpatial task detected — call get_scene_spatial_profile + get_asset_bounds before placing props."
					)
				return indexed
	# Scene-builder/scene-snapshot preloads required the editor tools,
	# which are gone; without the index there is simply no bootstrap.
	return ""

func prompt_needs_spatial_mapping(lower_prompt: String) -> bool:
	var keywords: PackedStringArray = [
		"floor_", "stairs", "build", "tile", "level", "layout",
	]
	for keyword in keywords:
		if lower_prompt.contains(keyword):
			return true
	return false

func append_spatial_bootstrap(base: String, lower_prompt: String) -> String:
	# Spatial profiling required the editor tools, which are gone.
	return base