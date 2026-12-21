extends RefCounted
class_name MessageModel
## Canonical message model for JO — the single source of truth for the
## message taxonomy, content envelopes, and conversation-log handling.
##
## Roles (what produced the message):
##   user      — the operator (Jace)
##   assistant — the model's prose reply
##   agent     — an agent-identity message (badge + text)
##   tool      — a tool call / tool result (debug data, never chat prose)
##   oops      — an error / failure notice (composer strip, never chat)
##
## Content envelope (what the message carries):
##   {"type": "text",  "text": "..."}            — prose
##   {"type": "image", "uri": "...", "title": ""} — image media
##   {"type": "audio", "uri": "...", "title": ""} — audio media
##   {"type": "data",  "text": "..."}            — tool/debug payload
##
## A conversation log is an ordered array of entries:
##   {"id": "...", "role": "<role>", "content": <envelope>, "meta": {...}}
##
## This module is deliberately UI-free and I/O-free: it only classifies,
## normalises, and splits. Rendering, persistence, and network shaping live
## elsewhere and delegate the taxonomy decisions here.

const ROLE_USER := "user"
const ROLE_ASSISTANT := "assistant"
const ROLE_AGENT := "agent"
const ROLE_TOOL := "tool"
const ROLE_OOPS := "oops"

const TYPE_TEXT := "text"
const TYPE_IMAGE := "image"
const TYPE_DATA := "data"

const ALL_ROLES := [ROLE_USER, ROLE_ASSISTANT, ROLE_AGENT, ROLE_TOOL, ROLE_OOPS]
# Roles that carry chat-visible prose.
const PROSE_ROLES := [ROLE_USER, ROLE_ASSISTANT, ROLE_AGENT]
# Roles whose content is debug data (never chat prose).
const DATA_ROLES := [ROLE_TOOL, ROLE_OOPS]

static func is_valid_role(role: String) -> bool:
	return role in ALL_ROLES

static func is_prose_role(role: String) -> bool:
	return role in PROSE_ROLES

static func is_data_role(role: String) -> bool:
	return role in DATA_ROLES

# --- content envelopes -----------------------------------------------------

static func text_envelope(text: String) -> Dictionary:
	return {"type": TYPE_TEXT, "text": text}

static func image_envelope(uri: String, title: String = "") -> Dictionary:
	return {"type": TYPE_IMAGE, "uri": uri, "title": title}

static func audio_envelope(uri: String, title: String = "") -> Dictionary:
	return {"type": TYPE_AUDIO, "uri": uri, "title": title}

static func data_envelope(text: String) -> Dictionary:
	return {"type": TYPE_DATA, "text": text}

const TYPE_AUDIO := "audio"

# Extract the plain text carried by a content value (envelope or legacy
# string). Returns "" for media/data envelopes without text.
static func content_text(content: Variant) -> String:
	if content is String:
		return String(content)
	if content is Dictionary:
		return String(content.get("text", ""))
	return ""

# Classify a stored content value into its envelope type.
static func content_type(content: Variant) -> String:
	if content is String:
		return TYPE_TEXT
	if content is Dictionary:
		var t := String(content.get("type", ""))
		if not t.is_empty():
			return t
		# Legacy media envelopes carry uri but no type.
		if content.has("uri"):
			return TYPE_IMAGE
	return TYPE_TEXT

# --- log entries -----------------------------------------------------------

static func make_entry(role: String, content: Variant, seq: int) -> Dictionary:
	var entry := {
		"id": "m%d_%d" % [Time.get_ticks_msec(), seq],
		"role": role,
		"content": content,
	}
	if role == ROLE_ASSISTANT:
		entry["meta"] = {"feedback": "up"}
	return entry

# Split raw assistant/completion text into canonical log entries. Prose stays
# a single assistant entry; tool/thinking segments become role="tool" entries
# with a "data" envelope. `segmenter` is a Callable(String) -> Array of
# {"type": ..., "content": ...} segments (provided by the caller so this
# module stays free of parsing policy).
static func split_completion_entries(text: String, segmenter: Callable, seq_start: int) -> Array:
	var entries: Array = []
	var prose: PackedStringArray = []
	var seq := seq_start
	for segment in segmenter.call(text):
		if not segment is Dictionary:
			continue
		var stype: String = String(segment.get("type", "body"))
		var content: String = String(segment.get("content", ""))
		if content.is_empty():
			continue
		if stype in ["tool_results", "tool_calls", "thinking"]:
			seq += 1
			entries.append(make_entry(ROLE_TOOL, data_envelope(content), seq))
		else:
			prose.append(content)
	if not prose.is_empty():
		seq += 1
		entries.insert(0, make_entry(ROLE_ASSISTANT, text_envelope("\n\n".join(prose)), seq))
	return entries

# --- conversation payloads -------------------------------------------------

# Build a model-conversation payload ({"role","content"} pairs) from a log,
# keeping only prose roles within the recent depth window. Tool/data and
# media entries are excluded (they are not conversation turns).
static func conversation_payload(log: Array, depth: int) -> Array:
	var out: Array = []
	var recent: Array = log.duplicate(true)
	if depth > 0 and recent.size() > depth:
		recent = recent.slice(recent.size() - depth)
	for item in recent:
		if not (item is Dictionary):
			continue
		var role: String = String(item.get("role", ""))
		if not is_prose_role(role):
			continue
		var text := content_text(item.get("content", ""))
		if text.is_empty():
			continue
		out.append({"role": role, "content": text})
	return out