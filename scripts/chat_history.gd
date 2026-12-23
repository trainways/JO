extends RefCounted

# Persists chat sessions to disk.

const MAX_SESSIONS := 40
const MAX_MESSAGES := 150

var sessions: Array = []
var active_session_id: String = ""
# The skill whose conversation is active (set by the host before load_history and
# on every skill change). New sessions and the startup recall are filed under it.
var current_skill := ""
# Canonical store: one JSON file per conversation under this dir (set by the host
# via set_history_dir before load_history). Empty disables persistence.
var history_dir := ""

func set_history_dir(dir: String) -> void:
	history_dir = dir
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)

func load_history() -> void:
	sessions = []
	active_session_id = ""
	if history_dir.is_empty():
		create_session("New chat")
		return
	# Per-skill store: each subdirectory of history_dir holds one skill's
	# conversations (<history_dir>/<skill>/<id>.json). Flat legacy files are
	# deliberately not read — the store starts fresh under skills.
	var root := DirAccess.open(history_dir)
	if root == null:
		create_session("New chat")
		return
	root.list_dir_begin()
	var entry := root.get_next()
	while entry != "":
		if root.current_is_dir():
			_load_skill_sessions(history_dir.path_join(entry), entry)
		entry = root.get_next()
	root.list_dir_end()
	if sessions.is_empty():
		create_session("New chat")
	else:
		active_session_id = _pick_initial_active()

## Read one skill folder's conversation files, tagging each with its skill.
func _load_skill_sessions(skill_dir: String, skill_id: String) -> void:
	var dir := DirAccess.open(skill_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".json"):
			var session := _read_session_file(skill_dir.path_join(entry))
			if not session.is_empty():
				session["skill"] = skill_id
				_normalize_session(session)
				sessions.append(session)
		entry = dir.get_next()
	dir.list_dir_end()

## Startup active session: the current skill's most recent chat, else the newest.
func _pick_initial_active() -> String:
	var best := ""
	var best_ts := -1
	for s in sessions:
		if s is Dictionary and String(s.get("skill", "")) == current_skill \
				and not bool(s.get("archived", false)):
			var ts := int(s.get("updated_at", 0))
			if ts > best_ts:
				best_ts = ts
				best = String(s.get("id", ""))
	if not best.is_empty():
		return best
	var newest: Dictionary = sessions[0]
	for s in sessions:
		if int(s.get("updated_at", 0)) > int(newest.get("updated_at", 0)):
			newest = s
	return String(newest.get("id", ""))

func save_history() -> void:
	if history_dir.is_empty():
		return
	if not DirAccess.dir_exists_absolute(history_dir):
		DirAccess.make_dir_recursive_absolute(history_dir)
	for session in sessions:
		_write_session_file(session)

## Read one per-conversation file into a session dict. Tolerates the legacy
## shapes (top-level "messages", missing title/description/id).
func _read_session_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return {}
	var messages: Array = []
	var history: Variant = parsed.get("history")
	if history is Dictionary:
		var m: Variant = history.get("messages")
		if m is Array:
			messages = m
	elif parsed.get("messages") is Array:
		messages = parsed.get("messages")
	var id := String(parsed.get("id", ""))
	if id.is_empty():
		# Legacy files without an id: derive a stable one from the filename.
		id = "migrated_" + path.get_file().get_basename()
	return {
		"id": id,
		"skill": String(parsed.get("skill", "")),
		"title": String(parsed.get("title", "")),
		"description": String(parsed.get("description", "")),
		"messages": messages,
		"pinned": bool(parsed.get("pinned", false)),
		"archived": bool(parsed.get("archived", false)),
		"updated_at": int(parsed.get("updated_at", 0)),
	}

