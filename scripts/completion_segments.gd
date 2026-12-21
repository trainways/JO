extends RefCounted
class_name CompletionSegments
## Pure parsing of a raw model completion into typed segments.
##
## Splits assistant/completion text into an ordered list of segments:
##   {"type": "body",         "content": prose}
##   {"type": "thinking",     "content": ...}
##   {"type": "tool_calls",   "content": ...}
##   {"type": "tool_results", "title": ..., "content": ...}
##   {"type": "code",         "content": ...}
##
## This module is UI-free and localization-free: it only classifies text.
## Rendering and log-entry building (see MessageModel) consume the segments.

const TOOL_RESULT_TITLE := "Tool results"
const ThinkingTags := preload("res://scripts/thinking_tags.gd")

# --- bracket / tag helpers -------------------------------------------------

static func decode_brackets(text: String) -> String:
	return text.replace("[lb]", "[").replace("[rb]", "]")

static func normalize_thinking_tags(text: String) -> String:
	return ThinkingTags.replace_xml_thinking_tags(text)

static func is_jsonish_line(line: String) -> bool:
	var trimmed: String = decode_brackets(line.strip_edges())
	if trimmed.is_empty():
		return false
	if trimmed in ["]", "}", "{", "[", "},"]:
		return true
	if trimmed.begins_with("[") or trimmed.begins_with("{") or trimmed.begins_with("}"):
		return true
	if trimmed.contains("\"tool\"") or trimmed.contains("\"ok\""):
		return true
	return false

# --- top-level segmentation ------------------------------------------------

func split_segments(text: String) -> Array:
	var normalized: String = normalize_thinking_tags(decode_brackets(text))
	var segments: Array = []
	var thinking_regex := RegEx.new()
	thinking_regex.compile("(?s)\\[Thinking\\](.*?)\\[/Thinking\\]")
	var last_end: int = 0
	for match_result in thinking_regex.search_all(normalized):
		var before: String = normalized.substr(last_end, match_result.get_start() - last_end)
		segments.append_array(_split_tool_and_body_sections(before))
		var thinking_text: String = match_result.get_string(1).strip_edges()
		if not thinking_text.is_empty():
			segments.append({"type": "thinking", "content": thinking_text})
		last_end = match_result.get_end()
	var tail: String = normalized.substr(last_end)
	segments.append_array(_split_tool_and_body_sections(tail))
	if segments.is_empty():
		segments.append_array(_split_tool_and_body_sections(normalized.strip_edges()))
	return segments

func _split_tool_and_body_sections(text: String) -> Array:
	var segments: Array = []
	var trimmed_text: String = text.strip_edges()
	if trimmed_text.is_empty():
		return segments
	var lines: PackedStringArray = trimmed_text.split("\n")
	var body_lines: PackedStringArray = []
	var i: int = 0
	while i < lines.size():
		var line: String = lines[i]
		var trimmed: String = line.strip_edges()
		if trimmed.begins_with("### Tool results") or trimmed.begins_with("### Tool parse warning"):
			_flush_body_segment(segments, body_lines)
			body_lines.clear()
			var title: String = trimmed
			i += 1
			var tool_lines: PackedStringArray = []
			while i < lines.size() and not lines[i].strip_edges().begins_with("### "):
				tool_lines.append(lines[i])
				i += 1
			segments.append({
				"type": "tool_results",
				"title": title,
				"content": decode_brackets("\n".join(tool_lines).strip_edges())
			})
			continue
		if trimmed == "---":
			_flush_body_segment(segments, body_lines)
			body_lines.clear()
			i += 1
			var legacy_tool_lines: PackedStringArray = []
			while i < lines.size():
				var legacy_line: String = lines[i].strip_edges()
				if legacy_line.begins_with("### "):
					break
				if legacy_line.begins_with("Tool results:"):
					i += 1
					continue
				legacy_tool_lines.append(lines[i])
				i += 1
			if not legacy_tool_lines.is_empty():
				segments.append({
					"type": "tool_results",
					"title": "### Tool results",
					"content": "\n".join(legacy_tool_lines).strip_edges()
				})
			continue
		body_lines.append(line)
		i += 1
	_flush_body_segment(segments, body_lines)
	return segments

