extends RefCounted

## The hello tool's handler — a thin delegation to the proven onboarding core
## (scripts/onboarding.gd), so the same completion path can run as a validated
## tool call (TOOLING.md). The wizard still owns its UI; nothing here changes
## first-run behaviour — this file only exposes the identical rider through
## the tooling contract.
##
## Contract: answers arrive keyed by inputSchema `key` (dotted paths nest via
## the shared convention); greetings come from the calling record's own
## frontmatter through ctx.tool. Result conforms to hello's outputSchema.

const Onboarding := preload("res://scripts/onboarding.gd")

func on_call(args: Dictionary, ctx: Dictionary) -> Dictionary:
	var tool: Dictionary = ctx.get("tool", {})
	var greetings_raw: Variant = tool.get("greetings", [])
	var greetings: Array = greetings_raw if greetings_raw is Array else []
	var saved := Onboarding.save_results(args, greetings)
	if not bool(saved.get("ok", false)):
		# Named failure travels in the result — the loop reports it, never launders it.
		return {
			"status": "failed",
			"defaults_path": "",
			"agent_path": "",
			"error": String(saved.get("error", "onboarding save failed")),
		}
	return {
		"status": "primed",
		"defaults_path": String(saved.get("defaults_path", "")),
		"agent_path": String(saved.get("agent_path", "")),
	}