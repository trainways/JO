extends SceneTree

## Seed probe: Onboarding.seed_bundled_content — copy-missing semantics,
## idempotency, user-files-win, .import skipping, history dir creation.

const Onboarding := preload("res://scripts/onboarding.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 9

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== seed probe ==")
	_test_seed()
	_cleanup()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== seed probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _test_seed() -> void:
	var home := "user://seed_probe_home"
	_wipe(home)
	DirAccess.make_dir_recursive_absolute(home)
	Onboarding.seed_bundled_content(home, null)
	# Skills landed (from packaged .jo/skills, or the defaults fallback).
	_check(FileAccess.file_exists(home.path_join("skills/trains.md")), "skills seeded (trains.md)")
	var skill_count := _count_md(home.path_join("skills"))
	_check(skill_count >= 9, "at least 9 skills seeded (%d)" % skill_count)
	# Music landed (playlists + tracks).
	_check(FileAccess.file_exists(home.path_join("Music/family.m3u")), "music playlist seeded")
	_check(FileAccess.file_exists(home.path_join("Music/splash.mp3")), "music track seeded")
	# Pictures landed recursively.
	_check(_count_files_recursive(home.path_join("Pictures")) > 0, "pictures seeded (recursive)")
	# .import metadata is res://-only — never seeded into a home.
	_check(not FileAccess.file_exists(home.path_join("Music/splash.mp3.import")), ".import metadata skipped")
	# History folder created.
	_check(DirAccess.dir_exists_absolute(home.path_join("history")), "history dir created")
	# User files win + re-seed is a no-op.
	var user_skill := home.path_join("skills/trains.md")
	var f := FileAccess.open(user_skill, FileAccess.WRITE)
	f.store_string("USER EDIT")
	f.close()
	Onboarding.seed_bundled_content(home, null)
	_check(_read_text(user_skill) == "USER EDIT", "existing user file not overwritten")
	_check(_count_md(home.path_join("skills")) == skill_count, "re-seed copies nothing (idempotent)")

# --- helpers ------------------------------------------------------------------

func _count_md(dir_path: String) -> int:
	var d := DirAccess.open(dir_path)
	if d == null:
		return 0
	var n := 0
	if d.list_dir_begin() == OK:
		var e := d.get_next()
		while e != "":
			if not d.current_is_dir() and e.ends_with(".md"):
				n += 1
			e = d.get_next()
		d.list_dir_end()
	return n

func _count_files_recursive(dir_path: String) -> int:
	var d := DirAccess.open(dir_path)
	if d == null:
		return 0
	var n := 0
	if d.list_dir_begin() != OK:
		return 0
	var e := d.get_next()
	while e != "":
		if d.current_is_dir():
			n += _count_files_recursive(dir_path.path_join(e))
		else:
			n += 1
		e = d.get_next()
	d.list_dir_end()
	return n

func _read_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""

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
	_wipe("seed_probe_home")
	var d := DirAccess.open("user://")
	if d != null:
		d.remove("seed_probe_home")