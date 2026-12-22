extends SceneTree

## Web-browser whitelist probe: URL host extraction, normalization, and the
## allow/block + session-whitelist decision logic (pure, no tree needed).

const WebBrowser := preload("res://scripts/web_browser.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 13

class MockConfig extends RefCounted:
	var settings := {}
	func get_setting(key: String, default_value = null):
		return settings.get(key, default_value)

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== web browser whitelist probe ==")
	_test_url_helpers()
	_test_whitelist()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== web browser whitelist probe: %d checks, %d failures ==" % [_checks, _failures])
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

func _test_whitelist() -> void:
	var wb := WebBrowser.new()
	# No config, empty whitelist: nothing is viewable yet.
	_check(not wb._allowed("https://example.com/"), "empty whitelist blocks everything")
	# An app-provided open whitelists the domain.
	wb._whitelist_hosts[wb._url_host("https://example.com/")] = true
	_check(wb._allowed("https://example.com/any/path"), "whitelisted domain viewable")
	_check(not wb._allowed("https://other.com/"), "non-whitelisted domain blocked")
	# Config layers over the whitelist.
	var cfg := MockConfig.new()
	cfg.settings["web_in_app"] = false
	wb.setup(null, cfg)
	_check(not wb._allowed("https://example.com/"), "web_in_app=false blocks even whitelisted")
	cfg.settings["web_in_app"] = true
	cfg.settings["web_block"] = ["example"]
	_check(not wb._allowed("https://example.com/"), "web_block beats the whitelist")
	cfg.settings["web_block"] = []
	cfg.settings["web_allow"] = ["curated"]
	_check(wb._allowed("https://curated.org/"), "web_allow list is viewable without whitelist")
	_check(not wb._allowed("https://example.com/"), "web_allow list excludes others")