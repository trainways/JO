extends SceneTree
# Throwaway probe (test-only): runs the model handler standalone and prints the
# exact query_failed / query_completed payloads for the greeting request.

func _init() -> void:
	await process_frame
	var owner_node := Node.new()
	root.add_child(owner_node)
	var cfg := preload("res://scripts/plugin_config_manager.gd").new()
	cfg.load_config()
	var h := preload("res://scripts/ai_model_handler.gd").new()
	h.setup(owner_node, cfg, null, null, null)
	var sel: Dictionary = cfg.get_active_model_selection()
	print("PROBE selection: ", sel)
	h.http_request.request_completed.connect(func(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
		print("PROBE HTTP result=", result, " code=", code, " body=", body.get_string_from_utf8().left(200))
	)
	h.query_failed.connect(func(message: String) -> void:
		print("PROBE FAILED: '", message, "'")
	)
	h.query_completed.connect(func(success: bool, text: String) -> void:
		print("PROBE COMPLETED: ", success, " '", text.left(120), "'")
	)
	h.query_provider(
		String(sel.get("provider_id", "")),
		"Greet the user warmly and briefly.",
		{
			"agent_mode": false,
			"model_id": String(sel.get("model_id", "")),
			"provider_id": String(sel.get("provider_id", "")),
			"conversation_messages": [],
			"context_depth": 16.0,
		}
	)
	for i in 300:
		await process_frame
		if not h.is_busy() and i > 3:
			break
	print("PROBE done busy=", h.is_busy())
	quit()
