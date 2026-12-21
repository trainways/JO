extends RefCounted

## Conversation building and provider-shape transforms — PURE statics.
## Extracted verbatim from ai_model_handler.gd during the decomposition
## (UI_AI.md §1). Nothing here knows about HTTP, the agent loop, or the UI:
## messages in, provider-ready arrays out.

const ComposerAttachments := preload("res://scripts/composer_attachments.gd")
const ThinkingTags := preload("res://scripts/thinking_tags.gd")
const ModelText := preload("res://scripts/model/model_text.gd")

const MAX_CONVERSATION_MESSAGES := 24

static func message_text(value: Variant) -> String:
	if value is String:
		return value
	if value is Dictionary:
		return message_text(value.get("text", ""))
	if value is Array:
		return message_plain_text({"content": value})
	if value == null:
		return ""
	return str(value)

static func build_conversation_messages(user_prompt: String, options: Dictionary) -> Array:
	var history: Array = options.get("conversation_messages", [])
	var max_messages: int = int(options.get("max_conversation_messages", MAX_CONVERSATION_MESSAGES))
	max_messages = clampi(max_messages, 2, 80)
	var slice: Array = history
	if history.size() > max_messages:
		slice = history.slice(history.size() - max_messages)
	var messages: Array = []
	for item in slice:
		if not item is Dictionary:
			continue
		var role: String = String(item.get("role", ""))
		var content: String = sanitize_message_for_context(message_text(item.get("content", "")))
		if content.is_empty():
			continue
		if role == "user":
			messages.append({"role": "user", "content": content})
		elif role == "assistant" and not bool(item.get("is_error", false)):
			messages.append({"role": "assistant", "content": content})
	# The server requires the last message to be a non-empty user turn.
	var last_ok: bool = (
		not messages.is_empty()
		and String(messages[-1].get("role", "")) == "user"
		and message_plain_text(messages[-1]).strip_edges() != ""
	)
	if not last_ok or message_plain_text(messages[-1] if messages else {}) != user_prompt:
		messages.append(make_user_message_dict(user_prompt, options))
	elif not options.get("message_attachments", []).is_empty():
		messages[-1] = make_user_message_dict(user_prompt, options)
	return messages

static func make_user_message_dict(user_prompt: String, options: Dictionary) -> Dictionary:
	var msg: Dictionary = {"role": "user", "content": user_prompt}
	var attachments: Array = options.get("message_attachments", [])
	if attachments.is_empty():
		return msg
	if bool(options.get("enable_vision", false)):
		var images: Array = ComposerAttachments.get_image_attachments(attachments)
		if not images.is_empty():
			msg["images"] = images
	return msg

static func message_plain_text(message: Dictionary) -> String:
	var content: Variant = message.get("content", "")
	if content is String:
		return content
	if content is Array:
		for part in content:
			if part is Dictionary and String(part.get("type", "")) == "text":
				return message_text(part.get("text", ""))
	return message_text(content)

static func sanitize_tool_calls_for_api(tool_calls: Array) -> Array:
	# MiniMax error 2013: index must be int64; function.arguments must be a JSON string.
	var out: Array = []
	for call in tool_calls:
		if not call is Dictionary:
			continue
		var copy: Dictionary = call.duplicate(true)
		if copy.has("index"):
			copy["index"] = int(copy["index"])
		var func_data: Variant = copy.get("function", null)
		if func_data is Dictionary:
			var fn: Dictionary = func_data.duplicate(true)
			fn["arguments"] = tool_arguments_to_json_string(fn.get("arguments", {}))
			copy["function"] = fn
		out.append(copy)
	return out

static func tool_arguments_to_json_string(args_raw: Variant) -> String:
	if args_raw is Dictionary:
		return JSON.stringify(args_raw)
	var raw: String = String(args_raw).strip_edges()
	if raw.is_empty() or raw == "null":
		return "{}"
	if raw.begins_with("{"):
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			return JSON.stringify(parsed)
	return "{}"

static func build_native_assistant_history_message(
	provider_id: String,
	api_parsed: Dictionary,
	content: String,
	parsed: Dictionary,
	native_calls: Array
) -> Dictionary:
	var visible: String = ModelText.content_for_agent_context(content, parsed)
	return {
		"role": "assistant",
		"content": visible if not visible.strip_edges().is_empty() else null,
		"tool_calls": sanitize_tool_calls_for_api(native_calls),
	}

static func transform_messages_for_provider(provider_id: String, messages: Array) -> Array:
	var out: Array = []
	for message in messages:
		if not message is Dictionary:
			continue
		var role: String = String(message.get("role", "user"))
		if role == "tool":
			var tool_call_id: String = String(message.get("tool_call_id", "")).strip_edges()
			if tool_call_id.is_empty():
				continue
			var tool_content: String = String(message.get("content", "")).strip_edges()
			if tool_content.is_empty():
				tool_content = "{}"
			out.append({
				"role": "tool",
				"tool_call_id": tool_call_id,
				"content": tool_content,
			})
			continue
		if role == "assistant" and (message.has("tool_calls") or message.has("reasoning_details")):
			var assistant_msg: Dictionary = message.duplicate(true)
			if not assistant_msg.has("content"):
				assistant_msg["content"] = null
			var raw_calls: Variant = assistant_msg.get("tool_calls", [])
			if raw_calls is Array:
				assistant_msg["tool_calls"] = sanitize_tool_calls_for_api(raw_calls)
			out.append(assistant_msg)
			continue
		var content: Variant = message.get("content", "")
		var images: Array = message.get("images", [])
		if role != "user" or images.is_empty():
			out.append({"role": role, "content": message_text(content)})
			continue
		out.append({"role": role, "content": openai_multimodal_parts(message_text(content), images)})
	return out

static func openai_multimodal_parts(text: String, images: Array) -> Array:
	var parts: Array = [{"type": "text", "text": text}]
	for item in images:
		if not item is Dictionary:
			continue
		var b64: String = String(item.get("base64", ""))
		var mime: String = String(item.get("mime", "image/png"))
		if b64.is_empty():
			continue
		parts.append({
			"type": "image_url",
			"image_url": {"url": "data:%s;base64,%s" % [mime, b64]},
		})
	return parts

static func sanitize_message_for_context(text: String) -> String:
	var cleaned: String = ThinkingTags.strip_all_thinking(text)
	var regex := RegEx.new()
	regex.compile("(?i)(?s)\\[Thinking\\].*?\\[/Thinking\\]")
	cleaned = regex.sub(cleaned, "", true)
	regex.compile("(?m)^### Step \\d+\\s*$")
	cleaned = regex.sub(cleaned, "", true)
	regex.compile("(?m)^### Tool results.*$")
	cleaned = regex.sub(cleaned, "", true)
	while "\n\n\n" in cleaned:
		cleaned = cleaned.replace("\n\n\n", "\n\n")
	return cleaned.strip_edges()