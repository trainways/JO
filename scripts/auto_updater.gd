extends RefCounted

## Self-update from GitHub Releases (exported builds only).
##
## On startup: GET the repo's latest release, compare its tag against
## application/config/version, and when the tag is newer:
##   1. download the platform zip (jo-linux/jo-windows/jo-macos.zip) into
##      user://updates/
##   2. extract it (unzip on Unix; System32 tar.exe / Expand-Archive on
##      Windows, so a PATH GNU tar can't break zip reading)
##   3. rename the running binary aside (".old"), copy the new one in place
##      (chmod +x on Unix, ad-hoc codesign on macOS)
##   4. relaunch and quit; the ".old" file is removed on a later start
##      (retried on Windows, where the OS keeps it mapped briefly)
##
## The editor is skipped entirely — there is no binary to replace there.
##
## Settings (via config_manager):
##   auto_update  — enable/disable the whole flow (default true)
##   update_repo  — "owner/repo" on GitHub (default trainways/Jo)
##
## Handoff marker (JO Hub coordination): <jo home>/updaters.json may name
## "johub" as the manager of this JO's updates. While it does, the check
## steps aside on BOTH paths — the automatic one quietly (that IS the
## designed behavior, not news) and the manual "Check for updates" button
## with a word (the `managed` signal lets the settings dialog say why
## nothing ran). Two installers over one executable is how immutable
## version dirs get mutated and rollback dies — JO Hub's store keeps the
## versions instead. The marker outranks the auto_update knob: the knob is
## a courtesy, the marker is the family's word.

signal update_available(version: String)
signal update_failed(kind: String)
# The check completed and this build is already the newest — used by the
# manual "Check for updates" button (the automatic check stays quiet).
signal up_to_date()
# The handoff marker says JO Hub manages this JO's updates: the check
# stepped aside. Emitted on the manual path so the settings dialog can
# report it inline; the automatic path stays quiet (stepping aside is the
# designed behavior there, not news).
signal managed()
signal updating(step: String)
# Live download progress: percent complete (0-100) + a rolling ETA in seconds
# (-1 when it can't be estimated yet, e.g. before any bytes have arrived).
signal update_progress(percent: float, eta_seconds: int)
# The Atom-feed fallback knows no byte total, so instead of a percent it
# reports the raw bytes that have arrived so far.
signal update_bytes_downloaded(bytes: int)

const DEFAULT_REPO := "trainways/Jo"
const AppPaths := preload("res://scripts/app_paths.gd")
# PackedStringArray(...) is not a constant expression, so this can't be const.
static var API_HEADERS := PackedStringArray([
	"User-Agent: JO-auto-updater",
	"Accept: application/vnd.github+json",
])
# Release asset names, per OS.get_name(). Must match the CI workflow outputs.
const ASSET_BY_OS := {
	"Linux": "jo-linux.zip",
	"Windows": "jo-windows.zip",
	"macOS": "jo-macos.zip",
}
const DOWNLOAD_TIMEOUT_SEC := 600.0
# Metadata requests (release check + Atom fallback) are tiny — fail fast rather
# than hanging on the download timeout if the host is unreachable.
const CHECK_TIMEOUT_SEC := 30.0

var _owner: Node = null
var _config: RefCounted = null
var _http: HTTPRequest = null
# The "owner/repo" the check and the feed fallback target (set in start()).
var _repo := DEFAULT_REPO
# "" | "check" | "download" — which request is in flight.
var _stage := ""
var _version := ""
var _url := ""
var _zip_path := ""
# Download progress state (file-download mode + a polling timer).
var _total_bytes := 0
var _progress_timer: Timer = null
var _rate_samples: Array = []

func setup(owner: Node, config_mgr: RefCounted = null) -> void:
	_owner = owner
	_config = config_mgr
	if _http != null:
		return
	_http = HTTPRequest.new()
	_http.name = "JOAutoUpdateHTTP"
	_http.timeout = DOWNLOAD_TIMEOUT_SEC
	owner.add_child(_http)
	_http.request_completed.connect(_on_request_completed)

