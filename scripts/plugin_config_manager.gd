extends RefCounted

# JO configuration manager.
#
# Defaults come from the bundled res://defaults/default.json (never hard-coded
# in scripts). The user's config is discovered at startup as .jo/default.json
# in the current working directory, then ~/.jo/default.json in the home
# folder; user values override the bundled defaults. Folder references in the
# config (skills, history, pictures, music) are relative to the .jo home.
# Anything required but undefined is a hard failure (fail fast).

const BUNDLED_CONFIG_PATH := "res://defaults/default.json"

const AppPaths := preload("res://scripts/app_paths.gd")

# The user's current working agent (context + history) lives in the .jo home
# (local folder or user home — discovery lives in app_paths.gd).
static func working_agent_path() -> String:
	return AppPaths.working_agent_path()

const SecretsManager := preload("res://scripts/secrets_manager.gd")

const PROVIDER_IDS := ["default"]
const PROVIDER_LABELS := {
	"default": "Quadra",
}

# Settings that must be defined (bundled and/or user config) or JO refuses to
# start — better a loud failure than a half-configured session.
const REQUIRED_SETTING_KEYS := ["active_model", "active_provider", "skills_path"]

var config := {}
var secrets_manager: RefCounted = null
# Where the user's config was found ("" when only bundled defaults apply);
# saves go here, or into CWD/.jo/default.json when none exists yet.
var user_config_file := ""

func _init() -> void:
	secrets_manager = SecretsManager.new()
	secrets_manager.load_secrets()
	load_config()
	_migrate_api_keys_to_secrets()

func load_config() -> bool:
	var bundled: Variant = _read_json(BUNDLED_CONFIG_PATH)
	if not (bundled is Dictionary):
		push_error("JO: bundled defaults missing or invalid at %s" % BUNDLED_CONFIG_PATH)
		_fail_fast("bundled defaults")
		return false
	var user_path := user_config_path()
	user_config_file = user_path
	if not user_path.is_empty():
		var user: Variant = _read_json(user_path)
		if not (user is Dictionary):
			push_error("JO: invalid user config at %s" % user_path)
			_fail_fast("user config")
			return false
		# User settings override the bundled defaults.
		_deep_merge_into(bundled, user)
	config = bundled
	_migrate_legacy_config()
	_ingest_unified_config()
	return _validate_required()

## --- .jo discovery ----------------------------------------------------------
## Discovery lives in app_paths.gd (single source of truth): CWD/.jo first,
## then ~/.jo. Returns the .jo directory, or "" when absent.
static func jo_dir() -> String:
	return AppPaths.jo_dir()

static func _current_dir() -> String:
	return AppPaths.current_dir()

static func _home_dir() -> String:
	return AppPaths.home_dir()

## The user's default.json inside the discovered .jo directory ("" when absent).
static func user_config_path() -> String:
	var dir := jo_dir()
	if dir.is_empty():
		return ""
	var p := dir.path_join("default.json")
	return p if FileAccess.file_exists(p) else ""

static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed

static func _deep_merge_into(base: Dictionary, over: Dictionary) -> void:
	for key in over.keys():
		var ov: Variant = over[key]
		if ov is Dictionary and base.has(key) and (base[key] is Dictionary):
			_deep_merge_into(base[key], ov)
		else:
			base[key] = ov

