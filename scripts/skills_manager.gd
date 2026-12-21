extends RefCounted

# Loads markdown skills for system prompts.

var skills: Dictionary = {}
var active_skill_id: String = ""

func load_skills(skills_path: String, active_skill: String = "") -> void:
	skills.clear()
	_load_skills_from_dir(skills_path)
	_load_skills_from_dir(_local_skills_path(skills_path))
	
	if active_skill.is_empty() and not skills.is_empty():
		active_skill_id = skills.keys()[0]
	elif skills.has(active_skill):
		active_skill_id = active_skill
	elif not skills.is_empty():
		active_skill_id = skills.keys()[0]
	else:
		active_skill_id = ""

func get_skills_path_from_config(config_manager: RefCounted) -> String:
	if config_manager:
		return String(config_manager.get_setting("skills_path", "res://skills"))
	return "res://skills"

func is_skill_installed(skills_path: String, skill_id: String) -> bool:
	return FileAccess.file_exists("%s/%s.md" % [skills_path, skill_id])

func get_installed_skill_ids(skills_path: String) -> Array:
	var ids: Array = []
	var dir := DirAccess.open(skills_path)
	if dir == null:
		return ids
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".md"):
			ids.append(entry.get_basename())
		entry = dir.get_next()
	dir.list_dir_end()
	ids.sort()
	return ids

func install_skill_file(skills_path: String, skill_id: String, content: String, make_active: bool = false) -> bool:
	var safe_id: String = _sanitize_skill_id(skill_id)
	if safe_id.is_empty() or content.strip_edges().is_empty():
		return false
	_ensure_skills_dir(skills_path)
	var target_path: String = "%s/%s.md" % [skills_path, safe_id]
	var file := FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		push_warning("JO: could not write skill to %s" % target_path)
		return false
	file.store_string(content)
	file.close()
	var doc := parse_skill_document(content)
	skills[safe_id] = {
		"id": safe_id,
		"name": _humanize_skill_name(safe_id),
		"content": content,
		"front": doc["front"],
		"body": doc["body"]
	}
	if make_active or active_skill_id.is_empty():
		active_skill_id = safe_id
	return true

func _sanitize_skill_id(raw_id: String) -> String:
	var clean: String = raw_id.strip_edges().to_lower()
	clean = clean.replace(" ", "-").replace("/", "-")
	var regex := RegEx.new()
	regex.compile("[^a-z0-9_-]")
	clean = regex.sub(clean, "-", true)
	while "--" in clean:
		clean = clean.replace("--", "-")
	return clean.trim_prefix("-").trim_suffix("-")

func _local_skills_path(skills_path: String) -> String:
	return "%s/local" % skills_path.trim_suffix("/")

func _load_skills_from_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".md"):
			var skill_id := entry.get_basename()
			var file := FileAccess.open("%s/%s" % [dir_path, entry], FileAccess.READ)
			if file != null:
				var content := file.get_as_text()
				file.close()
				var doc := parse_skill_document(content)
				skills[skill_id] = {
					"id": skill_id,
					"name": _humanize_skill_name(skill_id),
					"content": content,
					"front": doc["front"],
					"body": doc["body"]
				}
		entry = dir.get_next()
	dir.list_dir_end()

func _list_skill_ids_in_dir(dir_path: String) -> Array:
	var ids: Array = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ids
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".md"):
			ids.append(entry.get_basename())
		entry = dir.get_next()
	dir.list_dir_end()
	return ids

func _ensure_skills_dir(skills_path: String) -> void:
	if DirAccess.dir_exists_absolute(skills_path):
		return
	DirAccess.make_dir_recursive_absolute(skills_path)

func get_skill_ids() -> Array:
	return skills.keys()

func get_skill_label(skill_id: String) -> String:
	if skills.has(skill_id):
		# Frontmatter "title" wins over the humanised id when present.
		var front: Variant = skills[skill_id].get("front", {})
		if front is Dictionary:
			var title := String(front.get("title", ""))
			if not title.is_empty():
				return title
		return String(skills[skill_id].name)
	return skill_id

func set_active_skill(skill_id: String) -> void:
	if skills.has(skill_id):
		active_skill_id = skill_id

func get_active_skill_content() -> String:
	if active_skill_id.is_empty() or not skills.has(active_skill_id):
		return ""
	return String(skills[active_skill_id].body)

func get_active_skill_front() -> Dictionary:
	if active_skill_id.is_empty() or not skills.has(active_skill_id):
		return {}
	var front: Variant = skills[active_skill_id].get("front", {})
	return front if front is Dictionary else {}

# Split a skill document into frontmatter (YAML-ish between --- fences) and
# markdown body. Returns {"front": Dictionary, "body": String}.
func parse_skill_document(content: String) -> Dictionary:
	var text := String(content).replace("\r\n", "\n")
	var front := {}
	var body := text
	if text.begins_with("---\n"):
		var end := text.find("\n---", 4)
		if end != -1:
			front = _parse_frontmatter(text.substr(4, end - 4))
			body = text.substr(end + 4).strip_edges(true, false)
	return {"front": front, "body": body}

func _parse_frontmatter(fm: String) -> Dictionary:
	var lines := fm.split("\n")
	var parsed := _parse_block(lines, 0)
	return parsed if parsed is Dictionary else {}