## The handoff marker (JO Hub coordination, DESIGN.md §10 of the hub): the
## .jo home's updaters.json names who manages this JO's updates. The home
## resolves by JO's own rules (AppPaths.jo_dir — explicit --home/--name,
## then <cwd>/.jo, then ~/.jo), so a hub-launched JO (cwd = its version dir)
## and a dev checkout read the same word the hub wrote into every home it
## could resolve. A missing marker means "unmanaged" — JO's own updater is
## the norm until a hub says otherwise. A CORRUPT marker also means
## "unmanaged", loudly in the log: the handoff must never brick JO's own
## updates by accident (fail open).
static func _managed_by_hub() -> bool:
	var dir := AppPaths.jo_dir()
	if dir.is_empty():
		return false
	var path := dir.path_join("updaters.json")
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("JO: %s could not be read as JSON — acting as if unmanaged" % path)
		return false
	return String(parsed.get("jo", "")) == "johub"

## The handoff step-aside, extracted from start() so the regression probe can
## prove it without the editor gate in the way (start() is a no-op under the
## editor binary; this is not). Returns true when the check stood down —
## the caller (start) does nothing else. The manual path (force) emits
## `managed` so the settings dialog can report why nothing ran; the
## automatic path stays quiet.
func _step_aside_if_managed(force: bool) -> bool:
	if not _managed_by_hub():
		return false
	if force:
		managed.emit()
	return true

func start(force: bool = false) -> void:
	if OS.has_feature("editor"):
		return
	# The hub's handoff outranks everything else — including the knob: while
	# JO Hub manages updates, JO stands aside on BOTH paths, and the marker
	# stands even if the knob was flipped back by hand.
	if _step_aside_if_managed(force):
		return
	if not force and _config != null and not bool(_config.get_setting("auto_update", true)):
		return
	if _http == null or _owner == null:
		return
	_cleanup_old_binary()
	var repo := DEFAULT_REPO
	if _config != null:
		var configured := String(_config.get_setting("update_repo", DEFAULT_REPO)).strip_edges()
		if not configured.is_empty():
			repo = configured
	_repo = repo
	# The check must run in body mode — a previous update may have left the
	# shared HTTPRequest in file-download mode.
	_http.set_download_file("")
	_http.set_keep_partial_download(false)
	_http.timeout = CHECK_TIMEOUT_SEC
	_stage = "check"
	_request("https://api.github.com/repos/%s/releases/latest" % repo, API_HEADERS)

func _request(url: String, headers: PackedStringArray) -> void:
	var err := _http.request(url, headers)
	if err != OK:
		_fail("network", "could not start request (%d)" % err)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		# A failed launch check shouldn't dead-end: fall back to the Atom feed
		# on github.com (no API rate limit) before giving up. A download-stage
		# failure is a real failure.
		if _stage == "check":
			_fallback_to_feed()
		else:
			_fail("network", "request failed (result %d)" % result)
		return
	if _stage == "check":
		_handle_release_info(response_code, body)
	elif _stage == "feed":
		_handle_feed(response_code, body)
	elif _stage == "download":
		_handle_zip_downloaded(response_code, body)

# --- step 1: release metadata ------------------------------------------------

func _handle_release_info(code: int, body: PackedByteArray) -> void:
	if code != 200:
		if code == 404:
			# The latest endpoint 404s when no release has ever been published
			# (and for unknown/private repos). Nothing to update from yet — stay
			# quiet for the user, keep a log line for the operator.
			_stage = ""
			push_warning("JO: auto-update: no releases found (GitHub 404)")
			return
		# Rate-limited (403), server error, etc. The REST API is rate-limited
		# and can refuse even when the network is fine — retry via the
		# github.com Atom feed, which carries no API rate limit.
		_fallback_to_feed()
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		_fail("unknown", "could not parse release info")
		return
	var tag := String(parsed.get("tag_name", ""))
	var local := String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	if tag.is_empty() or not _is_newer(tag, local):
		up_to_date.emit()
		return
	var os_name := OS.get_name()
	if not ASSET_BY_OS.has(os_name):
		_fail("unknown", "no update asset for platform %s" % os_name)
		return
	var asset_name := String(ASSET_BY_OS[os_name])
	var url := ""
	var size := 0
	for asset in parsed.get("assets", []):
		if asset is Dictionary and String(asset.get("name", "")) == asset_name:
			url = String(asset.get("browser_download_url", ""))
			size = int(asset.get("size", 0))
	if url.is_empty():
		_fail("unknown", "release %s has no %s asset" % [tag, asset_name])
		return
	_version = tag.trim_prefix("v")
	_url = url
	_zip_path = "user://updates/jo-%s.zip" % _version
	_total_bytes = size
	update_available.emit(_version)
	updating.emit("downloading")
	_stage = "download"
	_begin_download()

