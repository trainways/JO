extends RefCounted

## Admin-tool door — every markdown file under defaults/tools/ is an operator
## operation invocable from the command line as --<basename>:
##
##   jo --hello          # onboarding wizard (also the first-run gate)
##   jo --hello Nova     # optional hint token (--hello=Nova works too)
##   jo --<other-tool>   # any future defaults/tools/<name>.md
##
## Discovery is data-driven (the directory listing IS the registry); tokens
## matching no tool are ignored silently — the engine shares the `--`
## namespace, so a mistyped operation can't be told apart from an engine
## flag. hello additionally doubles as the first-run trigger: main_script
## queues it whenever the .jo home is missing, asked or not. Completion is a
## named seam (complete()); v1 routes every schema-driven tool through the
## onboarding merge — when a tool needs different persistence, branch there
## on tool_id.

const Onboarding := preload("res://scripts/onboarding.gd")

## Bundled, read-only tool documents (never copied into the .jo home).
const TOOLS_DIR := "res://defaults/tools"

## --- discovery ----------------------------------------------------------------

## Every tool id available in the bundled tools directory (sorted .md bases).
static func tool_ids() -> Array:
	var ids: Array = []
	var dir := DirAccess.open(TOOLS_DIR)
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

static func doc_path(tool_id: String) -> String:
	return TOOLS_DIR.path_join(tool_id + ".md")

## --- requests -------------------------------------------------------------------

## Pure parse of --<id> / --<id>=hint / --<id> hint tokens against the known
## tool ids. Returns {tool_id: hint}; unknown --tokens are ignored (engine
## namespace); repeated tokens: last wins. Pure for probing.
static func parse_tool_requests(args: Array) -> Dictionary:
	var ids := tool_ids()
	var out := {}
	var i := 0
	while i < args.size():
		var a := String(args[i])
		if not a.begins_with("--"):
			i += 1
			continue
		var hit := ""
		var hint := ""
		for id in ids:
			var prefix := "--" + String(id)
			if a == prefix:
				hit = String(id)
				if i + 1 < args.size():
					var nxt := String(args[i + 1])
					if not nxt.begins_with("--"):
						hint = nxt
						i += 1
				break
			elif a.begins_with(prefix + "="):
				hit = String(id)
				hint = a.substr(prefix.length() + 1)
				break
		if not hit.is_empty():
			out[hit] = hint
		i += 1
	return out

## Thin rider — the real process arguments (engine args plus user args).
static func startup_requests() -> Dictionary:
	var args: Array = []
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	return parse_tool_requests(args)

## --- completion seam ------------------------------------------------------------

## Where a finished tool's answers land. v1: every schema-driven tool uses
## the onboarding merge (context answers + greeting priming into the .jo
## home). A tool needing different persistence branches here on tool_id.
static func complete(tool_id: String, form: Dictionary, greetings: Array) -> Dictionary:
	return Onboarding.save_results(form, greetings)