extends Node
## The voice loop coordinator — the JO rider over the pure voice parts.
##
## Composes VoiceCapture (device) + VoiceVad (verdicts) + VoiceFsm (utterance
## machine) + VoiceWake (keyword gate) + VoiceStt (OpenAI door), and executes
## the FSM's Effects against the device. Two interaction modes:
##
##  - ONE-SHOT (speech icon): press → Listen → Capture → Roundtrip → the
##    transcript is offered to the composer (no wake word; explicit press).
##  - TALK (toggle): the mic stays open; an utterance is transcribed and, if it
##    carries the wake word ("hey"), the remainder is sent as a message. Barge-in:
##    a speech verdict during playback flushes it and captures afresh.
##
## Epoch discipline lives in the FSM; this rider only pumps inputs and runs
## effects. Levels surface for the spectrum analyser; phase surfaces for the UI.

signal level(value: float)                 # 0..1 meter (spectrum analyser)
signal phase_changed(phase: int)           # VoiceFsm.Phase
signal listening_changed(active: bool)     # mic open + UI in voice mode
signal transcript(text: String)            # a completed utterance's text
signal wake_matched(text: String)          # talk-mode wake fired
signal failed(code: String, detail: String)
signal speak_started()
signal speak_finished()

const Phase := preload("res://scripts/voice/voice_fsm.gd")
const Vad := preload("res://scripts/voice/voice_vad.gd")

var capture: Node = null
var vad: RefCounted = null
var fsm: RefCounted = null
var wake: RefCounted = null
var stt: RefCounted = null

var mode := "off"            # "off" | "oneshot" | "talk"
var speak_enabled := false   # transcript-only until a speech door lands
var barge_in := true

var _level_smooth := 0.0
var _epoch_at_post := -1

func setup(capture_node: Node, vad_obj: RefCounted, fsm_obj: RefCounted, wake_obj: RefCounted, stt_obj: RefCounted) -> void:
	capture = capture_node
	vad = vad_obj
	fsm = fsm_obj
	wake = wake_obj
	stt = stt_obj
	if stt != null:
		stt.transcript_ready.connect(_on_transcript)
		stt.transcript_failed.connect(_on_stt_failed)
	if capture != null:
		capture.segment_ready.connect(_on_segment)
		capture.capture_failed.connect(func(c: String, d: String) -> void: failed.emit(c, d))

## One-shot dictation: open the mic, wait for speech, capture, transcribe.
func start_oneshot() -> bool:
	if mode != "off":
		return false
	if capture == null or not capture.start():
		failed.emit("device", "microphone unavailable")
		return false
	mode = "oneshot"
	fsm.reset()
	vad.reset()
	_apply(handle_fsm({"kind": "press"}, _now()))
	listening_changed.emit(true)
	return true

## Talk mode: keep the mic open, wake-gated.
func start_talk() -> bool:
	if mode != "off":
		return false
	if capture == null or not capture.start():
		failed.emit("device", "microphone unavailable")
		return false
	mode = "talk"
	fsm.reset()
	vad.reset()
	# In talk mode we don't sit in Listen waiting for a press; we watch for
	# speech and transcribe utterances, wake-gating them.
	listening_changed.emit(true)
	return true

func stop() -> void:
	if mode == "off":
		return
	mode = "off"
	if capture != null and capture.is_open():
		capture.stop()
	if fsm != null:
		fsm.reset()
	if vad != null:
		vad.reset()
	listening_changed.emit(false)
	phase_changed.emit(Phase.Phase.IDLE)

func is_active() -> bool:
	return mode != "off"

func set_speak_enabled(v: bool) -> void:
	speak_enabled = v
	if fsm != null:
		fsm.speak_enabled = v

func set_barge_in(v: bool) -> void:
	barge_in = v
	if fsm != null:
		fsm.barge_in = v

func _now() -> int:
	return Time.get_ticks_msec()

