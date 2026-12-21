extends RefCounted

## Probe fixture: a sound handler echoing its arguments back.

func on_call(args: Dictionary, ctx: Dictionary) -> Dictionary:
	return {"echo": String(args.get("msg", "")), "seen_tool": str(ctx.get("tool", {}).get("id", ""))}