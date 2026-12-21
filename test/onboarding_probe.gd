extends SceneTree

## Throwaway probe: the onboarding core (SPEC §9 — probes live in test/,
## never in production scripts). Exercises the pure decisions headlessly:
## --hello argument parsing, the trigger decision, the hello.md document
## parse + schema normalisation, the validation rules, dotted-path context
## merging, pre-fill precedence, the merged-document build, and the save
## rider — the last one inside a SANDBOXED .jo home (HOME/PWD redirected to
## /tmp/opencode), never the real one. Also compiles the wizard + entry
## gate and audits that every referenced ui.onboarding.* key exists in
## locales/en.json.

const Onboarding := preload("res://scripts/onboarding.gd")
## Compile-check only — the wizard UI is never instantiated until the tail.
const WizardCompileCheck := preload("res://scripts/onboarding_wizard.gd")
## The generic admin-tool door (discovery + dispatch + completion seam).
const AdminToolsCheck := preload("res://scripts/admin_tools.gd")

## Unique per run — a fixed path can be polluted by an earlier crashed run
## (and DirAccess.remove_absolute silently fails on a non-empty tree), which
## would defeat the "fresh home" assertions. Process id keeps runs distinct.
var SANDBOX := "/tmp/opencode/jo-onboarding-probe-%d" % OS.get_process_id()

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== onboarding probe ==")
	_test_cli_parse()
	_test_trigger()
	_test_hello_document()
	_test_normalize_controls()
	_test_validation()
	_test_dotted_paths_and_prefill()
	_test_build_merged()
	_test_save_rider_sandboxed()
	_test_locale_audit()
	_test_compile_gates()
	_test_admin_tools_door()
	_tail()

