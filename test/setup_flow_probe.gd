extends SceneTree
## Headless probe for the setup-onboarding foundation: starter skill parsing,
## setup-doc building (fields + introductions metadata), i18n envelopes, and
## jo.json setup-state persistence. Run: godot --headless --path . --script res://test/setup_flow_probe.gd

const SkillsManager := preload("res://scripts/skills_manager.gd")
const Onboarding := preload("res://scripts/onboarding.gd")
const LocaleManager := preload("res://scripts/locale_manager.gd")
const AppPaths := preload("res://scripts/app_paths.gd")

var _fails := 0

func _init() -> void:
	# 1. The bundled starter setup skill parses as mode:setup with a setup list.
	var parser := SkillsManager.new()
	var f := FileAccess.open("res://defaults/skills/00_hello.md", FileAccess.READ)
	if f == null:
		_check(false, "starter skill file exists")
		_finish()
		return
	var doc: Dictionary = parser.parse_skill_document(f.get_as_text())
	f.close()
	var front: Dictionary = doc.get("front", {})
	_check(String(front.get("mode", "")) == "setup", "starter skill is mode:setup")
	var setup_list: Variant = front.get("setup", [])
	_check(setup_list is Array and setup_list.size() == 2, "setup list has 2 entries (field + chat)")
	_check(not String(doc.get("body", "")).is_empty(), "skill carries a priming body")

	# 2. load_setup_doc builds wizard fields + introductions metadata.
	var locale := LocaleManager.new()
	locale.setup(null)
	var skills := {"00_hello": {"front": front, "body": doc.get("body", "")}}
	var setup_doc: Dictionary = Onboarding.load_setup_doc(skills, locale)
	_check(bool(setup_doc.get("ok", false)), "load_setup_doc ok")
	var fields: Array = setup_doc.get("fields", [])
	_check(fields.size() == 1, "exactly one form field (the chat entry is not a field)")
	if not fields.is_empty():
		var field: Dictionary = fields[0]
		_check(String(field.get("key", "")) == "operator.name", "answer key is context-relative 'operator.name'")
		_check(String(field.get("control", "")) == "text", "control is text")
		_check(not String(field.get("title", "")).is_empty(), "title comes from the i18n envelope")
		_check(bool(field.get("required", false)), "required flag carried through")
	_check(int(setup_doc.get("chat_max_count", 0)) == 3, "chat max count is 3")
	_check(not String(setup_doc.get("prime_body", "")).is_empty(), "prime body captured")

	# 3. Envelope resolution.
	var env: Dictionary = locale.get_envelope("setup.form.context.operator.name")
	_check(not String(env.get("label", "")).is_empty(), "envelope resolves a label")
	_check(not String(env.get("comment", "")).is_empty(), "envelope resolves a comment")

	# 4. State persistence round-trips through a temp jo.json.
	var tmp := "user://setup_probe_jo.json"
	var state0: Dictionary = Onboarding.get_setup_state(tmp)
	_check(not bool(state0.get("onboarded", true)), "fresh state is not onboarded")
	var save_res: Dictionary = Onboarding.save_setup_answers({"operator.name": "Jace"}, tmp)
	_check(bool(save_res.get("ok", false)), "save_setup_answers ok")
	var state1: Dictionary = Onboarding.get_setup_state(tmp)
	_check(bool(state1.get("onboarded", false)), "onboarded after save")
	_check(bool(state1.get("introductions", true)), "introductions still pending after setup")
	var ctx: Dictionary = Onboarding._read_agent_context(tmp)
	var operator: Variant = ctx.get("operator", {})
	var op_name := ""
	if operator is Dictionary:
		op_name = String((operator as Dictionary).get("name", ""))
	_check(op_name == "Jace", "answer landed at context.operator.name")
	Onboarding.save_setup_state({"onboarded": true, "introductions": false}, tmp)
	var state2: Dictionary = Onboarding.get_setup_state(tmp)
	_check(bool(state2.get("onboarded", false)), "onboarded preserved")
	_check(not bool(state2.get("introductions", true)), "introductions flipped off")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))

	# 5. Regression: the argument-free get_setup_state() — exactly how the UI
	# launch gate calls it — must read the working agent, not hardcode "not
	# onboarded". (That bug forced every home, onboarded or not, through the
	# setup wizard.) Uses an explicit temp home so the real .jo is untouched.
	var home := "/tmp/opencode/jo-setup-state-%d" % OS.get_process_id()
	OS.execute("rm", ["-rf", home])
	DirAccess.make_dir_recursive_absolute(home)
	AppPaths.set_explicit_home(home)
	_check(AppPaths.working_agent_path() == home.path_join("jo.json"),
		"working agent path resolves under the explicit home")
	_check(not bool(Onboarding.get_setup_state().get("onboarded", false)),
		"argument-free state: a fresh home is not onboarded")
	var saved_default: Dictionary = Onboarding.save_setup_answers({"operator.name": "Jace"})
	_check(bool(saved_default.get("ok", false)), "save_setup_answers (default path) ok")
	_check(bool(Onboarding.get_setup_state().get("onboarded", false)),
		"argument-free state: onboarded after save (regression)")
	OS.execute("rm", ["-rf", home])
	_finish()

func _check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)

func _finish() -> void:
	print("== setup flow probe: %d failures ==" % _fails)
	quit(1 if _fails > 0 else 0)
