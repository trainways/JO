extends RefCounted

## Onboarding core — the setup document builder, its validation, and the
## context/save rider for the config-first onboarding flow.
##
## Pure decisions (argument parsing, validation, dotted-path context merging,
## document building) are static functions the probe exercises headlessly;
## filesystem work is thin and isolated in save_setup_answers(). The modal UI
## lives in onboarding_wizard.gd; the launch gate is ai_interface.gd's
## onboarding section.
##
## Trigger: the launch gate runs the setup wizard whenever the home is not
## onboarded (context.setup) — config-first, one flow for fresh and existing
## homes. --hello (optionally carrying an AI name: --hello Nova / --hello=Nova)
## re-runs the same wizard on an established home.

const AppPaths := preload("res://scripts/app_paths.gd")

## Bundled defaults — re-read at completion time (they may have changed, so
## everything stays config-driven).
const BUNDLED_DEFAULTS_PATH := "res://defaults/default.json"

## Minimal config shim so the wizard can resolve its palette through the
## theme manager before the real config manager exists (first run). Exposes
## exactly what ThemeManager reads: a "config" dictionary + get_setting().
class BundledDefaultsConfig extends RefCounted:
	var config := {}

	func _init(doc: Dictionary) -> void:
		config = doc

	func get_setting(key: String, default_value = null):
		if config.has("settings") and config.settings.has(key):
			return config.settings[key]
		return default_value

## --- command line -----------------------------------------------------------

## Parse --hello / --hello=Name / --hello Name out of an argument list.
## Returns {"requested": bool, "ai_name": String}. Pure.
static func parse_hello_args(args: Array) -> Dictionary:
	var out := {"requested": false, "ai_name": ""}
	var i := 0
	while i < args.size():
		var a := String(args[i])
		if a == "--hello":
			out["requested"] = true
			if i + 1 < args.size():
				var nxt := String(args[i + 1])
				if not nxt.begins_with("--"):
					out["ai_name"] = nxt
					i += 1
		elif a.begins_with("--hello="):
			out["requested"] = true
			out["ai_name"] = a.substr("--hello=".length())
		i += 1
	return out

## Thin rider — the real process arguments (engine args plus user args).
static func hello_request() -> Dictionary:
	var args: Array = []
	args.append_array(OS.get_cmdline_args())
	args.append_array(OS.get_cmdline_user_args())
	return parse_hello_args(args)

## --- trigger ----------------------------------------------------------------

## Pure decision: the setup wizard runs when the home is not yet onboarded
## (context.setup), or when --hello explicitly asks for a re-run on an
## established home. Config-first — one flow, no home-existence trigger.
static func setup_wizard_needed(onboarded: bool, hello_requested: bool) -> bool:
	return not onboarded or hello_requested

## --- bundled content seeding ------------------------------------------------

const _MUSIC_README := "Music for JO lives here.\nAdd .mp3 / .ogg files (or folders of them) and JO's jukebox will find them.\n"
const _PICTURES_README := "Pictures for JO live here.\nAdd images (or folders of images) and JO's gallery will find them.\n"