## Required settings must be defined after the merge; anything missing aborts
## startup instead of running half-configured.
func _validate_required() -> bool:
	var missing: Array = []
	if not config.has("settings"):
		missing.append_array(REQUIRED_SETTING_KEYS)
	else:
		for key in REQUIRED_SETTING_KEYS:
			var v: Variant = config.settings.get(key, null)
			if v == null or String(v).is_empty():
				missing.append("settings.%s" % key)
		var folders: Variant = config.settings.get("folders", null)
		if not (folders is Dictionary) \
				or String(folders.get("image", "")).is_empty() \
				or String(folders.get("audio", "")).is_empty():
			missing.append("settings.folders.image/audio")
	var pid := String(config.settings.get("active_provider", "")) if config.has("settings") else ""
	if not config.has("ai_models"):
		missing.append("providers")
	else:
		var pc: Variant = config.ai_models.get(pid, null)
		if not (pc is Dictionary) \
				or String(pc.get("api_endpoint", "")).is_empty() \
				or String(pc.get("model", "")).is_empty():
			missing.append("providers.%s" % pid)
	if not missing.is_empty():
		push_error("JO: undefined required settings: %s" % ", ".join(missing))
		_fail_fast("configuration incomplete")
		return false
	return true

func _fail_fast(reason: String) -> void:
	push_error("JO: %s — aborting startup" % reason)
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		(ml as SceneTree).quit(1)

## Resolve a folder reference from config. Absolute schemes (res://, user://,
## leading "/") pass through; relative references resolve against the .jo home
## (CWD/.jo when no .jo exists), so "./Pictures" means ".jo/Pictures" and
## "../defaults/skills" reaches out of .jo.
func resolve_folder(ref: String) -> String:
	var v := ref.strip_edges()
	if v.is_empty():
		return ""
	if v.begins_with("res://") or v.begins_with("user://") or v.begins_with("/"):
		return v
	var base := jo_dir()
	if base.is_empty():
		var cwd := _current_dir()
		base = cwd.path_join(".jo") if not cwd.is_empty() else "user://"
	return base.path_join(v).simplify_path()

## The skills folder, resolved from the config's relative reference
## (e.g. "./skills" → ".jo/skills", where the user's skills live).
func get_skills_path() -> String:
	return resolve_folder(String(get_setting("skills_path", "./skills")))

# Unified schema (config/default.json): top-level "config" holds connection info
# (provider url + bearer) and "settings" holds the flat settings the app reads.
# Fold "config" into the legacy "ai_models" shape so the rest of the app works,
# and remember the raw document so the working-agent file can be written back.
var unified_document := {}

func _ingest_unified_config() -> void:
	unified_document = config.duplicate(true)
	# New unified schema: top-level "providers" map. Each entry:
	# { api_endpoint, api_mode, api_auth, enabled, model }.
	# Fold into the legacy "ai_models" shape the rest of the app reads.
	if config.has("providers"):
		var providers: Dictionary = config.get("providers", {})
		if not config.has("ai_models"):
			config["ai_models"] = {}
		var first_enabled := ""
		for pid in providers.keys():
			var pc: Variant = providers[pid]
			if not (pc is Dictionary):
				continue
			config.ai_models[String(pid)] = {
				"enabled": bool(pc.get("enabled", false)),
				"api_endpoint": String(pc.get("api_endpoint", "")),
				"api_mode": String(pc.get("api_mode", "openai")),
				"api_auth": String(pc.get("api_auth", "")),
				"model": String(pc.get("model", "")),
			}
			# Auth-dance fields carried through for the 401 capture flow.
			for extra in ["auth_url", "token_url", "client_id"]:
				if pc.has(extra):
					config.ai_models[String(pid)][extra] = String(pc.get(extra))
			if first_enabled.is_empty() and bool(pc.get("enabled", false)):
				first_enabled = String(pid)
		if not first_enabled.is_empty():
			config.ai_models["default_provider"] = first_enabled
		config.erase("providers")
	if not config.has("config"):
		return
	var conn: Dictionary = config.get("config", {})
	if not conn.has("provider"):
		return
	var provider := conn.get("provider", {})
	var provider_id := String(provider.get("id", "quadra"))
	if not config.has("ai_models"):
		config["ai_models"] = {}
	config.ai_models["default_provider"] = provider_id
	config.ai_models[provider_id] = {
		"enabled": true,
		"api_endpoint": String(provider.get("url", "")),
		"api_key": _resolve_bearer(String(provider.get("bearer", ""))),
		"model": String(config.get("settings", {}).get("active_model", "")),
	}
	# Drop the unified "config" block; the app reads ai_models + settings.
	config.erase("config")

