extends RefCounted

## Probe fixture: same runtime abort, but with a TYPED (Dictionary) return.
## This engine build answers an aborted typed call with the type's DEFAULT —
## an empty Dictionary, not null. The invocation trap therefore passes it
## through; outputSchema conformance (phase 3) is the named backstop that
## catches it there. Behaviour documented here on purpose.

func on_call(_args: Dictionary, _ctx: Dictionary) -> Dictionary:
	var ghost: Variant = null
	ghost.william()
	return {"never": true}