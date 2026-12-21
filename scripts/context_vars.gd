extends RefCounted
## System template variables for ${context.*} interpolation.

const AppPaths := preload("res://scripts/app_paths.gd")
##
## Built from the working agent's context (name/title/description/operator)
## plus live time variables. Supported keys:
##   context.name, context.title, context.description
##   context.operator.<field>   (name, dob, location, persona, ...)
##   context.operator.age       (computed from dob, d/m/y)
##   context.time.today         (d/m/Y)
##   context.time.time_of_day   (morning / afternoon / evening / night)

## Build the variable table for the current moment.
## skill_body is the active skill's markdown body; skill_front its frontmatter
## (if any). The body lives at context.skill.content (and bare
## context.skill); frontmatter fields at context.skill.<field>.
## Values keep their NATIVE structure (String/Array/Dictionary) so callers
## that need the structure get it; text substitution formats via _format_value.
static func build(config_manager: RefCounted = null, skill_body: String = "", skill_front: Dictionary = {}) -> Dictionary:
	var path := AppPaths.working_agent_path()
	if config_manager != null:
		path = config_manager.working_agent_path()
	var doc: Variant = {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f != null:
		doc = JSON.parse_string(f.get_as_text())
		f.close()
	var ctx: Dictionary = doc.get("context", {}) if doc is Dictionary else {}
	var now := Time.get_datetime_dict_from_system()
	var vars := {
		"context.name": String(ctx.get("name", "")),
		"context.title": String(ctx.get("title", "")),
		"context.description": String(ctx.get("description", "")),
		"context.time.today": "%02d/%02d/%04d" % [now.day, now.month, now.year],
		"context.time.time_of_day": _time_of_day(int(now.get("hour", 12))),
		"context.skill": skill_body,
		"context.skill.content": skill_body,
	}
	# Frontmatter fields merge in with their structure intact (arrays/dicts
	# stay arrays/dicts — e.g. greetings/about remain message lists).
	for key in skill_front.keys():
		vars["context.skill." + String(key)] = skill_front[key]
	# Persisted skill fields (e.g. the generated "about") fill in any gap.
	var ctx_skill: Variant = ctx.get("skill", {})
	if ctx_skill is Dictionary:
		for key in ctx_skill.keys():
			var var_key := "context.skill." + String(key)
			if vars.has(var_key):
				continue
			vars[var_key] = ctx_skill[key]
	var operator: Variant = ctx.get("operator", {})
	if operator is Dictionary:
		for key in operator.keys():
			vars["context.operator." + String(key)] = String(operator[key])
		vars["context.operator.age"] = str(_age_from_dob(String(operator.get("dob", "")), now))
	elif operator is String:
		vars["context.operator.name"] = operator
	# Resolve values that are themselves templates (e.g. persona). Structured
	# values are kept as-is; only strings get template resolution.
	var resolved := {}
	for key in vars.keys():
		var value: Variant = vars[key]
		if value is String:
			resolved[key] = _resolve(String(value), vars, 4)
		else:
			resolved[key] = value
	return resolved

## Render a variable value for text substitution: strings pass through;
## message-style lists ({role, content:{text}}) collapse to their texts
## (newline-joined); other structures become compact JSON.
static func _format_value(value: Variant) -> String:
	if value is String:
		return value
	if value is Array:
		var parts := PackedStringArray()
		for item in value:
			parts.append(_format_value(item))
		return "\n".join(parts)
	if value is Dictionary:
		if value.has("content"):
			var c: Variant = value.get("content")
			if c is Dictionary and c.has("text"):
				return String(c.get("text"))
			if c is String:
				return String(c)
		return JSON.stringify(value)
	return str(value)

static func interpolate(text: String, vars: Dictionary) -> String:
	# Skill substitutions are OPAQUE and longest-first (so
	# ${context.skill.content} wins over ${context.skill}); the inserted
	# bodies may themselves contain ${...} and must never be re-interpolated.
	var out := text
	var skill_keys: Array = []
	for k in vars.keys():
		if String(k).begins_with("context.skill"):
			skill_keys.append(String(k))
	skill_keys.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for k in skill_keys:
		out = out.replace("${" + String(k) + "}", _format_value(vars.get(k, "")))
	var keys: Array = vars.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	for k in keys:
		if String(k).begins_with("context.skill"):
			continue
		out = out.replace("${" + String(k) + "}", _format_value(vars.get(k, "")))
	return out

# ${context.operator.sydney}-style keys resolve by field name; if no field
# matches, a field whose lowercased value equals the key answers (alias).
static func _resolve(value: String, vars: Dictionary, depth: int) -> String:
	if depth <= 0 or "${" not in value:
		return value
	for k in vars.keys():
		if "${" + String(k) + "}" in value:
			value = value.replace("${" + String(k) + "}", _format_value(vars.get(k, "")))
			# The replacement may itself contain templates.
			if "${" in value:
				return _resolve(value, vars, depth - 1)
			return value
	# Alias pass: ${context.operator.<field-value-name>} (e.g. "sydney")
	# resolves to the operator field holding that value ("location": "Sydney").
	var re := RegEx.new()
	re.compile("\\$\\{context\\.operator\\.([a-zA-Z_]+)\\}")
	for m in re.search_all(value):
		var want := m.get_string(1).to_lower()
		for k in vars.keys():
			if not String(k).begins_with("context.operator."):
				continue
			if String(vars[k]).to_lower() == want:
				value = value.replace(m.get_string(0), String(vars[k]))
				break
	if "${" in value:
		return _resolve(value, vars, depth - 1)
	return value

static func _time_of_day(hour: int) -> String:
	if hour < 6:
		return "night"
	if hour < 12:
		return "morning"
	if hour < 18:
		return "afternoon"
	if hour < 22:
		return "evening"
	return "night"

# Age in whole years from a d/m/y dob against the current date.
static func _age_from_dob(dob: String, now: Dictionary) -> int:
	var parts := dob.strip_edges().split("/")
	if parts.size() != 3:
		return 0
	var day := int(parts[0])
	var month := int(parts[1])
	var year := int(parts[2])
	if year < 1000:
		return 0
	var age := int(now.get("year", 0)) - year
	if int(now.get("month", 0)) < month or (int(now.get("month", 0)) == month and int(now.get("day", 0)) < day):
		age -= 1
	return maxi(age, 0)
