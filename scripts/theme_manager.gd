extends RefCounted
## Theme + palette resolution from config "themes" (not hard-coded).
## settings.theme picks a surface scheme (dark/light); settings.palette picks
## an accent scheme (default, neo_neon, train_track, rainbow, ...).

var config_manager: RefCounted = null

# Merged palette: surface scheme first, accent scheme overrides on top.
func palette() -> Dictionary:
	var themes: Dictionary = {}
	if config_manager != null and config_manager.config is Dictionary:
		themes = config_manager.config.get("themes", {})
	var theme_key := _setting("theme", "dark")
	var palette_key := _setting("palette", "night_time")
	var merged := _as_dict(themes.get(theme_key, {}))
	merged.merge(_as_dict(themes.get(palette_key, {})), true)
	return merged

func palette_colors() -> Array:
	# Stardust / accent list for particle effects.
	var raw: Variant = palette().get("stardust", [])
	var out: Array = []
	if raw is Array:
		for item in raw:
			out.append(_color(String(item), Color.WHITE))
	return out

func col(key: String, fallback: Color) -> Color:
	return _color(String(palette().get(key, "")), fallback)

func _setting(key: String, fallback: String) -> String:
	if config_manager == null:
		return fallback
	return String(config_manager.get_setting(key, fallback))

func _as_dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

func _color(hex: String, fallback: Color) -> Color:
	var s := hex.strip_edges()
	if s.is_empty():
		return fallback
	return Color.from_string(s, fallback)