# Resolve "${env.VAR_NAME}" references against the environment.
func _resolve_bearer(spec: String) -> String:
	var value := spec.strip_edges()
	if value.begins_with("${env.") and value.ends_with("}"):
		return OS.get_environment(value.trim_prefix("${env.").trim_suffix("}"))
	return value

func save_config(config_path: String = "") -> bool:
	if config_path.is_empty():
		config_path = _default_save_path()
	var snapshot: Dictionary = config.duplicate(true)
	_strip_api_keys_from_config(snapshot)
	# Preserve the unified document shape (id + config.provider) when writing back.
	if not unified_document.is_empty():
		snapshot["id"] = unified_document.get("id", "")
		if unified_document.has("config"):
			snapshot["config"] = unified_document.get("config", {})
		# Keep the raw schema sections that ingest folds into ai_models, so
		# saves never degrade the file back to the legacy shape.
		for key in ["providers", "themes", "web_links"]:
			if unified_document.has(key):
				snapshot[key] = unified_document.get(key)
	snapshot.erase("ai_models")
	var file := FileAccess.open(config_path, FileAccess.WRITE)
	if file == null:
		push_error("JO: could not save config to %s" % config_path)
		return false
	file.store_string(JSON.stringify(snapshot, "\t"))
	file.close()
	return true

## Saves go to the discovered user config, or create CWD/.jo/default.json.
func _default_save_path() -> String:
	if not user_config_file.is_empty():
		return user_config_file
	var dir := jo_dir()
	if dir.is_empty():
		var cwd := _current_dir()
		dir = cwd.path_join(".jo") if not cwd.is_empty() else "user://"
		if not DirAccess.dir_exists_absolute(dir):
			DirAccess.make_dir_recursive_absolute(dir)
	return dir.path_join("default.json")