## Make a fresh install arrive ready: seed the packaged starter skills into the
## home and make sure the Music / Pictures / history folders exist (with a small
## README so they're never silently empty). Media itself is NOT packaged — the
## family library stays out of the repo and release; proper distro media will be
## produced separately. Idempotent: only missing files are written, existing
## user files always win. Runs at startup (before skills load), so homes
## onboarded before this existed are repaired too.
static func seed_bundled_content(home: String, config_mgr = null) -> void:
	if home.is_empty() or not DirAccess.dir_exists_absolute(home):
		return
	var skills_dest := home.path_join("skills")
	var music_dest := home.path_join("Music")
	var pics_dest := home.path_join("Pictures")
	var hist_dest := home.path_join("history")
	if config_mgr != null:
		skills_dest = config_mgr.get_skills_path()
		var folders: Variant = config_mgr.get_setting("folders", {})
		if folders is Dictionary:
			music_dest = config_mgr.resolve_folder(String(folders.get("audio", "./Music")))
			pics_dest = config_mgr.resolve_folder(String(folders.get("image", "./Pictures")))
			hist_dest = config_mgr.resolve_folder(String(folders.get("history", "./history")))
	# The starter skills live under defaults/ — a scannable, exportable res://
	# location (dot-directories like .jo are never packaged by the exporter).
	_seed_copy_dir("res://defaults/skills", skills_dest)
	_seed_folder_with_readme(music_dest, _MUSIC_README)
	_seed_folder_with_readme(pics_dest, _PICTURES_README)
	DirAccess.make_dir_recursive_absolute(hist_dest)

## Create a folder + drop a README into it (only when the README is missing),
## so the folder is never silently empty.
static func _seed_folder_with_readme(dest: String, readme: String) -> void:
	DirAccess.make_dir_recursive_absolute(dest)
	var readme_path := dest.path_join("README.md")
	if FileAccess.file_exists(readme_path):
		return
	var f := FileAccess.open(readme_path, FileAccess.WRITE)
	if f != null:
		f.store_string(readme)
		f.close()

## Recursively copy every file from a res:// folder into a destination that
## may live on disk. Only missing files are written; folders are created as
## needed. Returns the number of files copied.
static func _seed_copy_dir(src_dir: String, dest_dir: String) -> int:
	var src := DirAccess.open(src_dir)
	if src == null:
		return 0
	DirAccess.make_dir_recursive_absolute(dest_dir)
	var copied := 0
	if src.list_dir_begin() != OK:
		return 0
	var entry := src.get_next()
	while entry != "":
		var src_path := src_dir.path_join(entry)
		var dest_path := dest_dir.path_join(entry)
		if src.current_is_dir():
			copied += _seed_copy_dir(src_path, dest_path)
		elif not FileAccess.file_exists(dest_path):
			var in_f := FileAccess.open(src_path, FileAccess.READ)
			var out_f := FileAccess.open(dest_path, FileAccess.WRITE)
			if in_f != null and out_f != null:
				out_f.store_buffer(in_f.get_buffer(in_f.get_length()))
				copied += 1
			if in_f != null:
				in_f.close()
			if out_f != null:
				out_f.close()
		entry = src.get_next()
	src.list_dir_end()
	return copied

## Coercion helpers — the mini-YAML parser yields strings for everything.
static func _as_bool(v: Variant) -> bool:
	if v is bool:
		return v
	if v is float or v is int:
		return v != 0
	var s := str(v).strip_edges().to_lower()
	return s in ["true", "1", "yes", "on"]

static func _as_int(v: Variant) -> int:
	if v is int:
		return v
	if v is float:
		return int(v)
	return str(v).strip_edges().to_int()

static func _as_float(v: Variant) -> float:
	if v is float:
		return v
	if v is int:
		return float(v)
	return str(v).strip_edges().to_float()

## --- context paths ----------------------------------------------------------

## Read a dotted path out of a context dictionary (null when absent).
## "operator.name" reads context.operator.name — the nesting is the schema.
static func context_get(ctx: Dictionary, dotted: String) -> Variant:
	var cursor: Variant = ctx
	for part in dotted.split("."):
		if not (cursor is Dictionary):
			return null
		cursor = (cursor as Dictionary).get(part, null)
		if cursor == null:
			return null
	return cursor

## Write a value at a dotted path, creating intermediate dictionaries.
static func context_set(ctx: Dictionary, dotted: String, value: Variant) -> void:
	var parts := dotted.split(".")
	var cursor := ctx
	for i in range(parts.size() - 1):
		var part := String(parts[i])
		var nxt: Variant = cursor.get(part, null)
		if not (nxt is Dictionary):
			nxt = {}
			cursor[part] = nxt
		cursor = nxt
	if parts.size() > 0:
		cursor[String(parts[parts.size() - 1])] = value

