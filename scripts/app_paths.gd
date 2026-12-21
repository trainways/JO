extends RefCounted

## Single source of truth for JO's writable app-data paths.
##
## App state lives in a ".jo" home folder: the local folder (the process's
## current working directory) first, then the user's home folder. Bundled
## read-only resources (defaults/, skills/) stay under res:// and are never
## written to.
##
## Use data_root()/working_agent_path()/history_dir() instead of hardcoding
## paths in new code.

static var _dirs_ready := false
static var _migrated := false

## Explicit home override, set once at startup from --home / --name (see
## home_from_args). Empty = normal .jo discovery. main_script owns setting it,
## before anything reads a path.
static var _explicit_home := ""

static func set_explicit_home(path: String) -> void:
	_explicit_home = path.strip_edges()

## Pure parse of the home-selection tokens: --home <path> / --home=<path> and
## --name <nn> / --name=<nn> (the latter builds ~/.<nn>). Returns the chosen
## home path, or "" when neither is present. Last home token wins.
static func home_from_args(args: Array) -> String:
	var result := ""
	var i := 0
	while i < args.size():
		var a := String(args[i])
		var key := ""
		var val := ""
		if a == "--home" or a == "--name":
			key = a.substr(2)
			if i + 1 < args.size() and not String(args[i + 1]).begins_with("--"):
				val = String(args[i + 1])
				i += 1
		elif a.begins_with("--home="):
			key = "home"
			val = a.substr("--home=".length())
		elif a.begins_with("--name="):
			key = "name"
			val = a.substr("--name=".length())
		if key == "home":
			var h := val.strip_edges()
			if not h.is_empty():
				result = h
		elif key == "name":
			var nn := val.strip_edges().to_lower()
			if not nn.is_empty():
				var base := home_dir()
				if base.is_empty():
					base = current_dir()
				if not base.is_empty():
					result = base.path_join("." + nn)
		i += 1
	return result

## The process's current working directory ("" when unknown).
static func current_dir() -> String:
	var p := OS.get_environment("PWD")
	if p.is_empty():
		p = OS.get_environment("OLDPWD")
	return p

## The user's home directory ("" when unknown).
static func home_dir() -> String:
	var h := OS.get_environment("HOME")
	if h.is_empty():
		h = OS.get_environment("USERPROFILE")
	return h

## The discovered .jo home: the explicit override (--home / --name) when set,
## else <cwd>/.jo, then <home>/.jo. "" when the chosen home does not exist.
static func jo_dir() -> String:
	if not _explicit_home.is_empty():
		return _explicit_home if DirAccess.dir_exists_absolute(_explicit_home) else ""
	for base in [current_dir(), home_dir()]:
		if String(base).is_empty():
			continue
		var cand := String(base).path_join(".jo")
		if DirAccess.dir_exists_absolute(cand):
			return cand
	return ""

## Root directory for writable app data. When no .jo exists yet, one is
## created — preferring the user's home folder (safe on every launch context,
## including macOS double-click where CWD is "/"), then the local folder, then
## user://.jo as a last resort.
static func data_root() -> String:
	var dir := jo_dir()
	if dir.is_empty():
		dir = _create_fresh_home()
	if not _dirs_ready:
		_dirs_ready = true
		DirAccess.make_dir_recursive_absolute(dir.path_join("history"))
		if not _migrated:
			_migrated = true
			_migrate_from_legacy_tmp(dir)
	return dir

static func _create_fresh_home() -> String:
	if not _explicit_home.is_empty():
		DirAccess.make_dir_recursive_absolute(_explicit_home)
		if DirAccess.dir_exists_absolute(_explicit_home):
			return _explicit_home
	for base in [home_dir(), current_dir()]:
		if String(base).is_empty():
			continue
		var cand := String(base).path_join(".jo")
		DirAccess.make_dir_recursive_absolute(cand)
		if DirAccess.dir_exists_absolute(cand):
			return cand
	return "user://.jo"

static func working_agent_path() -> String:
	return data_root().path_join("jo.json")

static func history_dir() -> String:
	return data_root().path_join("history")

# One-time copy of data written by older builds that kept it under res://tmp
# (the project folder in the editor, inside the .pck in exports).
static func _migrate_from_legacy_tmp(root: String) -> void:
	var legacy_root := "res://tmp"
	var legacy_agent := legacy_root.path_join("jo.json")
	var new_agent := root.path_join("jo.json")
	if not FileAccess.file_exists(new_agent) and FileAccess.file_exists(legacy_agent):
		var bytes := FileAccess.get_file_as_bytes(legacy_agent)
		var out := FileAccess.open(new_agent, FileAccess.WRITE)
		if out != null:
			out.store_buffer(bytes)
			out.close()
	var legacy_dir := DirAccess.open(legacy_root.path_join("history"))
	if legacy_dir == null:
		return
	var legacy_history := legacy_root.path_join("history")
	var new_history := root.path_join("history")
	legacy_dir.list_dir_begin()
	var entry := legacy_dir.get_next()
	while entry != "":
		if not legacy_dir.current_is_dir():
			var dst := new_history.path_join(entry)
			if not FileAccess.file_exists(dst):
				var data := FileAccess.get_file_as_bytes(legacy_history.path_join(entry))
				var out := FileAccess.open(dst, FileAccess.WRITE)
				if out != null:
					out.store_buffer(data)
					out.close()
		entry = legacy_dir.get_next()
	legacy_dir.list_dir_end()
