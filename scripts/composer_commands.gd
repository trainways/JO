extends RefCounted

# Parses /slash commands in the composer.

func try_parse(prompt: String) -> Dictionary:
	var trimmed: String = prompt.strip_edges()
	if not trimmed.begins_with("/"):
		return {"handled": false}
	var parts: PackedStringArray = trimmed.split(" ", false)
	var command: String = parts[0].substr(1).to_lower()
	var args: PackedStringArray = parts.slice(1) if parts.size() > 1 else PackedStringArray()
	return {
		"handled": true,
		"command": command,
		"args": args,
		"raw": trimmed
	}
