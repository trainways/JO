extends SceneTree

## Home-selection probe (--home / --name): pure arg parse + AppPaths resolution.

const AppPaths := preload("res://scripts/app_paths.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 12

var _checks := 0
var _failures := 0

func _init() -> void:
	print("== home args probe ==")
	_test_parse()
	_test_resolution()
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== home args probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _test_parse() -> void:
	_check(AppPaths.home_from_args(["--home", "/tmp/x"]) == "/tmp/x", "--home <path>")
	_check(AppPaths.home_from_args(["--home=/tmp/y"]) == "/tmp/y", "--home=<path>")
	var nm := AppPaths.home_from_args(["--name", "Alice"])
	_check(nm.ends_with("/.alice"), "--name lowercased to ~/.<name> (%s)" % nm)
	_check(AppPaths.home_from_args(["--name=bob"]).ends_with("/.bob"), "--name=<nn>")
	_check(AppPaths.home_from_args(["--hello"]) == "", "no home tokens -> empty")
	_check(AppPaths.home_from_args(["--name", "--hello"]) == "", "--name does not swallow a --token")
	_check(AppPaths.home_from_args(["--path", ".", "res://scenes/main.tscn", "--admin"]) == "", "engine/tool args ignored")
	_check(AppPaths.home_from_args(["--home"]) == "", "--home with no value -> empty")

## Recursively delete the CONTENTS of a user:// directory (no remove_recursive
## in this Godot build). Each directory gets its own DirAccess opened at it,
## so entries are removed relative to the directory being wiped. The caller
## removes the top directory itself once empty.
func _wipe_contents(path: String) -> void:
	var d := DirAccess.open("user://" + path)
	if d == null:
		return # does not exist — nothing to wipe
	if d.list_dir_begin() != OK:
		return
	var entry := d.get_next()
	while entry != "":
		if d.current_is_dir():
			_wipe_contents(path.path_join(entry))
		d.remove(entry) # files directly; subdirs once their contents are wiped
		entry = d.get_next()
	d.list_dir_end()

func _test_resolution() -> void:
	var tmp := "user://jo_probe_home"
	# Wipe any leftover from a previous run: an existing dir would read as an
	# already-onboarded home and defeat the "missing -> onboards" check.
	_wipe_contents("jo_probe_home")
	var d := DirAccess.open("user://")
	if d != null:
		d.remove("jo_probe_home")
	AppPaths.set_explicit_home(tmp)
	# A missing explicit home reads as missing (so onboarding fires); data_root
	# then creates it and jo_dir resolves it.
	_check(AppPaths.jo_dir() == "", "missing explicit home -> jo_dir empty (onboards)")
	var root := AppPaths.data_root()
	_check(root == tmp, "data_root creates the explicit home")
	_check(AppPaths.jo_dir() == tmp, "jo_dir resolves the created explicit home")
	AppPaths.set_explicit_home("")
	_check(AppPaths.jo_dir() != tmp, "clearing the override detaches the home")