# --- fallback: the github.com Atom release feed ------------------------------

## The REST API (api.github.com) is rate-limited (60 requests/hour
## unauthenticated) and can refuse even when the network is fine. When the
## check fails for any reason other than "no releases" (404), fall back to the
## Atom release feed on github.com — the same host a browser downloads from —
## which carries no API rate limit.
func _fallback_to_feed() -> void:
	_stage = "feed"
	_http.set_download_file("")
	_http.set_keep_partial_download(false)
	_request("https://github.com/%s/releases.atom" % _repo, API_HEADERS)

func _handle_feed(code: int, body: PackedByteArray) -> void:
	if code != 200:
		_fail("network", "release feed returned %d" % code)
		return
	var tag := _latest_tag_from_feed(body.get_string_from_utf8())
	if tag.is_empty():
		_fail("unknown", "could not read a release tag from the feed")
		return
	var local := String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	if not _is_newer(tag, local):
		# Already on (or ahead of) the newest release — nothing to do, stay quiet.
		_stage = ""
		up_to_date.emit()
		return
	var os_name := OS.get_name()
	if not ASSET_BY_OS.has(os_name):
		_fail("unknown", "no update asset for platform %s" % os_name)
		return
	var asset_name := String(ASSET_BY_OS[os_name])
	_version = tag.trim_prefix("v")
	# The feed carries no asset sizes, so this download runs without a byte
	# total: the modal shows the bytes downloaded so far instead of percent/ETA.
	_url = "https://github.com/%s/releases/download/%s/%s" % [_repo, tag, asset_name]
	_zip_path = "user://updates/jo-%s.zip" % _version
	_total_bytes = 0
	update_available.emit(_version)
	updating.emit("downloading")
	_stage = "download"
	_begin_download()

## The newest release tag from the Atom feed. The feed lists releases
## newest-first, so the first "/releases/tag/<tag>" is the latest release.
static func _latest_tag_from_feed(feed: String) -> String:
	var marker := "/releases/tag/"
	var idx := feed.find(marker)
	if idx < 0:
		return ""
	var rest := feed.substr(idx + marker.length())
	var end := rest.find('"')
	if end <= 0:
		return ""
	return rest.substr(0, end)

# --- step 2: zip download ----------------------------------------------------

## Download the zip straight to disk in chunks (file mode), keeping the partial
## file so get_downloaded_bytes() can report live progress. A polling timer
## emits update_progress (percent + rolling ETA) while it runs.
func _begin_download() -> void:
	DirAccess.make_dir_recursive_absolute("user://updates")
	_http.timeout = DOWNLOAD_TIMEOUT_SEC  # the zip can be large; the metadata timeout doesn't apply
	_http.set_download_file(ProjectSettings.globalize_path(_zip_path))
	_http.set_download_chunk_size(65536)
	_http.set_keep_partial_download(true)
	_rate_samples.clear()
	if _progress_timer == null:
		_progress_timer = Timer.new()
		_progress_timer.wait_time = 0.25
		_progress_timer.timeout.connect(_on_progress_tick)
		_owner.add_child(_progress_timer)
	_progress_timer.start()
	_request(_url, PackedStringArray())

