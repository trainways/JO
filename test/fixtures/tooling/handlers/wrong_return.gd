extends RefCounted

## Probe fixture: violates the contract with a non-Dictionary return —
## named handler_failed, politely.

func on_call(_args: Dictionary, _ctx: Dictionary) -> Variant:
	return "surprise — not a dictionary"