## Write one session as its own file: {title, description, history:{messages},
## id, pinned, archived, updated_at}.
func _write_session_file(session: Dictionary) -> bool:
	var id := String(session.get("id", ""))
	if id.is_empty():
		return false
	var skill := String(session.get("skill", ""))
	if skill.is_empty():
		skill = "general"
	var skill_dir := history_dir.path_join(skill)
	if not DirAccess.dir_exists_absolute(skill_dir):
		DirAccess.make_dir_recursive_absolute(skill_dir)
	var path := skill_dir.path_join(id + ".json")
	var data := {
		"id": id,
		"skill": skill,
		"title": String(session.get("title", "")),
		"description": String(session.get("description", "")),
		"history": {"messages": session.get("messages", [])},
		"pinned": bool(session.get("pinned", false)),
		"archived": bool(session.get("archived", false)),
		"updated_at": int(session.get("updated_at", 0)),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("JO: could not write history file " + path)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true

func _remove_session_file(session: Dictionary) -> void:
	if history_dir.is_empty():
		return
	var skill := String(session.get("skill", ""))
	var id := String(session.get("id", ""))
	if skill.is_empty() or id.is_empty():
		return
	var path := history_dir.path_join(skill).path_join(id + ".json")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

func create_session(title: String = "New chat", skill: String = "") -> String:
	var session_id: String = _make_session_id()
	var use_skill := skill if not skill.is_empty() else current_skill
	var session := {
		"id": session_id,
		"skill": use_skill,
		"title": title,
		"updated_at": Time.get_unix_time_from_system(),
		"pinned": false,
		"archived": false,
		"messages": []
	}
	sessions.insert(0, session)
	active_session_id = session_id
	_trim_sessions()
	save_history()
	return session_id

## Activate the skill's most recent non-archived conversation — the "follow on"
## recall when switching skills. Returns the id, or "" when the skill has no
## history yet (the caller then starts a fresh session).
func recall_latest_for_skill(skill_id: String) -> String:
	var best := ""
	var best_ts := -1
	for s in sessions:
		if s is Dictionary and String(s.get("skill", "")) == skill_id \
				and not bool(s.get("archived", false)):
			var ts := int(s.get("updated_at", 0))
			if ts > best_ts:
				best_ts = ts
				best = String(s.get("id", ""))
	if best.is_empty():
		return ""
	active_session_id = best
	save_history()
	return best

func replace_active_session(title: String = "New chat") -> void:
	var session: Dictionary = _find_session(active_session_id)
	if session.is_empty():
		create_session(title)
		return
	session["messages"] = []
	session["title"] = title
	session["updated_at"] = Time.get_unix_time_from_system()
	session["archived"] = false
	save_history()

func get_active_session_title() -> String:
	return get_session_title(active_session_id)

func get_session_title(session_id: String) -> String:
	var session: Dictionary = _find_session(session_id)
	if session.is_empty():
		return "Chat"
	return String(session.get("title", "Chat"))

func pin_session(session_id: String, pinned: bool) -> bool:
	var session: Dictionary = _find_session(session_id)
	if session.is_empty():
		return false
	session["pinned"] = pinned
	save_history()
	return true

func archive_session(session_id: String, archived: bool) -> bool:
	var session: Dictionary = _find_session(session_id)
	if session.is_empty():
		return false
	session["archived"] = archived
	if archived and session_id == active_session_id and not sessions.is_empty():
		for other in sessions:
			if other is Dictionary and not bool(other.get("archived", false)):
				active_session_id = String(other.get("id", ""))
				break
	save_history()
	return true

func delete_sessions(session_ids: Array) -> int:
	var id_set: Dictionary = {}
	for raw_id in session_ids:
		var session_id: String = String(raw_id).strip_edges()
		if not session_id.is_empty():
			id_set[session_id] = true
	if id_set.is_empty():
		return 0
	var removed: int = 0
	var kept: Array = []
	for session in sessions:
		if session is Dictionary:
			var session_id: String = String(session.get("id", ""))
			if id_set.has(session_id):
				removed += 1
				_remove_session_file(session)
			else:
				kept.append(session)
	if removed == 0:
		return 0
	sessions = kept
	if id_set.has(active_session_id) or _find_session(active_session_id).is_empty():
		if sessions.is_empty():
			create_session("New chat")
		else:
			active_session_id = String(sessions[0].get("id", ""))
	save_history()
	return removed

func archive_sessions(session_ids: Array, archived: bool) -> int:
	var changed: int = 0
	for raw_id in session_ids:
		if archive_session(String(raw_id), archived):
			changed += 1
	return changed

func get_session(session_id: String) -> Dictionary:
	return _find_session(session_id)

func set_active_session(session_id: String) -> bool:
	if _find_session(session_id).is_empty():
		return false
	active_session_id = session_id
	save_history()
	return true

## Store the LLM-generated title/description for the active conversation so they
## persist in ITS history file — not just the global context (the old bug: old
## conversations ended up without a title/description because these only ever
## landed in jo.json).
func set_active_session_meta(new_title: String, new_description: String) -> void:
	var session: Dictionary = _find_session(active_session_id)
	if session.is_empty():
		return
	if not new_title.is_empty():
		session["title"] = new_title
	if not new_description.is_empty():
		session["description"] = new_description
	session["updated_at"] = Time.get_unix_time_from_system()
	save_history()

func get_active_messages() -> Array:
	var session: Dictionary = _find_session(active_session_id)
	return session.get("messages", []).duplicate(true)

func add_message(role: String, content: String, is_error: bool = false, attachments: Array = [], retry_payload: Dictionary = {}) -> void:
	var session: Dictionary = _find_session(active_session_id)
	if session.is_empty():
		create_session(_title_from_message(content))
		session = _find_session(active_session_id)
	var messages: Array = session.get("messages", [])
	var entry: Dictionary = {
		"role": role,
		"content": content,
		"is_error": is_error,
		"timestamp": Time.get_unix_time_from_system(),
	}
	if is_error and retry_payload is Dictionary and not retry_payload.is_empty():
		entry["retry_payload"] = retry_payload.duplicate(true)
	if not attachments.is_empty():
		var meta: Array = []
		for item in attachments:
			if item is Dictionary:
				meta.append({
					"kind": String(item.get("kind", "")),
					"name": String(item.get("name", "")),
					"path": String(item.get("path", "")),
				})
		entry["attachments"] = meta
	messages.append(entry)
	if messages.size() > MAX_MESSAGES:
		messages = messages.slice(messages.size() - MAX_MESSAGES)
	session["messages"] = messages
	session["updated_at"] = Time.get_unix_time_from_system()
	if role == "user" and _count_user_messages(messages) <= 1:
		var current_title: String = String(session.get("title", ""))
		if current_title in ["New chat", "New chat", ""]:
			session["title"] = _title_from_message(content)
	save_history()

func remove_last_message() -> Dictionary:
	var session: Dictionary = _find_session(active_session_id)
	if session.is_empty():
		return {}
	var messages: Array = session.get("messages", [])
	if messages.is_empty():
		return {}
	var removed: Variant = messages.pop_back()
	session["messages"] = messages
	session["updated_at"] = Time.get_unix_time_from_system()
	save_history()
	if removed is Dictionary:
		return removed as Dictionary
	return {}

func _count_user_messages(messages: Array) -> int:
	var count: int = 0
	for message in messages:
		if message is Dictionary and String(message.get("role", "")) == "user":
			count += 1
	return count

func get_session_summaries(filter: String = "", include_archived: bool = false) -> Array:
	var normalized: String = filter.to_lower().strip_edges()
	var result: Array = []
	for session in sessions:
		if session is Dictionary:
			var archived: bool = bool(session.get("archived", false))
			if archived and not include_archived:
				continue
			var title: String = String(session.get("title", "Chat"))
			if not normalized.is_empty() and normalized not in title.to_lower():
				continue
			result.append({
				"id": String(session.get("id", "")),
				"skill": String(session.get("skill", "")),
				"title": title,
				"description": String(session.get("description", "")),
				"updated_at": int(session.get("updated_at", 0)),
				"message_count": int(session.get("messages", []).size()),
				"token_count": _estimate_session_tokens(session),
				"pinned": bool(session.get("pinned", false)),
				"archived": archived
			})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pinned_a: bool = bool(a.get("pinned", false))
		var pinned_b: bool = bool(b.get("pinned", false))
		if pinned_a != pinned_b:
			return pinned_a
		return int(a.get("updated_at", 0)) > int(b.get("updated_at", 0))
	)
	return result

