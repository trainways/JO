extends Node
## Mic capture — the device leg of the voice loop.
##
## Godot pipes the microphone through an AudioStreamPlayer playing an
## AudioStreamMicrophone, routed to a (muted) bus that carries an
## AudioEffectCapture. Without that player the capture taps silence. We drain
## the capture each poll to:
##  - compute an RMS level (0..1) for the VAD + the spectrum analyser, and
##  - accumulate mono samples into a segment ring that slices into a WAV
##    (mono PCM16) for the STT door.
##
## Degrades gracefully: no mic / permission → `capture_failed` with a named
## reason; the session disables voice and the settings mic-test surfaces it.

signal level(value: float)          # 0..1 meter, every poll while open
signal segment_ready(wav: PackedByteArray)
signal capture_failed(code: String, detail: String)

const BUS_NAME := "JOVoiceCapture"

var _capture: AudioEffectCapture = null
var _bus_index := -1
var _capture_effect_idx := -1
var _mic_player: AudioStreamPlayer = null
var _open := false
var _segment_active := false
var _samples := PackedFloat32Array()   # mono float samples for the ring
var _sample_rate := 48000

func is_open() -> bool:
	return _open

## Open the mic. Returns false (and emits capture_failed) if unavailable.
func start() -> bool:
	if _open:
		return true
	if AudioServer.get_input_device_list().is_empty():
		capture_failed.emit("no_device", "no input device found")
		return false
	if AudioServer.set_input_device_active(true) != OK:
		capture_failed.emit("permission", "microphone could not be activated — check the system mic permission")
		return false
	_bus_index = _ensure_muted_bus()
	if _bus_index < 0:
		capture_failed.emit("bus", "could not create the capture bus")
		return false
	_capture = AudioEffectCapture.new()
	# Buffer length is in SECONDS and must be set before the effect initialises.
	_capture.set_buffer_length(1.0)
	_capture_effect_idx = AudioServer.get_bus_effect_count(_bus_index)
	AudioServer.add_bus_effect(_bus_index, _capture)
	# Pipe the mic INTO the bus: a player running AudioStreamMicrophone. This is
	# what actually feeds audio to the capture — without it we read silence.
	_mic_player = AudioStreamPlayer.new()
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = AudioServer.get_bus_name(_bus_index)
	add_child(_mic_player)
	_mic_player.play()
	var rate := AudioServer.get_input_mix_rate()
	_sample_rate = rate if rate > 0 else 48000
	_open = true
	return true

func stop() -> void:
	if not _open:
		return
	_open = false
	_segment_active = false
	_samples = PackedFloat32Array()
	if _mic_player != null:
		_mic_player.stop()
		_mic_player.queue_free()
		_mic_player = null
	if _capture != null and _bus_index >= 0 and _capture_effect_idx >= 0:
		AudioServer.remove_bus_effect(_bus_index, _capture_effect_idx)
	_capture = null
	_capture_effect_idx = -1
	AudioServer.set_input_device_active(false)

## A muted bus carrying the capture effect. Muted so the child never hears
## themselves; AudioEffectCapture still taps the audio flowing through it.
func _ensure_muted_bus() -> int:
	var idx := AudioServer.get_bus_index(BUS_NAME)
	if idx < 0:
		idx = AudioServer.get_bus_count()
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_NAME)
	AudioServer.set_bus_mute(idx, true)
	return idx

## Poll the capture buffer. Call from _process while open.
func poll() -> void:
	if not _open or _capture == null:
		return
	var avail := _capture.get_frames_available()
	if avail <= 0:
		# Quiet room (or mic not yet flowing) — not fatal, just a zero level.
		level.emit(0.0)
		return
	var frames := _capture.get_buffer(avail)
	var sum := 0.0
	var count := 0
	for i in frames.size():
		var f := frames[i]
		# Stereo pairs; average to a mono meter sample.
		var mono := (f.x + f.y) * 0.5
		sum += mono * mono
		count += 1
		if _segment_active:
			_samples.append(mono)
	var rms := sqrt(sum / maxf(1.0, float(count))) if count > 0 else 0.0
	# Meter currency 0..1 (a little headroom for loud voices).
	level.emit(clampf(rms * 3.0, 0.0, 1.0))

## Begin a capture segment (press / wake). Clears the ring.
func begin_segment() -> void:
	_segment_active = true
	_samples = PackedFloat32Array()

## End the segment and emit the WAV (mono PCM16 at the capture rate).
func end_segment() -> void:
	if not _segment_active:
		return
	_segment_active = false
	segment_ready.emit(_encode_wav())
	_samples = PackedFloat32Array()

func is_segment_active() -> bool:
	return _segment_active

## Encode the ring as a mono PCM16 WAV. The header rate matches the actual
## capture rate so the clip plays at the right speed for the STT door.
func _encode_wav() -> PackedByteArray:
	var n := _samples.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := clampf(_samples[i], -1.0, 1.0)
		var v := int(round(s * 32767.0))
		if v < -32768:
			v = -32768
		if v > 32767:
			v = 32767
		data.encode_s16(i * 2, v)
	var rate := _sample_rate
	var out := PackedByteArray()
	out.append_array("RIFF".to_ascii_buffer())
	out.append_array(_le32(36 + data.size()))
	out.append_array("WAVE".to_ascii_buffer())
	out.append_array("fmt ".to_ascii_buffer())
	out.append_array(_le32(16))
	out.append_array(_le16(1))                # PCM
	out.append_array(_le16(1))                # mono
	out.append_array(_le32(rate))
	out.append_array(_le32(rate * 2))         # byte rate
	out.append_array(_le16(2))                # block align
	out.append_array(_le16(16))               # bits
	out.append_array("data".to_ascii_buffer())
	out.append_array(_le32(data.size()))
	out.append_array(data)
	return out

func _le16(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2)
	b.encode_s16(0, v)
	return b

func _le32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_s32(0, v)
	return b