# Recursive YAML-ish block parser: returns Dictionary, Array or String.
# Supports "key: value", nested "key:" blocks (dict or list) and "- " list
# items whose values may themselves be nested blocks.
func _parse_block(lines: Array, base_indent: int) -> Variant:
	var first := ""
	for line in lines:
		if not String(line).strip_edges().is_empty():
			first = String(line).strip_edges()
			break
	if first.begins_with("- "):
		return _parse_list_block(lines, base_indent)
	return _parse_dict_block(lines, base_indent)

func _parse_list_block(lines: Array, base_indent: int) -> Array:
	var out: Array = []
	var i := 0
	while i < lines.size():
		var line := String(lines[i])
		var t := line.strip_edges()
		var ind := _indent_of(line)
		if t.is_empty():
			i += 1
			continue
		if not (t.begins_with("- ") and ind == base_indent):
			i += 1
			continue
		var item_text := t.substr(2).strip_edges()
		if ":" in item_text:
			# Continuation lines deeper than the marker belong to this item.
			var body_lines: Array = _collect_sub_block(lines, i + 1, base_indent)
			var body_indent := _first_indent(body_lines) if body_lines.size() > 0 else base_indent + 2
			var kv := item_text.split(":", false)
			var key := String(kv[0]).strip_edges()
			var val := _unquote(String(kv[1]).strip_edges()) if kv.size() > 1 else ""
			var synthetic := " ".repeat(body_indent) + key + (": " + val if not val.is_empty() else ":")
			out.append(_parse_dict_block([synthetic] + body_lines, body_indent))
		else:
			out.append(_unquote(item_text))
		i += 1
	return out

func _parse_dict_block(lines: Array, base_indent: int) -> Dictionary:
	var out := {}
	var i := 0
	while i < lines.size():
		var line := String(lines[i])
		var t := line.strip_edges()
		if t.is_empty() or t.begins_with("#"):
			i += 1
			continue
		var ind := _indent_of(line)
		if ind != base_indent or ":" not in t:
			i += 1
			continue
		var kv := t.split(":", false)
		var key := String(kv[0]).strip_edges()
		var val := _unquote(String(kv[1]).strip_edges()) if kv.size() > 1 else ""
		if val.is_empty():
			var sub := _collect_sub_block(lines, i + 1, base_indent)
			out[key] = _parse_block(sub, _first_indent(sub)) if sub.size() > 0 else ""
			# Skip the consumed sub-block lines.
			i += 1
			while i < lines.size() and _collect_consumed(lines, i, base_indent):
				i += 1
			continue
		out[key] = val
		i += 1
	return out

# Lines strictly deeper than `parent_indent` starting at `start` (blank lines
# inside the block are kept for the parser to skip).
func _collect_sub_block(lines: Array, start: int, parent_indent: int) -> Array:
	var out: Array = []
	var j := start
	while j < lines.size():
		var sl := String(lines[j])
		if sl.strip_edges().is_empty():
			out.append(sl)
			j += 1
			continue
		if _indent_of(sl) <= parent_indent:
			break
		out.append(sl)
		j += 1
	return out

func _collect_consumed(lines: Array, i: int, parent_indent: int) -> bool:
	var sl := String(lines[i])
	if sl.strip_edges().is_empty():
		return false
	return _indent_of(sl) > parent_indent

func _indent_of(line: String) -> int:
	return line.length() - line.lstrip(" ").length()

func _first_indent(lines: Array) -> int:
	for line in lines:
		if not String(line).strip_edges().is_empty():
			return _indent_of(String(line))
	return 0

func _unquote(s: String) -> String:
	var t := s.strip_edges()
	if t.begins_with("\"") and t.ends_with("\"") and t.length() >= 2:
		return t.substr(1, t.length() - 2)
	if t.begins_with("'") and t.ends_with("'") and t.length() >= 2:
		return t.substr(1, t.length() - 2)
	return t

func get_skill_content(skill_id: String) -> String:
	if not skills.has(skill_id):
		return ""
	return String(skills[skill_id].body)

func get_skills_catalog_prompt() -> String:
	if skills.is_empty():
		return ""
	var lines: PackedStringArray = [
		"## Installed skills",
		"Use `/skill <id>` or the Skills dropdown to activate one.",
		"When a skill is active, follow its instructions strictly."
	]
	for skill_id in skills.keys():
		var preview: String = _get_skill_preview(skill_id)
		var active_marker: String = " (active)" if skill_id == active_skill_id else ""
		lines.append("- %s%s: %s" % [skill_id, active_marker, preview])
	return "\n".join(lines)

func get_skill_preview(skill_id: String) -> String:
	return _get_skill_preview(skill_id)

func _get_skill_preview(skill_id: String) -> String:
	if not skills.has(skill_id):
		return ""
	var content: String = String(skills[skill_id].body)
	for line in content.split("\n"):
		var trimmed: String = line.strip_edges()
		if trimmed.is_empty() or trimmed.begins_with("#"):
			continue
		if trimmed.length() > 100:
			return trimmed.substr(0, 97) + "..."
		return trimmed
	return String(skills[skill_id].name)

func _humanize_skill_name(skill_id: String) -> String:
	return skill_id.replace("_", " ").capitalize()