func _estimate_session_tokens(session: Dictionary) -> int:
	# Rough token estimate: ~4 chars per token across the session's messages.
	var chars := 0
	var messages: Variant = session.get("messages", [])
	if messages is Array:
		for m in messages:
			if m is Dictionary:
				chars += String(m.get("content", "")).length()
	return int(chars / 4.0)

func get_archived_summaries(filter: String = "") -> Array:
	var normalized: String = filter.to_lower().strip_edges()
	var result: Array = []
	for session in sessions:
		if session is Dictionary and bool(session.get("archived", false)):
			var title: String = String(session.get("title", "Chat"))
			if not normalized.is_empty() and normalized not in title.to_lower():
				continue
			result.append({
				"id": String(session.get("id", "")),
				"skill": String(session.get("skill", "")),
				"title": title,
				"description": String(session.get("description", "")),
				"updated_at": int(session.get("updated_at", 0)),
				"message_count": int(session.get("messages", []).size()),
				"token_count": _estimate_session_tokens(session),
				"pinned": bool(session.get("pinned", false)),
				"archived": true
			})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("updated_at", 0)) > int(b.get("updated_at", 0))
	)
	return result

func clear_active_session() -> void:
	var session: Dictionary = _find_session(active_session_id)
	if session.is_empty():
		return
	session["messages"] = []
	session["updated_at"] = Time.get_unix_time_from_system()
	save_history()

func clear_session_messages(session_id: String) -> bool:
	var session: Dictionary = _find_session(session_id)
	if session.is_empty():
		return false
	session["messages"] = []
	session["updated_at"] = Time.get_unix_time_from_system()
	save_history()
	return true

func _normalize_session(session: Dictionary) -> void:
	if not session.has("pinned"):
		session["pinned"] = false
	if not session.has("archived"):
		session["archived"] = false
	if not session.has("skill"):
		session["skill"] = ""

func _find_session(session_id: String) -> Dictionary:
	for session in sessions:
		if session is Dictionary and String(session.get("id", "")) == session_id:
			return session
	return {}

func _make_session_id() -> String:
	return "%d_%d" % [Time.get_unix_time_from_system(), randi()]

func _title_from_message(text: String) -> String:
	var clean: String = text.strip_edges().replace("\n", " ")
	if clean.begins_with("/"):
		return clean.substr(0, mini(32, clean.length()))
	if clean.length() > 42:
		return clean.substr(0, 39) + "..."
	return clean if not clean.is_empty() else "New chat"

func _trim_sessions() -> void:
	if sessions.size() <= MAX_SESSIONS:
		return
	# Drop the oldest overflow sessions and their files.
	var overflow := sessions.slice(MAX_SESSIONS)
	for s in overflow:
		if s is Dictionary:
			_remove_session_file(s)
	sessions = sessions.slice(0, MAX_SESSIONS)
	if _find_session(active_session_id).is_empty() and not sessions.is_empty():
		active_session_id = String(sessions[0].get("id", ""))
