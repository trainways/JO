extends RefCounted

## Handler resolution + invocation rider (TOOLING.md §3.1, §10).
##
## Reference syntax ("rel/path.gd#function", colon-free) was validated at the
## document layer; this module turns a reference into a callable UNDER A
## CONTRACT TRAP: whatever a handler does, the loop receives either a
## Dictionary result or a named handler_failed / handler_unresolved fault —
## never a crash path, never a silent drop (L8).
##
## Resolution order: the tool document's OWN directory first (co-location —
## a tool and its handler travel together), then the extra roots the caller
## supplies (bundled tools root, scripts/tooling/tool_handlers fallback).
## Traversal ("..") is refused outright.
##
## Engine honesty: dynamic load() works while JO runs from source (its normal
## mode); exported .pck bundles are read-only, so shipped handlers live under
## res:// regardless. GDScript has no exceptions — a runtime error aborts the
## call and yields null, which the trap below names.

const HANDLER_BASE_FALLBACK := "res://scripts/tooling/tool_handlers"

var _instances := {} # script path -> instantiated handler object

static func parse_ref(ref: String) -> Dictionary:
	var r := String(ref).strip_edges()
	var hash_at := r.find("#")
	if hash_at <= 0 or hash_at == r.length() - 1:
		return {}
	var path := r.substr(0, hash_at).strip_edges()
	var func_name := r.substr(hash_at + 1).strip_edges()
	if path.is_empty() or func_name.is_empty():
		return {}
	return {"path": path, "func": func_name}

## First existing candidate across base_dirs, in order. "" when none exists.
static func resolve_script(rel_path: String, base_dirs: Array) -> String:
	var p := String(rel_path).strip_edges()
	if p.is_empty() or ".." in p:
		return ""
	for base_v in base_dirs:
		var base := String(base_v)
		if base.is_empty():
			continue
		var cand := base.path_join(p)
		if FileAccess.file_exists(cand):
			return cand
	return ""

## Invoke a tool record's handler. record: {handler: ref, doc_dir: String}.
## ctx is the caller-composed bag (service bag + {"tool": record}). Returns
## {"ok": true, "result": Dictionary} or {"ok": false, "fault": {...}}.
func invoke(record: Dictionary, args: Dictionary, ctx: Dictionary, extra_base_dirs: Array = []) -> Dictionary:
	var ref := str(record.get("handler", ""))
	var parsed := parse_ref(ref)
	if parsed.is_empty():
		return _fault("handler_unresolved", ref, "malformed reference (expected rel/path.gd#function)")
	var bases: Array = [String(record.get("doc_dir", ""))]
	bases.append_array(extra_base_dirs)
	bases.append(HANDLER_BASE_FALLBACK)
	var script_path := resolve_script(str(parsed.path), bases)
	if script_path.is_empty():
		return _fault("handler_unresolved", ref, "no script found for '%s' (looked co-located, then the fallback roots)" % str(parsed.path))
	var obj: Variant = _instance_for(script_path)
	if obj == null:
		return _fault("handler_unresolved", ref, "script failed to load at %s" % script_path)
	var func_name := str(parsed.func)
	if not obj.has_method(func_name):
		return _fault("handler_unresolved", ref, "function '%s' not found on %s — handlers expose instance methods" % [func_name, script_path])
	var raw: Variant = obj.call(func_name, args, ctx)
	if raw == null:
		return _fault("handler_failed", ref, "returned null — a runtime error aborted the call (engine log carries the reason)")
	if not (raw is Dictionary):
		return _fault("handler_failed", ref, "returned %s — the handler contract is Dictionary out" % type_string(typeof(raw)))
	return {"ok": true, "result": raw}

func _instance_for(script_path: String) -> Variant:
	if _instances.has(script_path):
		return _instances[script_path]
	var script: Variant = load(script_path)
	if script == null or not (script is GDScript):
		return null
	var obj: Variant = script.new()
	if obj == null:
		return null
	_instances[script_path] = obj
	return obj

static func _fault(code: String, ref: String, detail: String) -> Dictionary:
	return {"ok": false, "fault": {"code": code, "detail": "%s — %s" % [ref, detail]}}