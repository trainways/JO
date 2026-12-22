extends SceneTree

## Web-browser probe: URL host extraction, normalization, and the web_in_app
## gate — the only remaining filter. The domain allow/block list is gone: with
## no address bar the only destinations are the links the app itself provides,
## so a whitelist would add friction without adding safety.

const WebBrowser := preload("res://scripts/web_browser.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 8

class MockConfig extends RefCounted:
	var settings := {}
	func get_setting(key: String, default_value = null):
		return settings.get(key, default_value)

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== web browser probe ==")
	_test_url_helpers()
	_test_in_app_gate()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== web browser probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _test_url_helpers() -> void:
	var wb := WebBrowser.new()
	_check(wb._url_host("https://Example.com/path/x") == "example.com", "host extracted + lowercased")
	_check(wb._url_host("http://a.b:8080/x") == "a.b", "port stripped")
	_check(wb._url_host("https://user:pw@c.d/e") == "c.d", "userinfo stripped")
	_check(wb._url_host("https://www.example.com/x") == "example.com", "www. prefix normalised away")
	_check(wb._normalize_url("example.com") == "https://example.com", "bare host gets https")
	_check(wb._normalize_url("https://x.y") == "https://x.y", "full URL passes through")

func _test_in_app_gate() -> void:
	var wb := WebBrowser.new()
	# No config: web_in_app defaults to true, so app-provided links open in-app.
	_check(wb._allowed("https://example.com/"), "links open in-app by default")
	# web_in_app=false sends links to the OS browser instead.
	var cfg := MockConfig.new()
	cfg.settings["web_in_app"] = false
	wb.setup(null, cfg)
	_check(not wb._allowed("https://example.com/"), "web_in_app=false defers to the OS browser")