extends RefCounted
## The utterance FSM — a port of the iq-voice `fsm` law.
##
## `Idle → Listen → Capture → Roundtrip → Speak`, with barge-in and the
## 29 s window cap. PURE transitions: no clock, no bytes, no IO. The session
## pumps Inputs (VAD verdicts, ticks with a caller-declared now_ms, transport
## results) and executes returned Effects. Every phase derives a readable name.
##
## Laws kept:
##  - The WINDOW is data (`window_cap_ms`, default 29000 — a hair under the
##    30 s refusal the transcription door honors).
##  - Roundtrips carry an EPOCH: every POST is stamped; an answer whose epoch
##    is not the current one is STALE and ignored (never double-answers).
##  - Illegal inputs for the phase are IGNORED, never resurrect a capture.

enum Phase { IDLE, LISTEN, CAPTURE, ROUNDTRIP, SPEAK }
enum Effect { OPEN_CAPTURE, POST, SPEAK, FLUSH_SPEAK, CLOSE_CAPTURE }

const WINDOW_CAP_MS := 29000

var phase: int = Phase.IDLE
var speak_enabled := false   # transcript-only until the speech door lands
var barge_in := true         # a speech verdict may interrupt playback
var window_cap_ms := WINDOW_CAP_MS
var _capture_started_ms := 0
var _epoch := 0

func epoch() -> int:
	return _epoch

func reset() -> void:
	phase = Phase.IDLE
	_epoch += 1
	_capture_started_ms = 0

## One step. Returns an Effect int, or -1 for "no effect".
func handle(input: Dictionary, now_ms: int) -> int:
	var kind := String(input.get("kind", ""))
	match phase:
		Phase.IDLE:
			if kind == "press":
				phase = Phase.LISTEN
				return Effect.OPEN_CAPTURE
		Phase.LISTEN:
			if kind == "speech":
				phase = Phase.CAPTURE
				_capture_started_ms = now_ms
				return -1
		Phase.CAPTURE:
			if kind == "endpoint":
				return _post(false)
			if kind == "tick":
				if now_ms - _capture_started_ms >= window_cap_ms:
					return _post(true)
				return -1
		Phase.ROUNDTRIP:
			if kind == "transcript_ok" and int(input.get("epoch", -1)) == _epoch:
				if speak_enabled:
					phase = Phase.SPEAK
					return Effect.SPEAK
				phase = Phase.IDLE
				return Effect.CLOSE_CAPTURE
			if kind == "transcript_err" and int(input.get("epoch", -1)) == _epoch:
				phase = Phase.IDLE
				return Effect.CLOSE_CAPTURE
		Phase.SPEAK:
			if kind == "speak_done":
				phase = Phase.IDLE
				return Effect.CLOSE_CAPTURE
			if kind == "speech" and barge_in:
				phase = Phase.CAPTURE
				_capture_started_ms = now_ms
				return Effect.FLUSH_SPEAK
		_:
			pass
	# Cancel from any live phase; aging the epoch makes stale answers structural.
	if kind == "cancel" and phase != Phase.IDLE:
		phase = Phase.IDLE
		_epoch += 1
		return Effect.CLOSE_CAPTURE
	return -1

## Feed a VAD verdict pair (state + endpoint) directly.
func feed_vad(state: int, endpoint: bool, now_ms: int) -> int:
	if endpoint:
		return handle({"kind": "endpoint"}, now_ms)
	if state == 1:  # VoiceVad.State.SPEECH
		return handle({"kind": "speech"}, now_ms)
	return -1

func _post(forced: bool) -> int:
	phase = Phase.ROUNDTRIP
	_epoch += 1
	return Effect.POST
