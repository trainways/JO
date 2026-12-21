extends RefCounted

## Probe fixture: will never compile — demonstrates the load-failure branch
## (handler_unresolved "script failed to load").

func on_call(args: Dictionary, ctx: Dictionary) -> Dictionary
	return {"missing": "colon"}