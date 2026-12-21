extends RefCounted

## Response text heuristics and display sanitising — PURE statics, no state.
## Extracted verbatim from ai_model_handler.gd during the decomposition
## (UI_AI.md §1: god-class breakdown). Logic is byte-identical; only the
## cross-module surface lost its underscore prefix (§9 naming).

const EMOJI_TOKENS := ["🎮", "✅", "❌", "*", "#", "`", "—"]
const STRIP_TOKENS := ["🎮", "✅", "❌", "⚠️", "✨", "🔧", "💭", "•", "—", "-"]

const MAX_LINES := 72
const MAX_CHARS := 9000

# --- display sanitising (public: ai_interface calls it through the facade) ---

static func sanitize_display_text(text: String) -> String:
	if text.is_empty():
		return text
	var lines: PackedStringArray = text.split("\n")
	var output: PackedStringArray = []
	var seen_normalized: Dictionary = {}
	var emoji_streak: int = 0
	var skipped_emoji: int = 0
	var skipped_dup: int = 0
	for line_idx in lines.size():
		var line: String = lines[line_idx]
		var trimmed: String = line.strip_edges()
		if _is_jsonish_line(trimmed):
			skipped_dup += 1
			continue
		if _is_filler_line(trimmed):
			var filler_key: String = _normalize_line_for_dedupe(trimmed)
			if seen_normalized.has(filler_key):
				skipped_dup += 1
				continue
			seen_normalized[filler_key] = true
		if _is_emoji_only_line(trimmed):
			emoji_streak += 1
			if emoji_streak > 0:
				skipped_emoji += 1
				continue
		else:
			emoji_streak = 0
		var normalized: String = _normalize_line_for_dedupe(trimmed)
		if not normalized.is_empty() and normalized.length() < 120 and seen_normalized.has(normalized):
			skipped_dup += 1
			continue
		if not normalized.is_empty():
			seen_normalized[normalized] = true
		output.append(line)
		if output.size() >= MAX_LINES:
			var omitted: int = maxi(0, lines.size() - line_idx - 1)
			output.append("... (%d lines omitted)" % omitted)
			break
	var result: String = "\n".join(output)
	if result.length() > MAX_CHARS:
		result = "%s\n... (truncated)" % result.substr(0, MAX_CHARS)
	# NOTE: no "(N lines hidden)" notes here — those are debug details and the
	# chat must stay clean. They are counted for the debug log only.
	return result.strip_edges()

static func has_degenerate_repetition(text: String) -> bool:
	var lines: PackedStringArray = text.split("\n")
	if lines.size() < 12:
		return false
	var emoji_only: int = 0
	var normalized_counts: Dictionary = {}
	for line in lines:
		var trimmed: String = line.strip_edges()
		if trimmed.is_empty():
			continue
		if _is_toolish_line(trimmed):
			continue
		if _is_emoji_only_line(trimmed):
			emoji_only += 1
			continue
		var key: String = _normalize_line_for_dedupe(trimmed)
		if key.is_empty():
			continue
		normalized_counts[key] = int(normalized_counts.get(key, 0)) + 1
	if emoji_only >= 6:
		return true
	for count in normalized_counts.values():
		if int(count) >= 6:
			return true
	return false

static func _is_jsonish_line(line: String) -> bool:
	var trimmed: String = line.strip_edges().replace("[lb]", "[").replace("[rb]", "]")
	if trimmed.is_empty():
		return false
	if trimmed in ["]", "}", "{", "[", "},"]:
		return true
	if trimmed.begins_with("[") or trimmed.begins_with("{") or trimmed.begins_with("}"):
		return true
	if trimmed.contains("\"tool\"") or trimmed.contains("\"ok\"") or trimmed.contains("\"InputMap\""):
		return true
	return false

