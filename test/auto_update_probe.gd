extends Node

## Auto-updater probe: version logic, release-info decisions, the JO Hub
## handoff marker, payload detection and the binary swap — all offline, and
## never touching the real executable (the swap runs against fake files under
## user://).
##
## A Node scene (not a SceneTree script) because the release-decision tests
## need a live tree to host the updater's HTTPRequest.

const AutoUpdater := preload("res://scripts/auto_updater.gd")
const AppPaths := preload("res://scripts/app_paths.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 40

var _checks := 0
var _failures := 0
var _events: Array = []
var _up_to_date := 0
var _managed_emits := 0

func _ready() -> void:
	print("== auto update probe ==")
	_test_version_logic()
	_test_asset_names()
	_test_release_decisions()
	_test_managed_marker()
	_test_payload_and_swap()
	_cleanup()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== auto update probe: %d checks, %d failures ==" % [_checks, _failures])
	get_tree().quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

# --- version logic (pure statics) ---------------------------------------------

func _test_version_logic() -> void:
	_check(AutoUpdater._parse_version("v1.2.3") == [1, 2, 3], "parse v1.2.3")
	_check(AutoUpdater._parse_version("1.2.3-rc1") == [1, 2, 3], "parse rc suffix")
	_check(AutoUpdater._parse_version("abc") == [0], "parse garbage -> [0]")
	_check(AutoUpdater._is_newer("v0.2.0", "0.1.0"), "0.2.0 is newer than 0.1.0")
	_check(not AutoUpdater._is_newer("v0.1.0", "0.1.0"), "equal tag is not newer")
	_check(not AutoUpdater._is_newer("v0.1.0", "0.2.0"), "older tag is not newer")
	_check(AutoUpdater._is_newer("1.2.3", "1.2"), "missing parts count as 0")
	_check(not AutoUpdater._is_newer("v0.2.0-rc1", "0.2.0"), "rc does not outrank release")
	_check(AutoUpdater._is_newer("v10.0.0", "9.9.9"), "numeric compare, not lexicographic")

# --- release asset names (must match the CI workflow outputs) ------------------

func _test_asset_names() -> void:
	_check(AutoUpdater.ASSET_BY_OS.get("Linux") == "jo-linux.zip", "linux asset name")
	_check(AutoUpdater.ASSET_BY_OS.get("Windows") == "jo-windows.zip", "windows asset name")
	_check(AutoUpdater.ASSET_BY_OS.get("macOS") == "jo-macos.zip", "macos asset name")
	_check(AutoUpdater.ASSET_BY_OS.size() == 3, "all three platforms covered")

# --- release-info decisions ----------------------------------------------------

func _test_release_decisions() -> void:
	var up := AutoUpdater.new()
	var host := Node.new()
	add_child(host)
	up.setup(host, null)
	up.update_available.connect(func(v: String) -> void: _events.append(["available", v]))
	up.update_failed.connect(func(r: String) -> void: _events.append(["failed", r]))
	up.up_to_date.connect(func() -> void: _up_to_date += 1)
	var local := String(ProjectSettings.get_setting("application/config/version", "0.0.0"))

	# 404 = no release has ever been published: silent, no user-visible failure.
	up._handle_release_info(404, PackedByteArray())
	_check(_events.is_empty() and up._stage == "", "404 stays silent (no releases yet)")

	# Tag equal to the embedded version: silent (no update needed).
	up._handle_release_info(200, ("{\"tag_name\": \"v%s\", \"assets\": []}" % local).to_utf8_buffer())
	_check(_events.is_empty(), "tag equal to local version -> silent")
	_check(_up_to_date == 1, "equal tag -> up_to_date emitted")

	# A server error (non-200, not 404) falls back to the github.com Atom feed
	# rather than dead-ending — the feed has no API rate limit. The feed fetch is
	# async and dies with the probe, and the assertion is the synchronous stage
	# change, so pass/fail stays deterministic. A separate instance keeps its
	# in-flight request from disturbing `up`'s later checks.
	var up_feed := AutoUpdater.new()
	var host_feed := Node.new()
	add_child(host_feed)
	up_feed.setup(host_feed, null)
	up_feed._handle_release_info(500, PackedByteArray())
	_check(up_feed._stage == "feed", "server error -> falls back to the feed")

	# Newer tag but no asset for this platform: a real failure ("unknown" kind).
	_events.clear()
	up._handle_release_info(200, "{\"tag_name\": \"v999.0.0\", \"assets\": []}".to_utf8_buffer())
	_check(_events.size() == 1 and _events[0][0] == "failed", "newer tag without asset -> failed")
	_check(_events.size() == 1 and String(_events[0][1]) == "unknown", "missing asset -> 'unknown' kind")

	# Newer tag + matching asset: announce, then advance to the download stage.
	# (The download URL points at a dead local port — the request dies with the
	# probe; no external network is touched.)
	_events.clear()
	var json := "{\"tag_name\": \"v999.0.0\", \"assets\": [{\"name\": \"jo-linux.zip\", \"browser_download_url\": \"http://127.0.0.1:9/jo.zip\"}]}"
	up._handle_release_info(200, json.to_utf8_buffer())
	_check(_events.size() == 1 and _events[0][0] == "available" and _events[0][1] == "999.0.0", "newer tag + asset -> available")
	_check(up._zip_path == "user://updates/jo-999.0.0.zip", "zip path follows the version")
	_check(up._stage == "download", "stage advances to download")

# --- the JO Hub handoff marker -------------------------------------------------

## The coordination regression, pinned: while <jo home>/updaters.json names
## "johub", BOTH update paths step aside — the manual "Check for updates"
## button (which used to run the check anyway, force=true) and the automatic
## one (which used to run whenever the knob allowed). The manual path says
## why via `managed`; the automatic one stays quiet. A missing, foreign, or
## corrupt marker means "unmanaged" — the handoff never bricks JO's own
## updates by accident, and clearing it returns autonomy.
func _test_managed_marker() -> void:
	var tmp := "user://jo_managed_probe"
	_wipe("jo_managed_probe")
	var d := DirAccess.open("user://")
	if d != null:
		d.remove("jo_managed_probe")
	DirAccess.make_dir_recursive_absolute(tmp)
	AppPaths.set_explicit_home(tmp)

	# No marker: unmanaged — JO's own updater is the norm.
	_check(not AutoUpdater._managed_by_hub(), "no marker -> unmanaged")

	# The hub's marker: managed.
	_write_file(tmp.path_join("updaters.json"), "{\"jo\": \"johub\"}")
	_check(AutoUpdater._managed_by_hub(), "marker names johub -> managed")

	# A foreign marker: unmanaged (the handoff names a manager, not a word).
	_write_file(tmp.path_join("updaters.json"), "{\"jo\": \"someone-else\"}")
	_check(not AutoUpdater._managed_by_hub(), "foreign marker -> unmanaged")

	# Corrupt marker: unmanaged, and no crash (fail open, loudly in the log).
	_write_file(tmp.path_join("updaters.json"), "{ not json")
	_check(not AutoUpdater._managed_by_hub(), "corrupt marker -> unmanaged, no crash")

	# The regression itself: while managed, both paths step aside.
	var up := AutoUpdater.new()
	var host := Node.new()
	add_child(host)
	up.setup(host, null)
	_managed_emits = 0
	up.managed.connect(func() -> void: _managed_emits += 1)

	_write_file(tmp.path_join("updaters.json"), "{\"jo\": \"johub\"}")
	_check(up._step_aside_if_managed(true), "managed: manual check steps aside")
	_check(_managed_emits == 1, "managed: manual check reports why")
	_check(up._step_aside_if_managed(false), "managed: automatic check steps aside")
	_check(_managed_emits == 1, "managed: automatic check stays quiet")

	# Clearing the marker returns autonomy: nothing steps aside, nothing emits.
	_wipe("jo_managed_probe")
	_check(not up._step_aside_if_managed(true), "marker cleared -> the check runs again")
	_check(_managed_emits == 1, "marker cleared -> no managed emission")

	# Leave the world as we found it.
	AppPaths.set_explicit_home("")
	_wipe("jo_managed_probe")
	d = DirAccess.open("user://")
	if d != null:
		d.remove("jo_managed_probe")

# --- payload detection + binary swap (fake files only) --------------------------

func _test_payload_and_swap() -> void:
	var up := AutoUpdater.new()
	var base := "user://au_probe"
	_wipe(base)
	DirAccess.make_dir_recursive_absolute(base)
	var exe := _write_file(base.path_join("fake_exe"), "OLD")
	var extract := base.path_join("extract")
	DirAccess.make_dir_recursive_absolute(extract)
	_write_file(extract.path_join("payload"), "NEW")
	DirAccess.make_dir_recursive_absolute(base.path_join("empty"))

	_check(up._find_payload(extract) == extract.path_join("payload"), "payload = first file (linux)")
	_check(up._find_payload(base.path_join("empty")) == "", "empty folder -> no payload")

	# Production path mix: user:// extraction folder + absolute exe path.
	var exe_abs := ProjectSettings.globalize_path(exe)
	_check(up._swap_binaries(extract, exe_abs), "swap succeeds (production path mix)")
	_check(_read_file(exe) == "NEW", "exe replaced with the payload")
	_check(_read_file(base.path_join("fake_exe.old")) == "OLD", "previous binary kept as .old")

	# Missing payload: swap fails and leaves everything untouched.
	var exe2 := _write_file(base.path_join("fake_exe2"), "KEEP")
	_check(not up._swap_binaries(base.path_join("empty"), ProjectSettings.globalize_path(exe2)), "missing payload -> swap fails")
	_check(_read_file(exe2) == "KEEP", "failed swap leaves the exe untouched")

	_check(AutoUpdater._system32_path("tar.exe") == "" or OS.get_name() == "Windows", "system32 path (empty on linux)")

# --- helpers --------------------------------------------------------------------

func _write_file(path: String, content: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(content)
		f.close()
	return path

func _read_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else "<missing>"

## Recursively delete the CONTENTS of a user:// directory (each directory gets
## its own DirAccess opened at it, so entries are removed relative to it).
func _wipe(path: String) -> void:
	var d := DirAccess.open("user://" + path)
	if d == null:
		return
	if d.list_dir_begin() != OK:
		return
	var entry := d.get_next()
	while entry != "":
		if d.current_is_dir():
			_wipe(path.path_join(entry))
		d.remove(entry)
		entry = d.get_next()
	d.list_dir_end()

func _cleanup() -> void:
	_wipe("au_probe")
	var d := DirAccess.open("user://")
	if d != null:
		d.remove("au_probe")