## Async tail — the root viewport is only "ready" once the main loop turns,
## so the headless UI construction must wait a frame before add_child fires
## the wizard's _ready synchronously.
func _tail() -> void:
	await process_frame
	var wiz := WizardCompileCheck.new()
	root.add_child(wiz)
	await process_frame
	_check(wiz.get_child_count() >= 2, "wizard chrome builds headlessly (top-level children=%d)" % wiz.get_child_count())
	wiz.queue_free()
	print("== onboarding probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

## Whole-file read (FileAccess' get_as_text is an instance method here).
func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var t := f.get_as_text()
	f.close()
	return t

## Recursive delete for the sandbox (test-only helper). NOTE: this Godot
## build's DirAccess iteration HIDES dot-entries (.jo!) by default, so a
## pure-GDScript walker silently skips them and leaves stale trees behind —
## hence the OS rm -rf. Uniquely-PID'd sandbox names keep runs isolated even
## when a cleanup ever fails.
func _rm_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	OS.execute("rm", ["-rf", path])

# --- 1. --hello argument parsing ------------------------------------------------

func _test_cli_parse() -> void:
	var cases := [
		[[], false, ""],
		 [["--hello"], true, ""],
		 [["--hello", "Nova"], true, "Nova"],
		 [["--editor", "--hello", "Zed"], true, "Zed"],
		 [["--hello=Nova"], true, "Nova"],
		 [["--hello", "--editor"], true, ""],       # next arg is a flag, not a name
		 [["--help"], false, ""],                    # no false positive
		 [["--hello=", ""], true, ""],               # degenerate empty name
	]
	for c in cases:
		var args: Array = c[0]
		var req := Onboarding.parse_hello_args(args)
		_check(bool(req.get("requested", false)) == bool(c[1]), "cli requested=%s for %s" % [c[1], str(args)])
		_check(String(req.get("ai_name", "")) == String(c[2]), "cli ai_name='%s' for %s" % [c[2], str(args)])

# --- 2. trigger decision ----------------------------------------------------------

func _test_trigger() -> void:
	_check(Onboarding.onboard_needed(false, true), "trigger: no .jo home => onboarding")
	_check(not Onboarding.onboard_needed(false, false), "trigger: .jo home exists => normal UX")
	_check(Onboarding.onboard_needed(true, false), "trigger: --hello re-runs even when onboarded")
	_check(Onboarding.onboard_needed(true, true), "trigger: --hello on fresh machine")

# --- 3. the real hello.md document ------------------------------------------------

func _test_hello_document() -> void:
	var doc := Onboarding.load_hello_doc()
	_check(bool(doc.get("ok", false)), "hello.md loads (%s)" % str(doc.get("error", "")))
	if not bool(doc.get("ok", false)):
		return
	_check(String(doc.get("title", "")) == "Hello", "hello.md title is Hello")
	var fields: Array = doc.get("fields", [])
	_check(fields.size() == 2, "schema has exactly 2 questions (got %d)" % fields.size())
	if fields.size() >= 2:
		var f0: Dictionary = fields[0]
		_check(String(f0.get("key", "")) == "operator.name", "question 1 key is operator.name")
		_check(String(f0.get("control", "")) == "text", "question 1 control is text")
		_check(bool(f0.get("required", false)), "question 1 is required")
		_check(int(f0.get("min_length", 0)) == 2 and int(f0.get("max_length", 0)) == 40, "question 1 bounds 2..40")
		var f1: Dictionary = fields[1]
		_check(String(f1.get("key", "")) == "name", "question 2 key is name")
		_check(String(f1.get("default", "")) == "JO", "question 2 defaults to JO")
	var greetings: Array = doc.get("greetings", [])
	_check(not greetings.is_empty(), "hello.md carries greetings frontmatter")
	if not greetings.is_empty():
		var g0: Dictionary = greetings[0]
		var content: Variant = g0.get("content", {})
		_check(String(g0.get("role", "")) == "user" and content is Dictionary and not String((content as Dictionary).get("text", "")).is_empty(), "greetings[0] is a user message with text")

# --- 4. control vocabulary normalisation -------------------------------------------

func _test_normalize_controls() -> void:
	var raw := [
		{"key": "a.text", "control": "text", "required": "true", "minLength": "3", "maxLength": "10"},
		{"key": "a.number", "control": "number", "minimum": "2", "maximum": "8"},
		{"key": "a.long", "control": "long_text"},
		{"key": "a.choice", "control": "choice", "options": ["red", "green"]},
		{"key": "a.toggle", "control": "toggle"},
		{"key": "", "control": "text"},                 # keyless junk skipped
		{"key": "a.unknown", "control": "wobbly"},      # unknown control => text
	]
	var fields := Onboarding.normalize_fields(raw)
	_check(fields.size() == 6, "normalize keeps 6 valid fields (got %d)" % fields.size())
	if fields.size() == 6:
		_check(bool(fields[0].get("required", false)) and int(fields[0].get("min_length", 0)) == 3, "string 'true'/int coerced on text field")
		_check(float(fields[1].get("minimum", 0.0)) == 2.0 and bool(fields[1].get("has_bounds", false)), "number bounds parsed")
		_check(String(fields[3].get("control", "")) == "choice" and (fields[3].get("options", []) as Array).size() == 2, "choice options kept")
		_check(String(fields[5].get("control", "")) == "text", "unknown control falls back to text")

# --- 5. validation rules --------------------------------------------------------------

func _test_validation() -> void:
	var text_field := {"control": "text", "required": true, "min_length": 2, "max_length": 5}
	_check(String(Onboarding.validate_field(text_field, "").get("error_key", "")) == "ui.onboarding.required", "empty required => required warning")
	_check(String(Onboarding.validate_field(text_field, "J").get("error_key", "")) == "ui.onboarding.too_short", "1 char => too_short warning")
	_check(String(Onboarding.validate_field(text_field, "ABCDEF").get("error_key", "")) == "ui.onboarding.too_long", "6 chars => too_long warning")
	var ok := Onboarding.validate_field(text_field, "  Ab  ")
	_check(bool(ok.get("ok", false)) and String(ok.get("value", "")) == "Ab", "valid text trimmed and accepted")
	var optional := {"control": "text", "required": false}
	_check(bool(Onboarding.validate_field(optional, "").get("ok", false)), "optional empty passes")

	var num := {"control": "number", "required": true, "has_bounds": true, "minimum": 2.0, "maximum": 8.0}
	_check(String(Onboarding.validate_field(num, "").get("error_key", "")) == "ui.onboarding.required", "empty number => required")
	_check(String(Onboarding.validate_field(num, "abc").get("error_key", "")) == "ui.onboarding.not_a_number", "garbage number => not_a_number")
	var oor := Onboarding.validate_field(num, 1.0)
	_check(String(oor.get("error_key", "")) == "ui.onboarding.out_of_range" and (oor.get("error_args", []) as Array) == ["2", "8"], "below range => out_of_range with bounds")
	var on := Onboarding.validate_field(num, 5.0)
	_check(bool(on.get("ok", false)) and int(on.get("value", -1)) == 5, "in-range number accepted as int")

	var choice := {"control": "choice", "required": true, "options": ["red", "green"]}
	_check(String(Onboarding.validate_field(choice, "").get("error_key", "")) == "ui.onboarding.required", "empty choice => required")
	_check(String(Onboarding.validate_field(choice, "blue").get("error_key", "")) == "ui.onboarding.invalid_choice", "off-menu choice => invalid_choice")
	_check(bool(Onboarding.validate_field(choice, "green").get("ok", false)), "listed choice accepted")

	var toggle := {"control": "toggle"}
	_check(bool(Onboarding.validate_field(toggle, "true").get("ok", false)) and bool(Onboarding.validate_field(toggle, false).get("value", true) == false), "toggle accepts bool-ish both ways")

# --- 6. dotted paths + pre-fill precedence -----------------------------------------------

func _test_dotted_paths_and_prefill() -> void:
	var ctx := {}
	Onboarding.context_set(ctx, "operator.name", "Jace")
	Onboarding.context_set(ctx, "name", "Old")
	_check(Onboarding.context_get(ctx, "operator.name") == "Jace", "dotted set/get nests operator.name")
	_check((ctx.get("operator", {}) as Dictionary).has("name"), "intermediate dict created")
	Onboarding.context_set(ctx, "operator.name", "Zed")
	_check(Onboarding.context_get(ctx, "operator.name") == "Zed", "dotted set overwrites leaf only")

	var doc := Onboarding.load_hello_doc()
	var fields: Array = doc.get("fields", [])
	var full := {"operator": {"name": "Jace"}, "name": "Old"}
	var with_cli := Onboarding.prefill_values(fields, full, {"ai_name": "Nova"})
	_check(String(with_cli.get("operator.name", "")) == "Jace", "prefill: existing context wins")
	_check(String(with_cli.get("name", "")) == "Nova", "prefill: --hello name wins for the AI-name field")
	var no_cli := Onboarding.prefill_values(fields, {}, {"ai_name": ""})
	_check(String(no_cli.get("name", "")) == "JO", "prefill: schema default used when context empty")
	_check(String(no_cli.get("operator.name", "")) == "", "prefill: no default => empty")

# --- 7. merged document build (pure) -------------------------------------------------------

func _test_build_merged() -> void:
	var greetings := [{"role": "user", "content": {"text": "greet ${context.operator.name}"}}]
	var bundled := {"settings": {"active_skill": "xmas"}, "prompt": {"messages": []}}
	var user := {"settings": {"active_skill": "theirs"}}
	var form := {"operator.name": "Jace", "name": "Nova"}
	var merged := Onboarding.build_merged_document(bundled, user, form, greetings)
	_check(String((merged.get("context", {}) as Dictionary).get("name", "")) == "Nova", "merge: form name lands top-level")
	_check(String(((merged.get("context", {}) as Dictionary).get("operator", {}) as Dictionary).get("name", "")) == "Jace", "merge: operator.name nests")
	_check(String((merged.get("settings", {}) as Dictionary).get("active_skill", "")) == "theirs", "merge: user config beats bundled defaults")
	_check(not bundled.has("context") and String((bundled.get("settings", {}) as Dictionary).get("active_skill", "")) == "xmas", "merge: inputs never mutated (pure)")
	_check((merged.get("prompt", {}) as Dictionary).get("messages", []) == greetings, "merge: greetings prime prompt.messages when empty")
	var user_with_base := {"prompt": {"messages": [{"role": "user", "content": {"text": "mine"}}]}}
	var merged2 := Onboarding.build_merged_document(bundled, user_with_base, form, greetings)
	var msgs2: Array = (merged2.get("prompt", {}) as Dictionary).get("messages", [])
	_check(msgs2.size() == 1 and String(((msgs2[0] as Dictionary).get("content", {}) as Dictionary).get("text", "")) == "mine", "merge: existing base messages never stomped")

# --- 8. save rider — sandboxed, NEVER the real .jo --------------------------------------------

func _test_save_rider_sandboxed() -> void:
	_rm_tree(SANDBOX)
	var err := DirAccess.make_dir_recursive_absolute(SANDBOX)
	_check(err == OK, "sandbox created (%s)" % SANDBOX)
	if err != OK:
		return
	OS.set_environment("HOME", SANDBOX)
	OS.set_environment("PWD", SANDBOX)
	# A brand-new unique home: nothing has ever created .jo inside it.
	_check(Onboarding.jo_home_missing(), "fresh sandbox => no .jo home yet")

	var greetings := [{"role": "user", "content": {"text": "greet ${context.name}"}}]
	var res := Onboarding.save_results({"operator.name": "Jace", "name": "Nova"}, greetings)
	_check(bool(res.get("ok", false)), "save_results ok (%s)" % str(res.get("error", "")))
	if not bool(res.get("ok", false)):
		return
	var defaults_path := SANDBOX + "/.jo/default.json"
	var agent_path := SANDBOX + "/.jo/jo.json"
	_check(FileAccess.file_exists(defaults_path), "default.json written into the .jo home")
	_check(FileAccess.file_exists(agent_path), "jo.json working agent seeded")
	var dd: Variant = JSON.parse_string(_read_text(defaults_path))
	_check(dd is Dictionary, "default.json parses")
	if dd is Dictionary:
		var dctx: Dictionary = dd.get("context", {})
		_check(String(dctx.get("name", "")) == "Nova", "saved context.name = Nova")
		_check(String(((dctx.get("operator", {}) as Dictionary)).get("name", "")) == "Jace", "saved context.operator.name = Jace (nested)")
		_check((dd.get("prompt", {}) as Dictionary).get("messages", []) == greetings, "saved prompt.messages primed from hello greetings")
	var agent: Variant = JSON.parse_string(_read_text(agent_path))
	_check(agent is Dictionary and String((agent as Dictionary).get("id", "")) == "urn:jo", "agent seeded with id urn:jo")
	_check(agent is Dictionary and (agent as Dictionary).has("history") and ((agent as Dictionary).get("history", []) as Array) != null, "agent history initialised")

	# Second pass: seed a sentinel into history, re-save — nothing may be lost.
	var af := FileAccess.open(agent_path, FileAccess.READ)
	var agent2: Dictionary = JSON.parse_string(af.get_as_text())
	af.close()
	var hist: Array = agent2.get("history", [])
	hist.append({"role": "user", "content": "sentinel", "is_error": false})
	agent2["history"] = hist
	var wf := FileAccess.open(agent_path, FileAccess.WRITE)
	wf.store_string(JSON.stringify(agent2, "\t"))
	wf.close()
	var res2 := Onboarding.save_results({"name": "Zed"}, greetings)
	_check(bool(res2.get("ok", false)), "re-save ok (%s)" % str(res2.get("error", "")))
	var agent3: Variant = JSON.parse_string(_read_text(agent_path))
	if agent3 is Dictionary:
		var hist3: Array = agent3.get("history", [])
		var has_sentinel := false
		for h in hist3:
			if h is Dictionary and String(h.get("content", "")) == "sentinel":
				has_sentinel = true
		_check(has_sentinel, "re-save preserves existing history")
		_check(String(((agent3 as Dictionary).get("context", {}) as Dictionary).get("name", "")) == "Zed", "re-save updates the answered field")
		_check(String((((agent3 as Dictionary).get("context", {}) as Dictionary).get("operator", {}) as Dictionary).get("name", "")) == "Jace", "re-save keeps untouched context fields")
	_rm_tree(SANDBOX)
	OS.set_environment("HOME", "/home/me")
	OS.set_environment("PWD", "/media/me/developer/jace-trainways/AI")

# --- 9. locale-key audit (SPEC §8: every referenced key exists) -----------------------------------

func _test_locale_audit() -> void:
	var lf := FileAccess.open("res://locales/en.json", FileAccess.READ)
	_check(lf != null, "locales/en.json readable")
	if lf == null:
		return
	var locale: Variant = JSON.parse_string(lf.get_as_text())
	lf.close()
	_check(locale is Dictionary, "locales/en.json parses")
	if not (locale is Dictionary):
		return
	var re := RegEx.new()
	re.compile("\"ui\\.onboarding\\.[a-z_]+\"")
	var referenced := {}
	for path in ["res://scripts/onboarding.gd", "res://scripts/onboarding_wizard.gd"]:
		var sf := FileAccess.open(path, FileAccess.READ)
		if sf == null:
			_check(false, "source readable: %s" % path)
			continue
		for m in re.search_all(sf.get_as_text()):
			referenced[m.get_string(0).trim_prefix("\"").trim_suffix("\"")] = true
		sf.close()
	_check(not referenced.is_empty(), "probe found ui.onboarding.* references in sources")
	for key in referenced.keys():
		_check(locale.has(key), "locale key exists: %s" % key)

# --- 10. compile gates -------------------------------------------------------------------------

func _test_compile_gates() -> void:
	_check(WizardCompileCheck != null, "onboarding_wizard.gd compiles (preloaded)")
	_check(AdminToolsCheck != null, "admin_tools.gd compiles (preloaded)")
	var ms := load("res://scripts/main_script.gd")
	_check(ms != null, "main_script.gd compiles (entry gate wired)")

# --- 12. the generic admin-tool door ------------------------------------------------------

func _test_admin_tools_door() -> void:
	var ids: Array = AdminToolsCheck.tool_ids()
	_check(ids.has("hello"), "hello is a registered tool id (dir listing is the registry)")
	var all_docs_exist := true
	for id in ids:
		if not FileAccess.file_exists(AdminToolsCheck.doc_path(String(id))):
			all_docs_exist = false
	_check(all_docs_exist, "every registered id resolves to its doc file")
	_check(bool(Onboarding.load_doc(AdminToolsCheck.doc_path("hello")).get("ok", false)), "generic loader reads a doc by path")
	var cases := [
		[[], {}],
		[["--hello"], {"hello": ""}],
		[["--hello", "Nova"], {"hello": "Nova"}],
		[["--hello=Nova"], {"hello": "Nova"}],
		[["--editor", "--hello", "Zed"], {"hello": "Zed"}],
		[["--doctor"], {}],                              # no such tool file => ignored
		[["--hell", "o"], {}],                           # no partial matches
		[["--hello", "A", "--hello", "B"], {"hello": "B"}],  # repeated token: last wins
	]
	for c in cases:
		var got := AdminToolsCheck.parse_tool_requests(c[0])
		_check(got == c[1], "door parse %s -> %s (got %s)" % [str(c[0]), str(c[1]), str(got)])