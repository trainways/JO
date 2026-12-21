extends RefCounted

## Pure derivation (TOOLING.md §2.2): the active skill's own frontmatter media
## become affordance capabilities — the system describing what it already owns.
##
## Only lists that exist and are non-empty contribute. Ids are deterministic
## "<media>:<index>" (image:0, audio:1, bookmark:2 …); the colon namespace is
## reserved by the identity law, so no authored tool or skill can ever claim
## one. Malformed entries are named, never silently swallowed — callers surface
## the faults to the Tools pane (L8).
##
## Descriptions are model-facing prompt text (English by R2); the UI shows the
## entry's own title, which is skill-authored data.

const MAX_TITLE_FALLBACK_INDEX := 99

static func derive(skill_id: String, front: Dictionary) -> Array:
	return derive_with_faults(skill_id, front).get("caps", [])

## Returns {"caps": Array, "faults": [{code, detail}]}.
static func derive_with_faults(skill_id: String, front: Dictionary) -> Dictionary:
	var caps: Array = []
	var faults: Array = []
	caps.append_array(_derive_list(front, "images", "image", "view_image", "uri", skill_id, caps, faults, "Picture"))
	caps.append_array(_derive_list(front, "audio", "audio", "play_audio", "uri", skill_id, caps, faults, "Track"))
	caps.append_array(_derive_list(front, "bookmarks", "bookmark", "open_bookmark", "url", skill_id, caps, faults, "Bookmark"))
	return {"caps": caps, "faults": faults}

static func _derive_list(
	front: Dictionary, list_key: String, media: String, action: String,
	target_field: String, skill_id: String, caps: Array, faults: Array,
	fallback_noun: String
) -> Array:
	var out: Array = []
	var raw: Variant = front.get(list_key, null)
	if raw == null:
		return out
	if not (raw is Array):
		faults.append({"code": "invalid_affordance_list", "detail": "'%s' must be a list" % list_key})
		return out
	var n := 0
	for entry_v in raw:
		if not (entry_v is Dictionary):
			faults.append({"code": "invalid_affordance_entry", "detail": "%s[%d] is not a block" % [list_key, n]})
			n += 1
			continue
		var entry: Dictionary = entry_v
		var target := str(entry.get(target_field, "")).strip_edges()
		if target.is_empty():
			faults.append({
				"code": "invalid_affordance_entry",
				"detail": "%s[%d] has no '%s'" % [list_key, n, target_field],
			})
			n += 1
			continue
		var title := str(entry.get("title", "")).strip_edges()
		if title.is_empty():
			title = "%s %d" % [fallback_noun, n + 1]
		out.append({
			"kind": "affordance",
			"id": "%s:%d" % [media, n],
			"title": title,
			"description": _template(media) % title,
			"input": [],
			"output": [],
			"audience": "user",
			"payload": {
				"skill_id": skill_id,
				"action": action,
				"target": target,
				"title": title,
			},
		})
		n += 1
	return out

static func _template(media: String) -> String:
	match media:
		"image":
			return "Shows the picture \"%s\" full-size in the gallery lightbox"
		"audio":
			return "Plays \"%s\" in the jukebox"
		_:
			return "Opens the bookmarked page \"%s\""