static func _is_filler_line(line: String) -> bool:
	var lower: String = _normalize_line_for_dedupe(line)
	if lower.is_empty() or lower.length() > 90:
		return false
	var markers: PackedStringArray = [
		"listo", "pruevalo", "aviso", "esperando",
		"script actualizado", "tarea completada", "problemas resueltos",
		"ready", "try it", "waiting for", "task complete",
	]
	for marker in markers:
		if lower.contains(marker):
			return true
	return false

static func _is_toolish_line(line: String) -> bool:
	var lower: String = line.to_lower()
	if lower.begins_with("{") or lower.begins_with("["):
		return true
	var markers: PackedStringArray = [
		"node_name", "parent_node_path", "parent_path", "position", "rotation",
		"scale", "item_path", "scene_path", "ground_", "wall_", "floor_",
		"tool_call", "validation error", "renombro", "mismo problema",
	]
	for marker in markers:
		if lower.contains(marker):
			return true
	return false

static func _is_emoji_only_line(line: String) -> bool:
	if line.is_empty():
		return false
	var stripped: String = line
	for token in STRIP_TOKENS:
		stripped = stripped.replace(token, "")
	return stripped.strip_edges().is_empty()

static func _normalize_line_for_dedupe(line: String) -> String:
	var normalized: String = line.to_lower()
	for token in EMOJI_TOKENS:
		normalized = normalized.replace(token, "")
	var regex := RegEx.new()
	regex.compile("\\s+")
	return regex.sub(normalized, " ", true).strip_edges()

# --- visible-response family ---

static func is_fragment_content(text: String) -> bool:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return false
	if trimmed.length() <= 4 and trimmed.begins_with("<"):
		return true
	return trimmed in ["<", ">", "</", "<t", "<to", "<tool"]

static func visible_response_text(content: String, parsed: Dictionary) -> String:
	var body: String = String(parsed.get("content", content)).strip_edges()
	var thinking: String = String(parsed.get("thinking", "")).strip_edges()
	if is_fragment_content(body) and not thinking.is_empty():
		return thinking
	if body.is_empty() and not thinking.is_empty():
		return thinking
	return body if not body.is_empty() else content.strip_edges()

static func parsed_for_display(parsed: Dictionary, content: String) -> Dictionary:
	var body: String = String(parsed.get("content", content)).strip_edges()
	var thinking: String = String(parsed.get("thinking", "")).strip_edges()
	if is_fragment_content(body) and not thinking.is_empty():
		return {"thinking": thinking, "content": "", "raw": parsed.get("raw", content)}
	return parsed

static func content_for_agent_context(content: String, parsed: Dictionary) -> String:
	var visible: String = visible_response_text(content, parsed)
	return visible if not visible.is_empty() else content.strip_edges()

static func agent_response_signature(content: String, parsed: Dictionary) -> String:
	# Normalize so near-identical plans (e.g. only markdown bold differs) collapse to
	# the same signature and get caught as repetition.
	var text: String = visible_response_text(content, parsed).to_lower()
	for token in EMOJI_TOKENS:
		text = text.replace(token, "")
	var regex := RegEx.new()
	regex.compile("[*`#\\s]+")
	text = regex.sub(text, " ", true)
	return text.strip_edges().substr(0, 200)

# --- completeness / narration / stall detectors ---

static func response_is_narration_only(content: String, parsed: Dictionary) -> bool:
	var visible: String = visible_response_text(content, parsed).to_lower()
	if visible.is_empty():
		return true
	# Short "I will…" plans with no real content are narration.
	# But long explanations that happen to contain "voy a" are NOT narration.
	if visible.length() > 300:
		return false
	var markers: PackedStringArray = [
		"voy a ", "let me ", "i will ", "i'll ", "empezar", "explorar", "explore",
		"primero", "first i", "esta vez", "this time", "correctamente",
	]
	for marker in markers:
		if visible.contains(marker):
			return true
	return false

