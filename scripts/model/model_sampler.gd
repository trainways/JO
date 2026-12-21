extends RefCounted

## Generic structured sampling — isolated from the chat query path by design
## (its own request, no tools / agent loop / response evaluation), extracted
## verbatim from ai_model_handler.gd during the decomposition. Calls are
## queued, so they can be requested back-to-back safely. Uses the active model
## selection for provider + model. Shared URL/header/extraction helpers live
## in model_client as statics.

const ModelClient := preload("res://scripts/model/model_client.gd")

const SAMPLE_SYSTEM_PROMPT := (
	"You are a precise data-extraction assistant. Respond with a single valid "
	+ "JSON object and nothing else — no prose, no code fences."
)

var config_manager: RefCounted = null
var _owner: Node = null

var _sample_http: HTTPRequest = null
var _sample_queue: Array = []
var _sample_busy := false
var _sample_callback := Callable()

func setup(owner: Node, p_config_manager: RefCounted) -> void:
	_owner = owner
	config_manager = p_config_manager

func sample_json(prompt: String, context_messages: Array = [], callback: Callable = Callable()) -> void:
	_sample_queue.append({"prompt": prompt, "context": context_messages, "callback": callback})
	if not _sample_busy:
		_process_next_sample()

func _process_next_sample() -> void:
	if _sample_queue.is_empty():
		_sample_busy = false
		return
	_sample_busy = true
	var item: Dictionary = _sample_queue.pop_front()
	_sample_callback = item.get("callback", Callable())
	var selection: Dictionary = config_manager.get_active_model_selection() if config_manager else {}
	var provider_id: String = String(selection.get("provider_id", ""))
	var provider_cfg: Dictionary = config_manager.get_provider_config(provider_id) if config_manager else {}
	if provider_cfg.is_empty():
		_finish_sample({}, "no provider")
		return
	var messages: Array = []
	for m in item.get("context", []):
		if m is Dictionary:
			messages.append(m)
	messages.append({"role": "user", "content": String(item.get("prompt", ""))})
	var model_name := String(selection.get("model_id", ""))
	if model_name.is_empty():
		model_name = String(provider_cfg.get("model", "default"))
	var payload := {
		"model": model_name,
		"temperature": 0.2,
		"messages": ModelClient.prepend_system_message(SAMPLE_SYSTEM_PROMPT, messages),
	}
	if _sample_http == null:
		_sample_http = HTTPRequest.new()
		_owner.add_child(_sample_http)
		_sample_http.request_completed.connect(_on_sample_completed)
	var err := _sample_http.request(
		ModelClient.build_url(provider_id, provider_cfg),
		ModelClient.build_headers(provider_id, provider_cfg),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_finish_sample({}, "request failed")

func _on_sample_completed(result: int, _response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_finish_sample({}, "network")
		return
	_finish_sample(ModelClient.parse_json_object(ModelClient.extract_response_text(JSON.parse_string(body.get_string_from_utf8()))), "")

func _finish_sample(data: Dictionary, error: String) -> void:
	var cb := _sample_callback
	_sample_callback = Callable()
	if cb.is_valid():
		cb.call(data, error)
	_process_next_sample()