extends RefCounted

## Probe fixture: a RUNTIME fault (calling a method on null) parses cleanly
## but aborts the call stack mid-execution. With an UNTYPED (Variant) return
## the abort yields null — the trap names it handler_failed.

func on_call(_args: Dictionary, _ctx: Dictionary) -> Variant:
	var ghost: Variant = null
	ghost.william()
	return {"never": true}