## The working agent's context as it exists right now — read-only, and it
## NEVER creates the .jo home (that would defeat the first-run trigger).
## {} when there is no agent yet.
static func existing_context() -> Dictionary:
	var dir := AppPaths.jo_dir()
	if dir.is_empty():
		return {}
	var path := dir.path_join("jo.json")
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return {}
	var ctx: Variant = parsed.get("context", {})
	return ctx if ctx is Dictionary else {}

## --- setup onboarding (mode: setup skills) -----------------------------------

## Build the setup wizard document from the loaded skills: every skill marked
## `mode: setup` contributes its `setup:` list, lexically ordered by skill id.
## Form entries (type: text/number/…) become wizard fields — the answer key is
## the i18n path minus its `setup.form.` / leading `context.` prefix (so
## `setup.form.context.operator.name` writes `context.operator.name`), with the
## label/comment taken from the i18n envelope. A `type: chat` entry is not a
## field: it marks the introductions phase (maxMessageCount), and the skill's
## markdown body primes that conversation. Returns {ok, error, title, fields,
## greetings} plus the introductions metadata; {ok:false} when no setup skill
## defines a setup list.
static func load_setup_doc(skills: Dictionary, locale: RefCounted = null) -> Dictionary:
	var ids: Array = skills.keys()
	ids.sort()
	var fields: Array = []
	var chat_max := 0
	var prime_body := ""
	var prime_front: Dictionary = {}
	for id in ids:
		var skill: Variant = skills.get(id, {})
		if not (skill is Dictionary):
			continue
		var front: Variant = skill.get("front", {})
		if not (front is Dictionary):
			continue
		if String(front.get("mode", "")) != "setup":
			continue
		if prime_body.is_empty():
			prime_body = String(skill.get("body", ""))
			prime_front = front
		var entries: Variant = front.get("setup", [])
		if not (entries is Array):
			continue
		for entry in entries:
			if not (entry is Dictionary):
				continue
			var e: Dictionary = entry
			var etype := String(e.get("type", "")).strip_edges().to_lower()
			if etype == "chat":
				chat_max = maxi(chat_max, _as_int(e.get("maxMessageCount", 0)))
				continue
			var i18n_key := String(e.get("i18n", ""))
			var key := _setup_answer_key(i18n_key)
			if key.is_empty():
				continue
			var label := i18n_key
			var comment := ""
			var icon := ""
			if locale != null:
				var env: Dictionary = locale.get_envelope(i18n_key)
				label = String(env.get("label", i18n_key))
				comment = String(env.get("comment", ""))
				icon = String(env.get("icon", ""))
			var control := etype if etype in ["text", "number", "long_text", "choice", "toggle"] else "text"
			fields.append({
				"key": key,
				"control": control,
				"title": label,
				"description": comment,
				"icon": icon,
				"required": _as_bool(e.get("required", false)),
				"min_length": _as_int(e.get("minLength", 0)),
				"max_length": _as_int(e.get("maxLength", 0)),
				"minimum": _as_float(e.get("minimum", 0.0)),
				"maximum": _as_float(e.get("maximum", 0.0)),
				"has_bounds": e.has("minimum") or e.has("maximum"),
				"options": _string_array(e.get("options", [])),
				"default": e.get("default", ""),
			})
	if fields.is_empty() and chat_max <= 0:
		return {"ok": false, "error": "no mode:setup skill defines a setup list", "title": "", "fields": [], "greetings": []}
	return {
		"ok": true,
		"error": "",
		"title": "Welcome",
		"fields": fields,
		"greetings": [],
		"chat_max_count": chat_max,
		"prime_body": prime_body,
		"prime_front": prime_front,
	}

