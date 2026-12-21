extends RefCounted

## Resolution fixture A: same reference name as res_b/mark.gd — precedence
## tests must land here first when root A leads the candidate order.

func on_call(_args: Dictionary, _ctx: Dictionary) -> Dictionary:
	return {"where": "a"}