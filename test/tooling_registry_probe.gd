extends SceneTree

## Throwaway probe: the tooling riders (TOOLING.md phase 2). Exercises the
## registry (discovery order, wholesale filename override, cross-kind id
## uniqueness, per-file isolation, edit-without-restart acceptance, absent-dir
## tolerance, scan-time handler resolvability) and the handler rider
## (reference parsing, co-located resolution precedence, traversal refusal,
## the invocation contract trap) against a PID-sandboxed /tmp home — the
## real .jo is never touched. Result-conformance validation lives in
## tooling_schema and is covered here too.

const ToolingRegistry := preload("res://scripts/tooling/tooling_registry.gd")
const ToolingHandlers := preload("res://scripts/tooling/tooling_handlers.gd")
const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")

const FIXTURE_HANDLERS := "res://test/fixtures/tooling/handlers"
const RES_A := "res://test/fixtures/tooling/res_a"
const RES_B := "res://test/fixtures/tooling/res_b"

var SANDBOX := "/tmp/opencode/jo-tooling-probe-%d" % OS.get_process_id()

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== tooling registry probe ==")
	_write_scratch(SANDBOX)
	_test_bundled_clean()
	_test_edit_without_restart()
	_test_wholesale_override()
	_test_duplicate_ids()
	_test_sibling_isolation()
	_test_handler_reference_parsing()
	_test_resolution_precedence()
	_test_invocation_traps()
	_test_result_validation()
	OS.execute("rm", ["-rf", SANDBOX])
	print("== tooling registry probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _write_file(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert(f != null)
	f.store_string(text)
	f.close()

func _write_scratch(root: String) -> void:
	DirAccess.make_dir_recursive_absolute(root)

func _scratch_doc(id: String, title: String, handler: String = "scratch_run.gd#on_call") -> String:
	return """---
kind: tool
id: %s
title: %s
description: Scratch document written by the registry probe
handler: %s
inputSchema: []
outputSchema: []
---

Scratch body.
""" % [id, title, handler]

const SCRATCH_HANDLER := "extends RefCounted\n\nfunc on_call(_args: Dictionary, _ctx: Dictionary) -> Dictionary:\n\treturn {\"ok\": true}\n"

func _fresh_registry(user_dir: String) -> RefCounted:
	var reg: RefCounted = ToolingRegistry.new()
	reg.user_dir = user_dir
	return reg

# ------------------------------------------------------------- registry

func _test_bundled_clean() -> void:
	# The bundled tools tree ships empty until tools land; point the registry
	# at a scratch fixture to exercise bundled registration without leaning on
	# a shipped tool.
	var dir := SANDBOX.path_join("bundled_fixture")
	_write_file(dir.path_join("fixture.md"), _scratch_doc("fixture_tool", "Fixture"))
	_write_file(dir.path_join("scratch_run.gd"), SCRATCH_HANDLER)
	var reg := _fresh_registry(SANDBOX.path_join("nonexistent"))
	reg.bundled_dir = dir
	reg.refresh([])
	_check(reg.faults.is_empty(), "bundled fixture scans fault-free (%s)" % str(reg.faults))
	_check(reg.docs.has("fixture_tool"), "bundled fixture registered")
	if reg.docs.has("fixture_tool"):
		_check(str(reg.docs["fixture_tool"].source) == "bundled", "fixture sourced bundled")
	_check(reg.last_scan.loaded >= 1, "scan summary counts loaded docs")
	# The real bundled tree is empty until tools ship — an absent/empty dir is
	# not a fault (only a present-but-unopenable tree is loud).
	var real := _fresh_registry(SANDBOX.path_join("nonexistent"))
	real.refresh([])
	_check(real.faults.is_empty(), "empty bundled tools dir is not a fault (%s)" % str(real.faults))

func _test_edit_without_restart() -> void:
	var dir := SANDBOX.path_join("edit")
	var doc_path := dir.path_join("scratch.md")
	_write_file(doc_path, _scratch_doc("scratch_tool", "One"))
	_write_file(dir.path_join("scratch_run.gd"), SCRATCH_HANDLER)
	var reg := _fresh_registry(dir)
	reg.refresh([])
	_check(reg.docs.has("scratch_tool"), "sandbox tool discovered")
	_check(str(reg.docs.get("scratch_tool", {}).get("doc", {}).get("title", "")) == "One", "first read sees One")
	_write_file(doc_path, _scratch_doc("scratch_tool", "Two"))
	reg.refresh([])
	_check(str(reg.docs.get("scratch_tool", {}).get("doc", {}).get("title", "")) == "Two",
		"markdown edit lands on the next refresh — no restart (phase 2 acceptance)")

func _test_wholesale_override() -> void:
	# A bundled fixture + a user file of the SAME filename: the user file wins
	# wholesale (the bundled predecessor's claim is released), and the user
	# document may lean on the bundled handler tree.
	var bundled := SANDBOX.path_join("override_bundled")
	_write_file(bundled.path_join("widget.md"), _scratch_doc("widget_v1", "Widget One"))
	_write_file(bundled.path_join("scratch_run.gd"), SCRATCH_HANDLER)
	var user_dir := SANDBOX.path_join("override_user")
	_write_file(user_dir.path_join("widget.md"), _scratch_doc("widget_v2", "Widget Two"))
	var reg := _fresh_registry(user_dir)
	reg.bundled_dir = bundled
	reg.refresh([])
	_check(not reg.docs.has("widget_v1"), "bundled widget yielded to the same-named user file")
	_check(reg.docs.has("widget_v2"), "user replacement registered")
	_check(str(reg.docs.get("widget_v2", {}).get("source", "")) == "user", "replacement sourced user")
	_check(reg.faults.is_empty(), "override resolves its handler cleanly (%s)" % str(reg.faults))

func _test_duplicate_ids() -> void:
	var dir := SANDBOX.path_join("dupes")
	_write_file(dir.path_join("a.md"), _scratch_doc("dupe_tool", "First"))
	_write_file(dir.path_join("b.md"), _scratch_doc("dupe_tool", "Second"))
	_write_file(dir.path_join("scratch_run.gd"), SCRATCH_HANDLER)
	var reg := _fresh_registry(dir)
	reg.refresh([])
	var dupes := 0
	for fault in reg.faults:
		if str(fault.code) == "duplicate_id":
			dupes += 1
	_check(dupes == 1, "cross-file id collision named exactly once (%d)" % dupes)
	_check(reg.docs.has("dupe_tool"), "first claimant kept, latecomer skipped")
	# Skill-namespace collision gets its own single-file stage: exactly one
	# named clash, nothing registered.
	var sdir := SANDBOX.path_join("dupes_skill")
	_write_file(sdir.path_join("solo.md"), _scratch_doc("solo_tool", "Solo"))
	_write_file(sdir.path_join("scratch_run.gd"), SCRATCH_HANDLER)
	var sreg := _fresh_registry(sdir)
	sreg.refresh(["solo_tool"])
	var skill_clash := 0
	for fault in sreg.faults:
		if str(fault.code) == "duplicate_id" and "skill" in str(fault.detail):
			skill_clash += 1
	_check(skill_clash == 1, "skill id collision named exactly once (%d)" % skill_clash)
	_check(not sreg.docs.has("solo_tool"), "tool yields its id to the claimed skill")

func _test_sibling_isolation() -> void:
	var dir := SANDBOX.path_join("isolation")
	_write_file(dir.path_join("good.md"), _scratch_doc("lonely_good", "Good"))
	_write_file(dir.path_join("bad.md"), "---\nkind: tool\nid: broken_never\n")
	_write_file(dir.path_join("scratch_run.gd"), SCRATCH_HANDLER)
	var reg := _fresh_registry(dir)
	reg.refresh([])
	_check(reg.docs.has("lonely_good"), "sound sibling loads despite the neighbour's failure")
	var named_broken := false
	for fault in reg.faults:
		if str(fault.file).ends_with("bad.md") and not str(fault.code).is_empty():
			named_broken = true
	_check(named_broken, "broken document's faults carry their file")

# ------------------------------------------------------------- handlers

func _test_handler_reference_parsing() -> void:
	var H := ToolingHandlers
	var good := H.parse_ref("tool_handlers/a_run.gd#on_call")
	_check(good.get("path") == "tool_handlers/a_run.gd" and good.get("func") == "on_call", "ref parses into path+func")
	for bad in ["", "nohash", "#onlyfunc", "pathonly.gd#"]:
		_check(H.parse_ref(bad).is_empty(), "malformed ref rejected: '%s'" % bad)

func _test_resolution_precedence() -> void:
	var H := ToolingHandlers
	# Co-location leads: doc_dir res_a wins over res_b when listed first.
	var runner: RefCounted = H.new()
	var via_a: Dictionary = runner.invoke({"handler": "mark.gd#on_call", "doc_dir": RES_A}, {}, {"tool": {}}, [])
	var via_b: Dictionary = runner.invoke({"handler": "mark.gd#on_call", "doc_dir": RES_B}, {}, {"tool": {}}, [])
	_check(bool(via_a.get("ok", false)) and via_a.get("result", {}).get("where") == "a", "co-located root A resolves first")
	_check(bool(via_b.get("ok", false)) and via_b.get("result", {}).get("where") == "b", "co-located root B resolves when it leads")
	# Traversal is refused outright.
	var evil: Dictionary = runner.invoke({"handler": "../handlers/good_echo.gd#on_call", "doc_dir": RES_A}, {}, {"tool": {}})
	_check(not bool(evil.get("ok", true)) and str(evil.get("fault", {}).get("code", "")) == "handler_unresolved", "traversal refs refused")
	# Missing everywhere.
	var missing: Dictionary = runner.invoke({"handler": "nowhere.gd#on_call", "doc_dir": RES_A}, {}, {"tool": {}})
	_check(str(missing.get("fault", {}).get("code", "")) == "handler_unresolved", "missing script named unresolved")

func _test_invocation_traps() -> void:
	var runner: RefCounted = ToolingHandlers.new()
	var echoed: Dictionary = runner.invoke(
		{"handler": "good_echo.gd#on_call", "doc_dir": FIXTURE_HANDLERS},
		{"msg": "hi"}, {"tool": {"id": "echo_test"}})
	_check(bool(echoed.get("ok", false)), "sound handler invoked")
	_check(echoed.get("result", {}).get("echo") == "hi", "arguments arrived intact")
	_check(echoed.get("result", {}).get("seen_tool") == "echo_test", "context bag carries the calling record")

	var boom: Dictionary = runner.invoke({"handler": "boom.gd#on_call", "doc_dir": FIXTURE_HANDLERS}, {}, {"tool": {}})
	_check(not bool(boom.get("ok", true)) and str(boom.get("fault", {}).get("code", "")) == "handler_failed",
		"aborted handler (untyped return → null) trapped as handler_failed")
	var fizzle: Dictionary = runner.invoke({"handler": "quiet_fizzle.gd#on_call", "doc_dir": FIXTURE_HANDLERS}, {}, {"tool": {}})
	_check(bool(fizzle.get("ok", false)) and (fizzle.get("result", {}) as Dictionary).is_empty(),
		"aborted handler (typed return) surfaces as the engine's empty default — outputSchema is the backstop")
	var wrong: Dictionary = runner.invoke({"handler": "wrong_return.gd#on_call", "doc_dir": FIXTURE_HANDLERS}, {}, {"tool": {}})
	_check(str(wrong.get("fault", {}).get("code", "")) == "handler_failed", "non-Dictionary return trapped")
	var nofunc: Dictionary = runner.invoke({"handler": "good_echo.gd#nope", "doc_dir": FIXTURE_HANDLERS}, {}, {"tool": {}})
	_check(str(nofunc.get("fault", {}).get("code", "")) == "handler_unresolved", "missing function named unresolved")
	var broken: Dictionary = runner.invoke({"handler": "broken_parse.gd#on_call", "doc_dir": FIXTURE_HANDLERS}, {}, {"tool": {}})
	_check(str(broken.get("fault", {}).get("code", "")) == "handler_unresolved" and "load" in str(broken.get("fault", {}).get("detail", "")),
		"parse-broken script named as a load failure")

# ------------------------------------------------------- result conformance

func _test_result_validation() -> void:
	var S := ToolingSchema
	var entries := [
		{"key": "summary", "format": "text"},
		{"key": "temperature_c", "format": "number"},
		{"key": "link", "format": "url"},
		{"key": "payload", "format": "json"},
	]
	var good := {"summary": "sunny", "temperature_c": "21.5", "link": "https://example.com", "payload": "{\"a\": 1}", "extra": "tolerated"}
	_check(S.validate_result(good, entries).is_empty(), "conforming result passes (extras tolerated)")
	var missing := {"summary": "sunny"}
	var viol := S.validate_result(missing, entries)
	_check(viol.size() == 3 and viol[0].rule == "missing_key", "absent declared keys named")
	var bad_num := {"summary": "s", "temperature_c": "warm", "link": "u", "payload": "{}"}
	_check(S.validate_result(bad_num, entries).size() == 1, "non-numeric number field named")
	var bad_json := {"summary": "s", "temperature_c": 1, "link": "u", "payload": "not json{"}
	_check(S.validate_result(bad_json, entries).size() == 1, "unparseable json field named")
	var bad_url := {"summary": "s", "temperature_c": 1, "temperature_ok": 0, "link": 42, "payload": "{}"}
	_check(S.validate_result(bad_url, entries).size() == 1, "non-string url field named")
	_check(S.validate_result("not even a dictionary", entries).size() == 1, "non-Dictionary result named")