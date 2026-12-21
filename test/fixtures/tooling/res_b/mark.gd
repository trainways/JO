extends RefCounted

## Resolution fixture B: same reference name as res_a/mark.gd — when root B
## leads the candidate order, this one must win.

func on_call(_args: Dictionary, _ctx: Dictionary) -> Dictionary:
	return {"where": "b"}