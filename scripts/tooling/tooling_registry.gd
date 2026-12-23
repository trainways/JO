extends RefCounted

## Discovery + validation rider for the capability system (TOOLING.md §4, §11).
##
## L10 mirror for tools: the bundled read-only tree (res://defaults/tools)
## scans first; the user tools directory (<home>/tools, injectable for tests)
## overrides same-named files WHOLESALE and augments with new ones. Different
## files claiming the same id: first wins, the latecomer is named
## (duplicate_id) and skipped — routing is never ambiguous. Skill ids share
## the namespace (identity law, §3.4).
##
## Per-file isolation: one bad document faults loudly and never blocks its
## siblings. An absent user tools directory is normal (pre-first-tool); an
## unreadable PRESENT one is a named fault. Markdown edits are picked up on
## the next refresh() — handler scripts cache via the loader (documented
## limitation, TOOLING.md §6).

const ToolingDocument := preload("res://scripts/tooling/tooling_document.gd")
const ToolingHandlers := preload("res://scripts/tooling/tooling_handlers.gd")
const AppPaths := preload("res://scripts/app_paths.gd")

const BUNDLED_TOOLS_DIR := "res://defaults/tools"

var bundled_dir := BUNDLED_TOOLS_DIR

## "" derives <app data root>/tools at refresh time; tests inject their own.
var user_dir := ""

## Optional services handed to handlers through the service bag.
var config_manager: RefCounted = null
var locale_manager: RefCounted = null

## id -> {id, path, source: "bundled"|"user", doc: Dictionary}
var docs := {}
## {code, detail, file}
var faults := []
var last_scan := {"files": 0, "loaded": 0, "faults": 0}

var _doc_mod := ToolingDocument.new()

func setup(p_config_manager: RefCounted = null, p_locale_manager: RefCounted = null) -> void:
	config_manager = p_config_manager
	locale_manager = p_locale_manager

## The narrow bag handlers receive (TOOLING.md §10): they never reach into
## the UI shell or god-objects — only these declared services.
func service_bag() -> Dictionary:
	var udir := user_dir if not user_dir.is_empty() else AppPaths.data_root().path_join("tools")
	return {
		"config": config_manager,
		"locale": locale_manager,
		"paths": {
			"data_root": AppPaths.data_root(),
			"tools_bundled": bundled_dir,
			"tools_user": udir,
		},
	}

## Rescan both trees from scratch and rebuild the catalogue. Pure assembly
## input: pass the currently loaded skill ids so cross-kind uniqueness holds.
func refresh(skill_ids: Array = []) -> Dictionary:
	docs.clear()
	faults.clear()
	last_scan = {"files": 0, "loaded": 0, "faults": 0}
	var known := {} # id -> who claimed it (skills ride in the same namespace)
	for sid in skill_ids:
		known[String(sid)] = "skill"

	var bundled_files := {} # filename -> id (for wholesale override)
	last_scan.files += _scan_dir(bundled_dir, "bundled", known, bundled_files)

	var udir := user_dir if not user_dir.is_empty() else AppPaths.data_root().path_join("tools")
	if not udir.is_empty():
		last_scan.files += _scan_dir(udir, "user", known, bundled_files)

	return last_scan

## Admin gate (TOOLING.md §5): tools exist for the model only under --admin.
## audience is recorded on every record for finer gating when it ever earns
## its keep — today the gate is uniform.
func capabilities_for(admin_mode: bool) -> Array:
	if not admin_mode:
		return []
	return docs.values()

func _scan_dir(dir_path: String, source_label: String, known: Dictionary, bundled_files: Dictionary) -> int:
	if dir_path.is_empty():
		return 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		# An absent tools directory is normal until tools ship (bundled or
		# user); only a present-but-unopenable tree is loud.
		if DirAccess.dir_exists_absolute(dir_path):
			faults.append({"code": "unreadable_file", "detail": "tools directory could not be opened", "file": dir_path})
		return 0
	var names: Array = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.ends_with(".md") and not entry.begins_with("."):
			names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	names.sort() # deterministic scan order regardless of filesystem order
	var scanned := 0
	for name in names:
		scanned += 1
		var path := dir_path.path_join(String(name))
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			faults.append({"code": "unreadable_file", "detail": "tool document could not be read", "file": path})
			continue
		var text := f.get_as_text()
		f.close()
		var parsed := _doc_mod.parse(text, String(name))
		if not bool(parsed.get("ok", false)):
			for fault in parsed.get("faults", []):
				faults.append({
					"code": str(fault.get("code", "")),
					"detail": str(fault.get("detail", "")),
					"file": path,
				})
			last_scan.faults += 1
			continue
		var doc: Dictionary = parsed.get("doc", {})
		# Fail fast on unresolvable handlers AT SCAN TIME (§4): the document's
		# own directory leads (co-location), user docs may also lean on the
		# bundled tree, and the engine-wide fallback root closes the list.
		var href := ToolingHandlers.parse_ref(str(doc.get("handler", "")))
		if not href.is_empty():
			var bases: Array = [path.get_base_dir()]
			if source_label == "user":
				bases.append(bundled_dir)
			bases.append(ToolingHandlers.HANDLER_BASE_FALLBACK)
			if ToolingHandlers.resolve_script(str(href.path), bases).is_empty():
				faults.append({
					"code": "handler_unresolved",
					"detail": "no script exists for '%s' beside the document or in the fallback roots" % str(doc.get("handler", "")),
					"file": path,
				})
				last_scan.faults += 1
				continue
		var id := str(doc.get("id", ""))
		# Same filename as a bundled file → wholesale override (L10 spirit).
		# The predecessor's claim is released FIRST, so a replacement that keeps
		# its id never trips over its own ghost.
		if bundled_files.has(String(name)):
			var old_id := str(bundled_files[String(name)])
			docs.erase(old_id)
			known.erase(old_id)
			bundled_files.erase(String(name))
		if known.has(id):
			faults.append({
				"code": "duplicate_id",
				"detail": "'%s' already claimed by %s" % [id, str(known[id])],
				"file": path,
			})
			last_scan.faults += 1
			continue
		known[id] = source_label
		docs[id] = {"id": id, "path": path, "source": source_label, "doc": doc}
		if source_label == "bundled":
			bundled_files[String(name)] = id
		last_scan.loaded += 1
	return scanned