static func response_is_substantial(text: String) -> bool:
	# A response with real content (>150 chars, not just plan headers).
	# Used to detect informational answers that don't need tools.
	var stripped: String = text.strip_edges()
	if stripped.length() < 150:
		return false
	var line_count: int = 0
	for line in stripped.split("\n"):
		if not line.strip_edges().is_empty():
			line_count += 1
	return line_count >= 3

static func looks_like_task_complete(text: String) -> bool:
	var lower: String = text.to_lower()
	var markers: PackedStringArray = [
		"resumen final",
		"final summary",
		"task is complete",
		"task complete",
		"tarea completada",
		"tarea complete",
		"problemas resueltos",
		"problema resuelto",
		"listo para probar",
		"esperando tu prueba",
		"esperando feedback",
		"sin errores de script",
		"sin errores de compilación",
		"compila sin errores",
		"¿necesitas ayuda",
		"need any additional",
		"need further help",
		"need additional help",
		"anything else",
		"algo más",
		"en resumen",
		"puedo ayudarte a",
		"i can help you",
		"dime qué necesitas",
		"let me know",
		"indica qué tarea",
		"indícame qué",
		"esperando la tarea",
		"waiting for",
		"¿qué quieres que haga",
	]
	for marker in markers:
		if lower.contains(marker):
			return true
	return false

static func response_has_tool_calls(text: String) -> bool:
	if text.contains("<tool_call>"):
		return true
	var regex := RegEx.new()
	regex.compile("<tool_call>\\s*\\{")
	if regex.search(text) != null:
		return true
	regex.compile("\\{\\s*\"tool\"\\s*:\\s*\"[^\"]+\"\\s*,\\s*\"params\"\\s*:")
	return regex.search(text) != null

static func tool_source_text(parsed: Dictionary, content: String, raw_text: String) -> String:
	# Parse tools from the full model payload (thinking tags may strip them from content).
	var raw: String = String(parsed.get("raw", raw_text)).strip_edges()
	if not raw.is_empty():
		return raw
	if not content.strip_edges().is_empty():
		return content
	return raw_text.strip_edges()

static func response_asks_user_instead_of_acting(text: String) -> bool:
	var lower: String = text.to_lower()
	var ask_markers: PackedStringArray = [
		"¿cuál es", "cual es el nombre", "dime el nombre", "tell me the",
		"what is the name", "what action", "input map", "project settings",
		"project → project settings", "can you tell me", "could you tell me",
		"¿cuál action", "¿cual action", "revisa en:", "check in:",
	]
	for marker in ask_markers:
		if lower.contains(marker):
			return true
	return false

static func summary_claims_scene_edits(text: String) -> bool:
	var lower: String = text.to_lower()
	var markers: PackedStringArray = [
		"añadí", "agregué", "bajé", "creé", "modifiqu", "cambié", "actualicé",
		"cilindro", "player/body", "cambios en la escena", "res://scenes/",
		"added", "lowered", "created", "updated the scene", "changes in",
	]
	for marker in markers:
		if lower.contains(marker):
			return true
	return false

# --- request-shape detectors + preserved no-op hooks ---

static func user_wants_code_only(prompt: String) -> bool:
	var lower: String = prompt.to_lower()
	var markers: PackedStringArray = [
		"dame el codigo", "dame el código", "solo el codigo", "solo el código",
		"no te pedi crear", "no me pidas crear", "no crear el script", "no lo crees",
		"yo lo hago", "para yo hacerlo", "yo lo pego", "yo lo aplico",
		"give me the code", "just the code", "don't create", "do not create",
		"don't write the file", "do not write the file", "i'll paste", "i will paste",
	]
	for marker in markers:
		if lower.contains(marker):
			return true
	return false

static func response_has_code_block(text: String) -> bool:
	return text.contains("```gdscript") or text.contains("```csharp")

static func detect_language(_text: String) -> String:
	# English-only app: language detection is a no-op hook.
	return "en"

static func language_hint_suffix() -> String:
	# English-only app: the system-prompt language directive covers replies.
	return ""