func _on_progress_tick() -> void:
	if _http == null:
		return
	var downloaded := _http.get_downloaded_bytes()
	if _total_bytes <= 0:
		# No byte total (Atom-feed path): report the raw bytes arrived so far
		# instead of a percent.
		update_bytes_downloaded.emit(downloaded)
		return
	var now_ms := Time.get_ticks_msec()
	_rate_samples.append([now_ms, downloaded])
	# Keep a ~2s rolling window so the ETA tracks the current speed.
	while _rate_samples.size() > 1 and now_ms - int(_rate_samples[0][0]) > 2000:
		_rate_samples.remove_at(0)
	var percent := clampf(float(downloaded) / float(_total_bytes) * 100.0, 0.0, 100.0)
	var eta := -1
	if _rate_samples.size() >= 2:
		var first: Array = _rate_samples[0]
		var last: Array = _rate_samples[_rate_samples.size() - 1]
		# Only estimate once the window is entirely within active downloading
		# (its oldest sample already has bytes). A window that still spans the
		# connection-setup phase drags the rate down and reads absurdly high at
		# the start (e.g. "1:28 left" for a download that takes seconds).
		if int(first[1]) > 0:
			var dt := (float(last[0]) - float(first[0])) / 1000.0
			if dt > 0.05:
				var rate := (float(last[1]) - float(first[1])) / dt  # bytes/sec
				if rate > 0.0:
					eta = int(ceil(float(_total_bytes - downloaded) / rate))
	update_progress.emit(percent, eta)

func _stop_progress() -> void:
	if _progress_timer != null:
		_progress_timer.stop()
	if _http != null:
		_http.set_download_file("")
		_http.set_keep_partial_download(false)

func _handle_zip_downloaded(code: int, _body: PackedByteArray) -> void:
	# The zip was written by HTTPRequest (file mode), not the response body.
	_stop_progress()
	if code != 200:
		_fail("download", "download failed (HTTP %d)" % code)
		return
	if not FileAccess.file_exists(_zip_path):
		_fail("download", "downloaded file missing")
		return
	var f := FileAccess.open(_zip_path, FileAccess.READ)
	var got := f.get_length() if f != null else 0
	if f != null:
		f.close()
	if got <= 0:
		_fail("download", "downloaded file is empty")
		return
	if _total_bytes > 0 and got != _total_bytes:
		_fail("download", "size mismatch (got %d, expected %d)" % [got, _total_bytes])
		return
	updating.emit("installing")
	_extract_and_swap()

# --- step 3: extract + swap --------------------------------------------------

func _extract_and_swap() -> void:
	var extract_dir := "user://updates/jo-%s" % _version
	DirAccess.make_dir_recursive_absolute(extract_dir)
	var exe := OS.get_executable_path()
	var zip := ProjectSettings.globalize_path(_zip_path)
	var dest := ProjectSettings.globalize_path(extract_dir)
	var code := -1
	if OS.get_name() == "Windows":
		# Use the built-in bsdtar by absolute path: a Git/MSYS "tar" earlier in
		# PATH is GNU tar and cannot read zips. Fall back to PowerShell's
		# Expand-Archive when the System32 tar is unavailable or fails.
		var sys_tar := _system32_path("tar.exe")
		if not sys_tar.is_empty() and FileAccess.file_exists(sys_tar):
			code = OS.execute(sys_tar, PackedStringArray(["-xf", zip, "-C", dest]))
		if code != 0:
			code = OS.execute("powershell", PackedStringArray([
				"-NoProfile", "-NonInteractive", "-Command",
				"Expand-Archive -LiteralPath '%s' -DestinationPath '%s' -Force" % [
					zip.replace("'", "''"), dest.replace("'", "''"),
				],
			]))
	else:
		code = OS.execute("unzip", PackedStringArray(["-o", zip, "-d", dest]))
	if code != 0:
		_fail("extract", "could not extract %s (exit %d)" % [_zip_path, code])
		return
	if not _swap_binaries(extract_dir, exe):
		_fail("write", "could not swap binaries — the install folder may not be writable")
		return
	_relaunch(exe)

# Absolute path inside %SystemRoot% ("" when the environment is unknown).
static func _system32_path(rel: String) -> String:
	var root := OS.get_environment("SystemRoot")
	if root.is_empty():
		root = OS.get_environment("windir")
	if root.is_empty():
		return ""
	return root.path_join(rel)

