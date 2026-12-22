extends RefCounted

# Fetches available models from enabled providers.

signal catalog_updated(entries: Array)
signal provider_models_updated(provider_id: String, entries: Array)
signal refresh_started()
signal refresh_finished()

var config_manager: RefCounted = null
var http_request: HTTPRequest = null

var entries: Array = []
var _jobs: Array = []
var _current_job: Dictionary = {}
var _is_refreshing: bool = false
# Per-provider /v1/models reachability from the latest refresh. Tracked
# separately from `entries` because a fallback entry is added even when the
# fetch FAILS — so a non-empty catalog does not mean the server answered.
var _reachable_providers := {}

func setup(owner: Node, config_mgr: RefCounted) -> void:
	config_manager = config_mgr
	if http_request != null:
		return
	http_request = HTTPRequest.new()
	owner.add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)

func is_refreshing() -> bool:
	return _is_refreshing

func get_entries() -> Array:
	return entries.duplicate(true)

func get_entries_for_provider(provider_id: String) -> Array:
	var result: Array = []
	for entry in entries:
		if entry is Dictionary and String(entry.get("provider_id", "")) == provider_id:
			result.append(entry)
	return result

## True when at least one provider's /v1/models answered the latest refresh —
## i.e. a working server is configured and reachable.
func any_provider_reachable() -> bool:
	for reachable in _reachable_providers.values():
		if bool(reachable):
			return true
	return false

func refresh_all() -> void:
	_jobs.clear()
	entries.clear()
	_reachable_providers.clear()
	_is_refreshing = true
	refresh_started.emit()
	
	# Schema-driven: queue whatever the config enables (new "providers"
	# schema included), falling back to the legacy constant list.
	var ids: Array = config_manager.get_enabled_providers()
	if ids.is_empty():
		ids = config_manager.PROVIDER_IDS
	for provider_id in ids:
		_queue_provider_job(String(provider_id))
	
	if _jobs.is_empty():
		_is_refreshing = false
		refresh_finished.emit()
		catalog_updated.emit(entries)
		return
	
	_run_next_job()

func refresh_provider(provider_id: String) -> void:
	_remove_provider_entries(provider_id)
	_queue_provider_job(provider_id)
	if _jobs.is_empty():
		provider_models_updated.emit(provider_id, get_entries_for_provider(provider_id))
		catalog_updated.emit(entries)
		return
	if not _is_refreshing:
		_is_refreshing = true
		refresh_started.emit()
	_run_next_job()

func _queue_provider_job(provider_id: String) -> void:
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id)
	if provider_cfg.is_empty():
		return
	
	# The provider lists models via base + /models (OpenAI-compatible).
	var mode: String = String(provider_cfg.get("api_mode", "")).strip_edges().to_lower()
	if mode == "openai":
		var models_url: String = _openai_models_url(provider_id, provider_cfg)
		if not models_url.is_empty():
			var openai_headers := PackedStringArray(["Accept: application/json"])
			var openai_key: String = String(provider_cfg.get("api_key", "")).strip_edges()
			if not openai_key.is_empty():
				openai_headers.append("Authorization: Bearer %s" % openai_key)
			_jobs.append({
				"provider_id": provider_id,
				"url": models_url,
				"method": HTTPClient.METHOD_GET,
				"headers": openai_headers
			})
			return
	
	_add_fallback_entry(provider_id, provider_cfg)

func _run_next_job() -> void:
	if _jobs.is_empty():
		_is_refreshing = false
		refresh_finished.emit()
		catalog_updated.emit(entries)
		return
	
	if http_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	
	_current_job = _jobs.pop_front()
	http_request.request(
		String(_current_job.get("url", "")),
		_current_job.get("headers", PackedStringArray()),
		int(_current_job.get("method", HTTPClient.METHOD_GET))
	)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var provider_id: String = String(_current_job.get("provider_id", ""))
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id)
	var body_text: String = body.get_string_from_utf8()
	var reachable := result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300
	_reachable_providers[provider_id] = reachable
	
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		push_warning("JO: could not list models for %s (HTTP %d)" % [provider_id, response_code])
		_add_fallback_entry(provider_id, provider_cfg)
	else:
		var parsed: Variant = JSON.parse_string(body_text)
		var models: Array = _parse_models(provider_id, parsed, provider_cfg, _current_job)
		if models.is_empty():
			_add_fallback_entry(provider_id, provider_cfg)
		else:
			for model_item in models:
				if model_item is Dictionary:
					_add_entry(
						provider_id,
						String(model_item.get("model_id", "")),
						model_item.get("capabilities", {}) if model_item.get("capabilities") is Dictionary else {}
					)
				else:
					_add_entry(provider_id, String(model_item))
	
	provider_models_updated.emit(provider_id, get_entries_for_provider(provider_id))
	_current_job = {}
	_run_next_job()

func _parse_models(provider_id: String, parsed: Variant, provider_cfg: Dictionary, job: Dictionary = {}) -> Array:
	var models: Array = []
	if parsed is Dictionary:
		for item in parsed.get("data", []):
			if item is Dictionary:
				var generic_id: String = String(item.get("id", ""))
				if _is_chat_model_id(provider_id, generic_id):
					models.append({"model_id": generic_id, "capabilities": {}})
	
	if models.is_empty():
		var fallback: String = String(provider_cfg.get("model", ""))
		if not fallback.is_empty():
			models.append({"model_id": fallback, "capabilities": {}})
	return models

func _is_chat_model_id(provider_id: String, model_id: String) -> bool:
	if model_id.is_empty():
		return false
	if "embed" in model_id or "tts" in model_id or "whisper" in model_id or "dall-e" in model_id:
		return false
	return true

func _add_entry(provider_id: String, model_id: String, capabilities: Dictionary = {}) -> void:
	if model_id.is_empty():
		return
	for entry in entries:
		if entry is Dictionary:
			if entry.get("provider_id") == provider_id and entry.get("model_id") == model_id:
				if not capabilities.is_empty():
					entry["capabilities"] = capabilities
				return
	entries.append({
		"provider_id": provider_id,
		"model_id": model_id,
		"label": model_id,
		"capabilities": capabilities.duplicate(true),
	})

func _add_fallback_entry(provider_id: String, provider_cfg: Dictionary) -> void:
	var model_id: String = String(provider_cfg.get("model", ""))
	if model_id.is_empty():
		model_id = "default"
	_add_entry(provider_id, model_id)

func _remove_provider_entries(provider_id: String) -> void:
	var filtered: Array = []
	for entry in entries:
		if entry is Dictionary and String(entry.get("provider_id", "")) != provider_id:
			filtered.append(entry)
	entries = filtered

func _openai_models_url(provider_id: String, provider_cfg: Dictionary) -> String:
	var endpoint: String = String(provider_cfg.get("api_endpoint", "")).strip_edges().trim_suffix("/")
	if endpoint.is_empty():
		return ""
	if endpoint.ends_with("/chat/completions"):
		return endpoint.replace("/chat/completions", "/models")
	if endpoint.ends_with("/completions"):
		return endpoint.replace("/completions", "/models")
	if endpoint.ends_with("/messages"):
		return ""
	if endpoint.ends_with("/models"):
		return endpoint
	if endpoint.ends_with("/v1"):
		return "%s/models" % endpoint
	return "%s/v1/models" % endpoint
