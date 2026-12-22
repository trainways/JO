extends SceneTree

## Feed-parse probe: AutoUpdater._latest_tag_from_feed must pull the newest
## release tag out of the github.com Atom feed — the fallback path used when
## the rate-limited REST API refuses the update check.

const AutoUpdater := preload("res://scripts/auto_updater.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 4

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== feed parse probe ==")
	_test()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== feed parse probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _test() -> void:
	var feed := """<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>Release notes from JO</title>
  <entry>
    <id>tag:github.com,2008:Repository/123/v0.1.6</id>
    <link rel="alternate" type="text/html" href="https://github.com/trainways/JO/releases/tag/v0.1.6"/>
    <title>JO v0.1.6</title>
  </entry>
  <entry>
    <link rel="alternate" type="text/html" href="https://github.com/trainways/JO/releases/tag/v0.1.5"/>
    <title>JO v0.1.5</title>
  </entry>
</feed>"""
	_check(AutoUpdater._latest_tag_from_feed(feed) == "v0.1.6", "newest tag comes from the first entry")
	_check(AutoUpdater._latest_tag_from_feed("") == "", "empty feed -> empty")
	_check(AutoUpdater._latest_tag_from_feed("<feed><title>No releases here</title></feed>") == "", "feed with no tag link -> empty")
	# A feed-level /releases.atom self-link must not be mistaken for a tag link.
	var with_self := "<feed><link rel=\"self\" href=\"https://github.com/trainways/JO/releases.atom\"/><entry><link href=\"https://github.com/trainways/JO/releases/tag/v9.9.9\"/></entry></feed>"
	_check(AutoUpdater._latest_tag_from_feed(with_self) == "v9.9.9", "self-link before the entry does not confuse the parse")