func _flush_body_segment(segments: Array, body_lines: PackedStringArray) -> void:
	var content: String = decode_brackets("\n".join(body_lines).strip_edges())
	if content.is_empty():
		return
	var json_segment: Dictionary = _try_parse_tool_results_json(content)
	if not json_segment.is_empty():
		segments.append(json_segment)
		return
	for sub in _split_embedded_tool_calls(content):
		segments.append(sub)

func _try_parse_tool_results_json(text: String) -> Dictionary:
	var trimmed: String = text.strip_edges()
	if not trimmed.begins_with("["):
		return {}
	var parsed_check: Variant = JSON.parse_string(trimmed)
	if not parsed_check is Array or parsed_check.is_empty():
		return {}
	return {
		"type": "tool_results",
		"title": TOOL_RESULT_TITLE,
		"content": trimmed,
	}

func _split_embedded_tool_calls(text: String) -> Array:
	var segments: Array = []
	var tag_regex := RegEx.new()
	tag_regex.compile("(?s)<tool_call>(.*?)</tool_call>")
	var last_end: int = 0
	for match_result in tag_regex.search_all(text):
		var before: String = text.substr(last_end, match_result.get_start() - last_end).strip_edges()
		if not before.is_empty():
			for sub in _split_body_code_blocks(before):
				segments.append(sub)
		var inner: String = match_result.get_string(1).strip_edges()
		if not inner.is_empty():
			segments.append({"type": "tool_calls", "content": inner})
		last_end = match_result.get_end()
	var tail: String = text.substr(last_end).strip_edges()
	if not tail.is_empty():
		for sub in _split_body_code_blocks(tail):
			if sub is Dictionary:
				segments.append(sub)
	if segments.is_empty() and not text.strip_edges().is_empty():
		segments.append({"type": "body", "content": text.strip_edges()})
	return segments

func _split_body_code_blocks(text: String) -> Array:
	var segments: Array = []
	var fence_regex := RegEx.new()
	fence_regex.compile("(?s)```(?:json|gdscript|tool_call)?\\s*(.*?)```")
	var last_end: int = 0
	for match_result in fence_regex.search_all(text):
		var before: String = text.substr(last_end, match_result.get_start() - last_end).strip_edges()
		if not before.is_empty():
			segments.append({"type": "body", "content": before})
		var inner: String = match_result.get_string(1).strip_edges()
		if inner.is_empty():
			last_end = match_result.get_end()
			continue
		if inner.contains("\"tool\""):
			segments.append({"type": "tool_calls", "content": inner})
		else:
			segments.append({"type": "code", "content": inner})
		last_end = match_result.get_end()
	var tail: String = text.substr(last_end).strip_edges()
	if not tail.is_empty():
		var json_segment: Dictionary = _try_parse_tool_results_json(tail)
		if not json_segment.is_empty():
			segments.append(json_segment)
		else:
			for sub in _split_inline_tool_json(tail):
				if sub is Dictionary:
					segments.append(sub)
	if segments.is_empty():
		segments.append({"type": "body", "content": text.strip_edges()})
	return segments

func _split_inline_tool_json(text: String) -> Array:
	var segments: Array = []
	var inline_regex := RegEx.new()
	inline_regex.compile("`(\\{[^`]*\"tool\"[^`]*\\})`")
	var last_end: int = 0
	for match_result in inline_regex.search_all(text):
		var before: String = text.substr(last_end, match_result.get_start() - last_end).strip_edges()
		if not before.is_empty():
			segments.append({"type": "body", "content": before})
		segments.append({"type": "tool_calls", "content": match_result.get_string(1).strip_edges()})
		last_end = match_result.get_end()
	var tail: String = text.substr(last_end).strip_edges()
	if not tail.is_empty():
		segments.append({"type": "body", "content": tail})
	if segments.is_empty():
		segments.append({"type": "body", "content": text.strip_edges()})
	return segments