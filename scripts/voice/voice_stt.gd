extends RefCounted
## The STT door — OpenAI-compatible transcription client.
##
## Wire contract (the OpenAI `/audio/transcriptions` shape): POST multipart
## form-data with a `model` field and a `file` field carrying a canonical WAV;
## the door answers `{"text": …}`. Sent via `HTTPRequest.request_raw` so the
## binary WAV body survives byte-for-byte.
##
## Fault taxonomy (named, never laundered — the iq-voice law):
##  - transport:  connect/read/timeout (the wire underneath the door).
##  - config:     the position is unmounted/unarmed (404 family) — retrying
##                changes nothing.
##  - refused:    the door answered with a non-2xx; status preserved verbatim.
##  - envelope:   a 2xx whose body was not `{"text": <string>}`.
## Transient families (429, warm-up) are retryable; config truths are not.

signal transcript_ready(text: String)
signal transcript_failed(code: String, detail: String)

const BOUNDARY := "----JOVoice7MA4YWxkTrZu0gW"

var _http: HTTPRequest = null
var _base_url := ""
var _model := "whisper-1"
var _api_key := ""
var _pending := false
var _last_wav := PackedByteArray()

func setup(parent: Node) -> void:
	if _http != null:
		return
	_http = HTTPRequest.new()
	_http.timeout = 30.0
	parent.add_child(_http)
	_http.request_completed.connect(_on_completed)

func configure(base_url: String, model: String, api_key: String) -> void:
	_base_url = base_url
	_model = model if not model.is_empty() else "whisper-1"
	_api_key = api_key

func is_pending() -> bool:
	return _pending

## POST one canonical WAV clip. Async; resolves via transcript_ready /
## transcript_failed. Returns false if a request is already in flight.
func transcribe(wav: PackedByteArray) -> bool:
	if _http == null or _pending:
		return false
	if _base_url.is_empty():
		transcript_failed.emit("config", "")
		return false
	_last_wav = wav
	_pending = true
	var url := _base_url.trim_suffix("/") + "/audio/transcriptions"
	var headers := PackedStringArray([
		"Content-Type: multipart/form-data; boundary=" + BOUNDARY,
		"Accept: application/json",
	])
	if not _api_key.is_empty():
		headers.append("Authorization: Bearer " + _api_key)
	var body := _build_multipart(wav)
	var err := _http.request_raw(url, headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		_pending = false
		transcript_failed.emit("transport", "request could not start (%d)" % err)
		return false
	return true

func _build_multipart(wav: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var head := ("--%s\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\n%s\r\n" % [BOUNDARY, _model]).to_utf8_buffer()
	out.append_array(head)
	var file_head := ("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"voice.wav\"\r\nContent-Type: audio/wav\r\n\r\n" % BOUNDARY).to_utf8_buffer()
	out.append_array(file_head)
	out.append_array(wav)
	var tail := ("\r\n--%s--\r\n" % BOUNDARY).to_utf8_buffer()
	out.append_array(tail)
	return out

func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_pending = false
	if result != HTTPRequest.RESULT_SUCCESS:
		transcript_failed.emit("transport", "transport failure (result %d)" % result)
		return
	var text := body.get_string_from_utf8()
	# Non-2xx: the door's own words, preserved verbatim.
	if code < 200 or code >= 300:
		if code == 404:
			transcript_failed.emit("config", "asr-missing: transcription position unmounted (404)")
		else:
			transcript_failed.emit("refused", "door refused (%d): %s" % [code, text.left(200)])
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and parsed.has("text"):
		var t := String(parsed.get("text", ""))
		if t.is_empty():
			transcript_failed.emit("envelope", "door answered with an empty transcript")
		else:
			transcript_ready.emit(t)
	else:
		transcript_failed.emit("envelope", "door answered without a text envelope")

## Whether a fault merits a retry — WITH NAMING, never silence. Transient
## families (429, warm-up) are retryable; config truths and bad envelopes
## are not (retrying only burns the mic window).
static func is_retryable(code: String) -> bool:
	return code == "transport"
