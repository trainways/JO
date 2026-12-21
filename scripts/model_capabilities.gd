extends RefCounted

# Model vision capability heuristics.

const VISION_POSITIVE: PackedStringArray = [
	"vision", "vl", "llava", "moondream", "pixtral", "internvl", "minicpmv",
	"gemma3", "gemma4", "gpt4o", "gpt4turbo", "gpt4vision", "chatgpt4o",
	"claude3", "claudesonnet", "claudeopus", "claudehaiku3",
	"gemini", "kimik2", "kimiv", "qwen2vl", "qwenvl", "qwen3vl",
	"qwen35", "qwen36", "qwen37",
	"glm4v", "deepseekvl", "janus", "bakllava", "llama32vision",
]

const VISION_NEGATIVE: PackedStringArray = [
	"deepseekchat", "deepseekcoder", "deepseekr1", "qwen25coder", "qwen2coder", "qwen3coder",
	"codellama", "codegemma", "codestral", "starcoder", "wizardcoder", "phind", "embed", "whisper", "tts",
	"moonshotv18k", "moonshotv132k", "moonshotv1128k",
]

static func supports_vision(provider_id: String, model_id: String) -> bool:
	var keys: Dictionary = _model_match_keys(model_id)
	if keys.is_empty():
		return false
	if _matches_any(keys, VISION_NEGATIVE):
		return false
	if _matches_any(keys, VISION_POSITIVE):
		return true
	return false

static func _model_match_keys(model_id: String) -> Dictionary:
	var raw: String = model_id.strip_edges().to_lower()
	if raw.is_empty():
		return {}
	return {
		"raw": raw,
		"compact": _compact_model_key(raw),
	}

static func _compact_model_key(model_lower: String) -> String:
	return model_lower.replace("/", "").replace("-", "").replace("_", "").replace(".", "").replace(":", "")

static func _matches_any(keys: Dictionary, tokens: PackedStringArray) -> bool:
	for token in tokens:
		var needle: String = _compact_model_key(String(token).to_lower())
		if needle.is_empty():
			continue
		if keys["raw"].contains(String(token).to_lower()) or keys["compact"].contains(needle):
			return true
	return false

static func get_capability_summary(provider_id: String, model_id: String, catalog_caps: Dictionary = {}) -> Dictionary:
	var vision: bool
	if catalog_caps.has("vision"):
		vision = bool(catalog_caps.get("vision"))
	else:
		vision = supports_vision(provider_id, model_id)
	return {"vision": vision}