# Renames the running binary aside, copies the new one into its place and
# makes it executable. Returns false when anything failed.
func _swap_binaries(extract_dir: String, exe: String) -> bool:
	var payload := _find_payload(extract_dir)
	if payload.is_empty():
		return false
	# macOS: payload is the .app bundle; swap the binary inside it so the
	# bundle layout (Info.plist etc.) stays intact.
	if OS.get_name() == "macOS" and payload.ends_with(".app"):
		payload = payload.path_join("Contents/MacOS").path_join(exe.get_file())
	var old := exe + ".old"
	# Windows refuses to rename onto an existing file, so clear any leftover
	# from a previous update first (that binary is dead by now).
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if DirAccess.rename_absolute(exe, old) != OK:
		return false
	if DirAccess.copy_absolute(payload, exe) != OK:
		# Roll back so the app still starts next time.
		DirAccess.rename_absolute(old, exe)
		return false
	if OS.get_name() != "Windows":
		OS.execute("chmod", PackedStringArray(["+x", ProjectSettings.globalize_path(exe)]))
	if OS.get_name() == "macOS":
		# Best effort: ad-hoc re-sign so the replaced binary stays launchable.
		var bundle := exe.get_base_dir().get_base_dir().get_base_dir()
		OS.execute("codesign", PackedStringArray(["--force", "--deep", "--sign", "-", bundle]))
	return true

# The updated artifact inside the extraction folder: on macOS the .app bundle,
# on Windows the .exe, on Linux the first file (the bare executable).
func _find_payload(extract_dir: String) -> String:
	var dir := DirAccess.open(extract_dir)
	if dir == null:
		return ""
	var first_file := ""
	var exe_file := ""
	var app_bundle := ""
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if dir.current_is_dir():
			if OS.get_name() == "macOS" and entry.ends_with(".app") and app_bundle.is_empty():
				app_bundle = extract_dir.path_join(entry)
		elif first_file.is_empty():
			first_file = extract_dir.path_join(entry)
			if OS.get_name() == "Windows" and entry.get_extension().to_lower() == "exe":
				exe_file = first_file
		entry = dir.get_next()
	dir.list_dir_end()
	if OS.get_name() == "macOS":
		return app_bundle
	return exe_file if not exe_file.is_empty() else first_file

# --- step 4: relaunch --------------------------------------------------------

func _relaunch(exe: String) -> void:
	updating.emit("restarting")
	var pid := OS.create_process(exe, PackedStringArray())
	if pid <= 0:
		_fail("unknown", "could not relaunch %s" % exe)
		return
	var tree := _owner.get_tree()
	if tree != null:
		tree.create_timer(0.6).timeout.connect(_quit_app)

func _quit_app() -> void:
	if _owner != null and _owner.get_tree() != null:
		_owner.get_tree().quit()

# Removes the previous update's leftover binary. On Windows the previous
# instance may still have the renamed binary mapped for a moment after the
# relaunch, so the delete is retried until the OS releases it.
func _cleanup_old_binary() -> void:
	var leftover := OS.get_executable_path() + ".old"
	if FileAccess.file_exists(leftover):
		_try_remove_old(leftover, 4)

func _try_remove_old(path: String, attempts_left: int) -> void:
	if not FileAccess.file_exists(path):
		return
	if DirAccess.remove_absolute(path) == OK:
		return
	if attempts_left <= 0 or _owner == null or _owner.get_tree() == null:
		return
	_owner.get_tree().create_timer(1.5).timeout.connect(_on_old_retry.bind(path, attempts_left - 1))

func _on_old_retry(path: String, attempts_left: int) -> void:
	_try_remove_old(path, attempts_left)

# --- helpers -----------------------------------------------------------------

static func _is_newer(remote: String, local: String) -> bool:
	var r := _parse_version(remote)
	var l := _parse_version(local)
	for i in range(maxi(r.size(), l.size())):
		var rv: int = r[i] if i < r.size() else 0
		var lv: int = l[i] if i < l.size() else 0
		if rv != lv:
			return rv > lv
	return false

# "v1.2.3" / "1.2.3-rc1" -> [1, 2, 3]; non-numeric parts count as 0.
static func _parse_version(v: String) -> Array:
	var nums: Array = []
	for part in v.trim_prefix("v").split("."):
		var head := part.get_slice("-", 0).get_slice("+", 0)
		nums.append(int(head) if head.is_valid_int() else 0)
	return nums

func _fail(kind: String, reason: String) -> void:
	_stage = ""
	_stop_progress()
	update_failed.emit(kind)
	push_warning("JO: auto-update stopped [%s]: %s" % [kind, reason])