## `setup.form.context.operator.name` -> `operator.name` (the context-relative
## answer path). Strips the `setup.form.` prefix and a leading `context.`.
static func _setup_answer_key(i18n_key: String) -> String:
	var k := i18n_key.strip_edges()
	if not k.begins_with("setup.form."):
		return ""
	k = k.substr("setup.form.".length())
	if k.begins_with("context."):
		k = k.substr("context.".length())
	return k

static func _string_array(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item in raw:
			out.append(String(item))
	return out

## The setup onboarding state stored at context.setup in jo.json. `introductions`
## defaults to true — a freshly-onboarded home still owes the chat-only phase.
static func get_setup_state(agent_path: String = "") -> Dictionary:
	var path := agent_path if not agent_path.is_empty() else AppPaths.working_agent_path()
	var ctx := _read_agent_context(path)
	var setup: Variant = ctx.get("setup", {})
	if not (setup is Dictionary):
		setup = {}
	return {
		"onboarded": bool(setup.get("onboarded", false)),
		"introductions": bool(setup.get("introductions", true)),
	}

## Merge setup answers into the agent context at their dotted keys, mark the
## home onboarded, and persist jo.json (everything else preserved).
static func save_setup_answers(answers: Dictionary, agent_path: String = "") -> Dictionary:
	var path := agent_path if not agent_path.is_empty() else AppPaths.working_agent_path()
	if path.is_empty():
		return {"ok": false, "error": "no .jo home yet"}
	var doc := _read_agent_doc(path)
	var ctx: Variant = doc.get("context", {})
	if not (ctx is Dictionary):
		ctx = {}
	doc["context"] = ctx
	for key in answers.keys():
		context_set(ctx, String(key), answers[key])
	var setup: Variant = ctx.get("setup", {})
	if not (setup is Dictionary):
		setup = {}
	setup["onboarded"] = true
	ctx["setup"] = setup
	return _write_agent_doc(doc, path)

## Persist the setup state (context.setup) into jo.json, preserving everything
## else — used to flip `introductions` off once the chat-only phase is done.
static func save_setup_state(state: Dictionary, agent_path: String = "") -> Dictionary:
	var path := agent_path if not agent_path.is_empty() else AppPaths.working_agent_path()
	if path.is_empty():
		return {"ok": false, "error": "no .jo home yet"}
	var doc := _read_agent_doc(path)
	var ctx: Variant = doc.get("context", {})
	if not (ctx is Dictionary):
		ctx = {}
	doc["context"] = ctx
	ctx["setup"] = state
	return _write_agent_doc(doc, path)

static func _read_agent_doc(agent_path: String) -> Dictionary:
	if agent_path.is_empty() or not FileAccess.file_exists(agent_path):
		return {}
	var f := FileAccess.open(agent_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

static func _read_agent_context(agent_path: String) -> Dictionary:
	var doc := _read_agent_doc(agent_path)
	var ctx: Variant = doc.get("context", {})
	return ctx if ctx is Dictionary else {}

static func _write_agent_doc(doc: Dictionary, agent_path: String) -> Dictionary:
	var out := FileAccess.open(agent_path, FileAccess.WRITE)
	if out == null:
		return {"ok": false, "error": "cannot write %s" % agent_path}
	out.store_string(JSON.stringify(doc, "\t"))
	out.close()
	return {"ok": true, "error": ""}

## Pre-fill values per field key: the existing working-agent context wins,
## then the schema default; an explicit --hello <name> wins for the AI-name
## field (key "name"). Returns {field_key: String}.
static func prefill_values(fields: Array, ctx: Dictionary, req: Dictionary) -> Dictionary:
	var out := {}
	var cli_name := String(req.get("ai_name", ""))
	for item in fields:
		var field: Dictionary = item
		var key := String(field.get("key", ""))
		var value := context_get(ctx, key)
		var text := ""
		if value != null:
			text = str(value)
		if text.strip_edges().is_empty():
			text = str(field.get("default", ""))
		if key == "name" and not cli_name.is_empty():
			text = cli_name
		out[key] = text
	return out

## --- validation -------------------------------------------------------------

static func _ok(value: Variant) -> Dictionary:
	return {"ok": true, "error_key": "", "error_args": [], "value": value}

static func _err(key: String, args: Array = []) -> Dictionary:
	return {"ok": false, "error_key": key, "error_args": args, "value": null}

static func _fmt_num(n: float) -> String:
	return str(int(n)) if fmod(n, 1.0) == 0.0 else str(n)

## Validate one raw answer against its field descriptor. Returns
## {"ok", "error_key", "error_args", "value"} — the UI turns error_key/args
## into a helpful warning (i18n at the display boundary, SPEC §4).
static func validate_field(field: Dictionary, raw: Variant) -> Dictionary:
	var control := String(field.get("control", "text"))
	var required := bool(field.get("required", false))
	match control:
		"number":
			return _validate_number(field, raw, required)
		"choice":
			return _validate_choice(field, raw, required)
		"toggle":
			return _ok(_as_bool(raw))
		_:
			return _validate_text(field, raw, required)

static func _validate_text(field: Dictionary, raw: Variant, required: bool) -> Dictionary:
	var s := str(raw).strip_edges()
	if s.is_empty():
		return _err("ui.onboarding.required") if required else _ok("")
	var min_l := int(field.get("min_length", 0))
	var max_l := int(field.get("max_length", 0))
	if min_l > 0 and s.length() < min_l:
		return _err("ui.onboarding.too_short", [min_l])
	if max_l > 0 and s.length() > max_l:
		return _err("ui.onboarding.too_long", [max_l])
	return _ok(s)

static var _NUM_RE: RegEx = null

static func _NUMERIC_RE() -> RegEx:
	if _NUM_RE == null:
		_NUM_RE = RegEx.new()
		# NOTE: the pattern avoids a literal decimal point construct that the
		# compiler would misread; built from escapes.
		_NUM_RE.compile("^[-+]?([0-9]+([.][0-9]*)?|[.][0-9]+)$")
	return _NUM_RE

static func _validate_number(field: Dictionary, raw: Variant, required: bool) -> Dictionary:
	var s := str(raw).strip_edges()
	if s.is_empty():
		return _err("ui.onboarding.required") if required else _ok(null)
	if not (_NUMERIC_RE().search(s) != null):
		return _err("ui.onboarding.not_a_number")
	var n := s.to_float()
	if bool(field.get("has_bounds", false)):
		var lo := float(field.get("minimum", 0.0))
		var hi := float(field.get("maximum", 0.0))
		if n < lo or n > hi:
			return _err("ui.onboarding.out_of_range", [_fmt_num(lo), _fmt_num(hi)])
	return _ok(int(n) if fmod(n, 1.0) == 0.0 else n)

static func _validate_choice(field: Dictionary, raw: Variant, required: bool) -> Dictionary:
	var s := str(raw).strip_edges()
	var options: Array = field.get("options", [])
	if s.is_empty():
		return _err("ui.onboarding.required") if required else _ok("")
	if options.is_empty() or not options.has(s):
		return _err("ui.onboarding.invalid_choice")
	return _ok(s)

## --- bundled defaults & palette ---------------------------------------------

## The bundled defaults document, re-read fresh ({ } when unreadable — the
## caller fails loud on that, L8).
static func bundled_defaults() -> Dictionary:
	if not FileAccess.file_exists(BUNDLED_DEFAULTS_PATH):
		return {}
	var f := FileAccess.open(BUNDLED_DEFAULTS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

## Palette source for the wizard: the bundled defaults behind the theme
## manager's expected surface (works before the real config manager exists).
static func palette_source() -> RefCounted:
	return BundledDefaultsConfig.new(bundled_defaults())