func _migrate_legacy_config() -> void:
	if config.has("ai_models"):
		var models: Dictionary = config.ai_models
		for provider_id in models.keys():
			var provider_cfg: Variant = models[provider_id]
			if not (provider_cfg is Dictionary):
				continue
			if not provider_cfg.has("model"):
				provider_cfg["model"] = _default_model_for_provider(String(provider_id))
	
	if not config.has("settings"):
		config["settings"] = {}
	
	var settings: Dictionary = config.settings
	if not settings.has("context_depth"):
		settings["context_depth"] = "intermediate"
	if not settings.has("bootstrap_context_mode"):
		settings["bootstrap_context_mode"] = "minimal"
	if not settings.has("agent_max_steps"):
		settings["agent_max_steps"] = 24
	if not settings.has("agent_step_extension"):
		settings["agent_step_extension"] = 12
	if not settings.has("max_response_retries"):
		settings["max_response_retries"] = 3
	if not settings.has("active_skill"):
		settings["active_skill"] = "ai"
	if not settings.has("active_provider"):
		settings["active_provider"] = get_default_provider()
	if not settings.has("active_model"):
		var active_provider: String = String(settings.get("active_provider", get_default_provider()))
		settings["active_model"] = String(get_provider_config(active_provider).get("model", _default_model_for_provider(active_provider)))
	if not settings.has("skills_path"):
		settings["skills_path"] = "./skills"
	elif String(settings.get("skills_path", "")) in ["res://config/skills", "res://defaults/skills", "res://skills"]:
		# Migrate legacy absolute skill paths to the .jo-relative reference.
		settings["skills_path"] = "./skills"
	if not settings.has("enable_vision"):
		settings["enable_vision"] = true
	if not settings.has("enable_project_index"):
		settings["enable_project_index"] = true
	if not settings.has("index_on_startup"):
		settings["index_on_startup"] = true
	if not settings.has("index_auto_sync"):
		settings["index_auto_sync"] = true
	if not settings.has("index_max_age_hours"):
		settings["index_max_age_hours"] = 24
	if not settings.has("enable_semantic_index"):
		settings["enable_semantic_index"] = true
	if not settings.has("semantic_index_on_sync"):
		settings["semantic_index_on_sync"] = true
	if not settings.has("embedding_provider"):
		settings["embedding_provider"] = "ollama"
	if not settings.has("embedding_model"):
		settings["embedding_model"] = "nomic-embed-text"
	if not settings.has("embedding_endpoint"):
		settings["embedding_endpoint"] = ""
	if not settings.has("semantic_max_chunks"):
		settings["semantic_max_chunks"] = 400
	if not settings.has("semantic_chunk_size"):
		settings["semantic_chunk_size"] = 1200
	if not settings.has("semantic_min_score"):
		settings["semantic_min_score"] = 0.32
	if not settings.has("enable_docs_index"):
		settings["enable_docs_index"] = true
	if not settings.has("docs_max_entries"):
		settings["docs_max_entries"] = 600
	if not settings.has("docs_godot_class_limit"):
		settings["docs_godot_class_limit"] = 350
	if not settings.has("docs_max_md_chars"):
		settings["docs_max_md_chars"] = 8000
	if not settings.has("docs_md_chunk_size"):
		settings["docs_md_chunk_size"] = 1400
	if not settings.has("ui_language"):
		settings["ui_language"] = "auto"
	if not settings.has("enable_web_search"):
		settings["enable_web_search"] = true
	if not settings.has("web_search_provider"):
		settings["web_search_provider"] = "serper"
	if not settings.has("web_search_max_results"):
		settings["web_search_max_results"] = 8
	if not settings.has("enable_native_tool_calling"):
		settings["enable_native_tool_calling"] = true
	if not settings.has("skills_tool_offering"):
		settings["skills_tool_offering"] = true

func _migrate_api_keys_to_secrets() -> void:
	if secrets_manager == null or not config.has("ai_models"):
		return
	var imported: Dictionary = {}
	for provider_id in PROVIDER_IDS:
		var provider_cfg: Variant = config.ai_models.get(provider_id)
		if not provider_cfg is Dictionary:
			continue
		var legacy_key: String = String(provider_cfg.get("api_key", "")).strip_edges()
		if legacy_key.is_empty():
			continue
		imported[provider_id] = legacy_key
		provider_cfg.erase("api_key")
	if imported.is_empty():
		return
	secrets_manager.import_plaintext_keys(imported)
	save_config()

func _strip_api_keys_from_config(root: Dictionary) -> void:
	if not root.has("ai_models"):
		return
	for provider_id in root.ai_models.keys():
		var provider_cfg: Variant = root.ai_models[provider_id]
		if provider_cfg is Dictionary:
			provider_cfg.erase("api_key")

func _default_model_for_provider(provider_id: String) -> String:
	match provider_id:
		"default", "quadra":
			return "ai/assistant"
		_:
			return "default"

func get_setting(key: String, default_value = null):
	if config.has("settings") and config.settings.has(key):
		return config.settings[key]
	return default_value

func set_setting(key: String, value) -> void:
	if not config.has("settings"):
		config["settings"] = {}
	config.settings[key] = value
	save_config()

func get_provider_config(provider_id: String) -> Dictionary:
	if not config.has("ai_models") or not config.ai_models.has(provider_id):
		return {}
	var raw: Variant = config.ai_models[provider_id]
	if not (raw is Dictionary):
		# e.g. the "default_provider" marker string living in ai_models.
		return {}
	var provider_cfg: Dictionary = raw.duplicate(true)
	provider_cfg["api_key"] = get_provider_api_key(provider_id)
	return provider_cfg

