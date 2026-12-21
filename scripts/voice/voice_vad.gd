extends RefCounted
## Energy VAD — a port of the iq-voice calibration law (ux `inference.ts`).
##
## Pure: no clock, no IO, no nodes. Levels are the same 0..1 meter currency the
## mic meter emits. Precedence: explicit tune > measured floor > shipped
## defaults. Hysteresis via open/close thresholds; the endpoint fires after
## `silence_hold` consecutive close frames once speech has begun.
##
## Defaults are the shipped ones: open 0.12, close 0.06, min_speech 3,
## silence_hold 48 (ticks).

const DEF_OPEN := 0.12
const DEF_CLOSE := 0.06
const DEF_MIN_SPEECH := 3
const DEF_SILENCE_HOLD := 48

enum State { IDLE, SPEECH }

var open_thresh := DEF_OPEN
var close_thresh := DEF_CLOSE
var min_speech := DEF_MIN_SPEECH
var silence_hold := DEF_SILENCE_HOLD

var _in_speech := false
var _open_run := 0
var _close_run := 0
var _floor := 0.0

## Apply the measured noise floor: speech must clear it 4x, silence counts
## below 2.5x (the iq-voice floor-scaling law). Tune wins over floor.
func set_floor(floor_value: float) -> void:
	_floor = floor_value if is_zero_approx(floor_value) == false and floor_value > 0.0 else 0.0
	if _floor > 0.0:
		open_thresh = maxf(DEF_OPEN, _floor * 4.0)
		close_thresh = minf(DEF_CLOSE, _floor * 2.5)

## Explicit user tune (settings sliders) — wins over the floor.
func set_tune(open_value: float, close_value: float) -> void:
	open_thresh = clampf(open_value, 0.01, 1.0)
	close_thresh = clampf(close_value, 0.01, maxf(0.01, open_thresh - 0.02))

func reset() -> void:
	_in_speech = false
	_open_run = 0
	_close_run = 0

## One judgement. Returns {state: "speech"|"idle", endpoint: bool}. The endpoint
## flag WINS the pair (a post-speech silence run closes the utterance).
func tick(level: float) -> Dictionary:
	var endpoint := false
	if not _in_speech:
		if level > open_thresh:
			_open_run += 1
			_close_run = 0
			if _open_run >= min_speech:
				_in_speech = true
				_open_run = 0
		else:
			_open_run = 0
	else:
		_close_run = 0 if level > close_thresh else _close_run + 1
		if _close_run >= silence_hold:
			_in_speech = false
			_close_run = 0
			endpoint = true
	return {"state": State.SPEECH if _in_speech else State.IDLE, "endpoint": endpoint}
