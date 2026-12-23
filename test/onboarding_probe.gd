extends SceneTree

## Throwaway probe: the onboarding core (SPEC §9 — probes live in test/,
## never in production scripts). Exercises the pure decisions headlessly:
## --hello argument parsing, the config-first trigger decision, the validation
## rules, dotted-path context merging, and pre-fill precedence. Also compiles
## the wizard + entry gate, builds the wizard chrome headlessly, and audits
## that every referenced ui.onboarding.* key exists in locales/en.json.

const Onboarding := preload("res://scripts/onboarding.gd")
## Compile-check only — the wizard UI is never instantiated until the tail.
const WizardCompileCheck := preload("res://scripts/onboarding_wizard.gd")

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== onboarding probe ==")
	_test_cli_parse()
	_test_trigger()
	_test_validation()
	_test_dotted_paths_and_prefill()
	_test_locale_audit()
	_test_compile_gates()
	_tail()

## Async tail — the root viewport is only "ready" once the main loop turns,
## so the headless UI construction must wait a frame before add_child fires
## the wizard's _ready synchronously.
func _tail() -> void:
	await process_frame
	var wiz := WizardCompileCheck.new()
	wiz.setup_for_onboarding({
		"ok": true, "title": "Welcome", "greetings": [],
		"fields": [{"key": "operator.name", "control": "text", "title": "Your name", "required": false}],
	})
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
	_check(Onboarding.setup_wizard_needed(false, false), "trigger: not onboarded => setup wizard")
	_check(not Onboarding.setup_wizard_needed(true, false), "trigger: onboarded, no flag => normal UX")
	_check(Onboarding.setup_wizard_needed(true, true), "trigger: --hello re-runs even when onboarded")
	_check(Onboarding.setup_wizard_needed(false, true), "trigger: --hello on a fresh home")

# --- 3. validation rules --------------------------------------------------------------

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

# --- 4. dotted paths + pre-fill precedence -----------------------------------------------

func _test_dotted_paths_and_prefill() -> void:
	var ctx := {}
	Onboarding.context_set(ctx, "operator.name", "Jace")
	Onboarding.context_set(ctx, "name", "Old")
	_check(Onboarding.context_get(ctx, "operator.name") == "Jace", "dotted set/get nests operator.name")
	_check((ctx.get("operator", {}) as Dictionary).has("name"), "intermediate dict created")
	Onboarding.context_set(ctx, "operator.name", "Zed")
	_check(Onboarding.context_get(ctx, "operator.name") == "Zed", "dotted set overwrites leaf only")

	var fields := [
		{"key": "operator.name", "control": "text", "default": ""},
		{"key": "name", "control": "text", "default": "JO"},
	]
	var full := {"operator": {"name": "Jace"}, "name": "Old"}
	var with_cli := Onboarding.prefill_values(fields, full, {"ai_name": "Nova"})
	_check(String(with_cli.get("operator.name", "")) == "Jace", "prefill: existing context wins")
	_check(String(with_cli.get("name", "")) == "Nova", "prefill: --hello name wins for the AI-name field")
	var no_cli := Onboarding.prefill_values(fields, {}, {"ai_name": ""})
	_check(String(no_cli.get("name", "")) == "JO", "prefill: schema default used when context empty")
	_check(String(no_cli.get("operator.name", "")) == "", "prefill: no default => empty")

# --- 5. locale-key audit (SPEC §8: every referenced key exists) -----------------------------------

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

# --- 6. compile gates -------------------------------------------------------------------------

func _test_compile_gates() -> void:
	_check(WizardCompileCheck != null, "onboarding_wizard.gd compiles (preloaded)")
	var ms := load("res://scripts/main_script.gd")
	_check(ms != null, "main_script.gd compiles (entry gate wired)")