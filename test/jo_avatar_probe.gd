extends SceneTree
## Throwaway probe: verifies StardustAvatar mood behavior.
##   busy  -> _spin accumulates (avatar spins)
##   idle  -> _heartbeat fades toward 0 and _spin settles back to 0
##   ready -> _heartbeat returns toward 1

func _init() -> void:
	var av := preload("res://scripts/stardust_avatar.gd").new()
	root.add_child(av)

	# busy: spin must accumulate
	av.set_mood("busy")
	var spin0: float = av._spin
	for i in 120:
		av._process(1.0 / 60.0)
	var spin_delta: float = av._spin - spin0
	print("BUSY spin delta over 2s: ", snappedf(spin_delta, 0.01), " (expect > 3)")

	# idle: heartbeat fades, spin settles back upright (0)
	av.set_mood("idle")
	var hb0: float = av._heartbeat
	for i in 300:
		av._process(1.0 / 60.0)
	print("IDLE heartbeat: ", hb0, " -> ", snappedf(av._heartbeat, 0.01), " (expect ~0)")
	print("IDLE spin settled: ", snappedf(av._spin, 0.01), " (expect 0)")

	# ready: heartbeat comes back
	av.set_mood("ready")
	for i in 300:
		av._process(1.0 / 60.0)
	print("READY heartbeat: ", snappedf(av._heartbeat, 0.01), " (expect ~1)")

	quit()