## Pump the mic. Call every frame while active.
func _process(_delta: float) -> void:
	if mode == "off" or capture == null or not capture.is_open():
		return
	capture.poll()
	# level is emitted by capture.poll(); smooth + relay for the analyser.
	# (capture emits `level`; we also drive the FSM from VAD verdicts here.)

## Feed a captured level into VAD + FSM. Called by the shell on capture.level.
func feed_level(value: float) -> void:
	if mode == "off":
		return
	_level_smooth = lerpf(_level_smooth, value, 0.5)
	level.emit(_level_smooth)
	var verdict: Dictionary = vad.tick(value)
	var now := _now()
	if mode == "talk":
		_talk_verdict(verdict, now)
	else:
		var eff: int = fsm.feed_vad(verdict.state, verdict.endpoint, now)
		if eff >= 0:
			_apply(handle_result(eff, now))

func _talk_verdict(verdict: Dictionary, now: int) -> void:
	# Talk mode: begin a segment on the first speech, end it on the endpoint,
	# then transcribe + wake-gate. (The FSM press/capture path is the one-shot
	# route; talk mode drives the ring directly around the wake gate.)
	if int(verdict.get("state", 0)) == Vad.State.SPEECH:
		if not capture.is_segment_active():
			capture.begin_segment()
	if verdict.get("endpoint", false):
		if capture.is_segment_active():
			capture.end_segment()   # → _on_segment → transcribe

func _on_segment(wav: PackedByteArray) -> void:
	if stt == null:
		failed.emit("config", "no STT door")
		return
	_epoch_at_post = fsm.epoch()
	if not stt.transcribe(wav):
		# Already pending or refused to start.
		pass

func _on_transcript(text: String) -> void:
	var now := _now()
	if mode == "talk":
		# Wake-gate: only utterances carrying the wake word become messages.
		if wake != null and wake.matches(text):
			var rest := _strip_wake(text)
			wake_matched.emit(text)
			if not rest.is_empty():
				transcript.emit(rest)
			else:
				transcript.emit("")   # bare "hey" — acknowledged, await command
		else:
			transcript.emit("")   # no wake — ignore the utterance
	else:
		transcript.emit(text)
	# Close the roundtrip in the FSM (one-shot path).
	var eff: int = fsm.handle({"kind": "transcript_ok", "epoch": _epoch_at_post}, now)
	if eff >= 0:
		_apply(handle_result(eff, now))
	if mode == "oneshot":
		stop()

func _on_stt_failed(code: String, detail: String) -> void:
	failed.emit(code, detail)
	var eff: int = fsm.handle({"kind": "transcript_err", "epoch": _epoch_at_post}, _now())
	if eff >= 0:
		_apply(handle_result(eff, _now()))
	if mode == "oneshot":
		stop()

func _strip_wake(text: String) -> String:
	# Remove a leading/trailing wake word; return the remainder as the command.
	var lowered := text.to_lower()
	for w in (wake.words if wake != null else []):
		var idx := lowered.find(String(w))
		if idx >= 0:
			var before := text.substr(0, idx)
			var after := text.substr(idx + String(w).length())
			var rest := (before + " " + after).strip_edges()
			# Collapse leftover whitespace/punctuation around the removed word.
			return rest.strip_edges()
	return text.strip_edges()

func handle_fsm(input: Dictionary, now: int) -> int:
	var eff: int = fsm.handle(input, now)
	if eff >= 0:
		phase_changed.emit(fsm.phase)
	return eff

func handle_result(eff: int, _now: int) -> int:
	return eff

func _apply(eff: int) -> void:
	match eff:
		Phase.Effect.OPEN_CAPTURE:
			if capture != null:
				capture.begin_segment()
		Phase.Effect.POST:
			if capture != null and capture.is_segment_active():
				capture.end_segment()   # → _on_segment → stt
		Phase.Effect.SPEAK:
			speak_started.emit()
			# TTS door lands later; until then, completion is immediate.
			speak_finished.emit()
		Phase.Effect.FLUSH_SPEAK:
			speak_finished.emit()
		Phase.Effect.CLOSE_CAPTURE:
			if capture != null and capture.is_segment_active():
				capture.end_segment()