func get_provider_api_key(provider_id: String) -> String:
	if secrets_manager == null:
		return ""
	return String(secrets_manager.get_api_key(provider_id))

func set_provider_config(provider_id: String, provider_config: Dictionary) -> void:
	if not config.has("ai_models"):
		config["ai_models"] = {}
	var copy: Dictionary = provider_config.duplicate(true)
	if copy.has("api_key") and secrets_manager != null:
		secrets_manager.set_api_key(provider_id, String(copy.get("api_key", "")))
		copy.erase("api_key")
	config.ai_models[provider_id] = copy
	save_config()

func is_provider_enabled(provider_id: String) -> bool:
	var provider_cfg := get_provider_config(provider_id)
	return provider_cfg.get("enabled", false)

func get_default_provider() -> String:
	if config.has("ai_models"):
		return String(config.ai_models.get("default_provider", "default"))
	return "default"

func get_enabled_providers() -> Array[String]:
	var enabled: Array[String] = []
	# Schema-driven: any provider entry in ai_models (new "providers" schema
	# included), falling back to the legacy constant list.
	var seen: Dictionary = {}
	if config.has("ai_models"):
		for provider_id in config.ai_models.keys():
			if get_provider_config(String(provider_id)).is_empty():
				continue
			seen[provider_id] = true
			if is_provider_enabled(String(provider_id)):
				enabled.append(String(provider_id))
	if enabled.is_empty():
		for provider_id in PROVIDER_IDS:
			if is_provider_enabled(provider_id):
				enabled.append(provider_id)
	return enabled

func get_active_model_selection() -> Dictionary:
	var provider_id: String = String(get_setting("active_provider", get_default_provider()))
	# A stale id with no matching config falls back to the default provider
	# so the UI never points at an empty config.
	if provider_id.is_empty() or get_provider_config(provider_id).is_empty():
		provider_id = get_default_provider()
	var model_id: String = String(get_setting("active_model", ""))
	if model_id.is_empty():
		model_id = String(get_provider_config(provider_id).get("model", _default_model_for_provider(provider_id)))
	return {"provider_id": provider_id, "model_id": model_id}

# Map a model id to the provider that serves it (searches every configured
# provider, enabled or not). Returns "" when nothing matches — used by the
# skill frontmatter "model" field to resolve a bare model id to a provider.
func resolve_provider_for_model(model_id: String) -> String:
	var target: String = model_id.strip_edges()
	if target.is_empty() or not config.has("ai_models"):
		return ""
	for provider_id in config.ai_models.keys():
		var pid := String(provider_id)
		if String(get_provider_config(pid).get("model", "")) == target:
			return pid
	return ""

func set_active_model_selection(provider_id: String, model_id: String) -> void:
	if provider_id.strip_edges().is_empty() or model_id.strip_edges().is_empty():
		return
	if not config.has("settings"):
		config["settings"] = {}
	config.settings["active_provider"] = provider_id
	config.settings["active_model"] = model_id
	save_config()

func get_provider_label(provider_id: String) -> String:
	return String(PROVIDER_LABELS.get(provider_id, provider_id))

const WEB_SEARCH_PROVIDERS := ["serper", "brave"]

func get_web_search_api_key(provider_id: String) -> String:
	if secrets_manager == null:
		return ""
	return String(secrets_manager.get_api_key(provider_id)).strip_edges()

func set_web_search_api_key(provider_id: String, api_key: String) -> void:
	if secrets_manager == null:
		return
	secrets_manager.set_api_key(provider_id, api_key)

func is_web_search_api_key_from_env(provider_id: String) -> bool:
	if secrets_manager == null:
		return false
	return secrets_manager.is_api_key_from_env(provider_id)

func get_web_search_api_key_env_var(provider_id: String) -> String:
	if secrets_manager == null:
		return "JO_API_KEY_%s" % provider_id.to_upper()
	return secrets_manager.get_env_var_name(provider_id)
