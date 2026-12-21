extends RefCounted
## Follows a provider's auth redirect when the server refuses (401).
##
## Flow: open the browser at the URL the server gave us (with our localhost
## redirect_uri appended), catch the callback on a local TCP port, then either
## exchange the code at a token endpoint (discovered or configured) or accept
## a token delivered straight in the callback query.

signal token_ready(token: String)
signal failed(message: String)

var _server := TCPServer.new()
var _port := 0
var _callback_uri := ""
var _token_url := ""
var _client_id := ""
var _http: HTTPRequest = null
var _waiting := false
var _buf := PackedByteArray()
var _tree: SceneTree = null

func run(tree: SceneTree, auth_url: String, provider_cfg: Dictionary) -> void:
	_tree = tree
	_waiting = true
	_buf = PackedByteArray()
	_client_id = String(provider_cfg.get("client_id", "jo-plugin"))
	_token_url = String(provider_cfg.get("token_url", ""))
	if _token_url.is_empty():
		_token_url = await _discover_token_url(auth_url)
	_port = _pick_port()
	if _port == 0 or _server.listen(_port, "127.0.0.1") != OK:
		_waiting = false
		failed.emit("Could not open a local capture port")
		return
	_callback_uri = "http://127.0.0.1:%d/callback" % _port
	var url := auth_url
	if not url.contains("redirect_uri"):
		url += ("&" if url.contains("?") else "?") + "redirect_uri=" + _callback_uri.uri_encode()
	if OS.create_process("xdg-open", [url]) == 0:
		_waiting = false
		failed.emit("Could not open a browser for: " + url)
		return
	tree.process_frame.connect(_on_frame)
	var t := tree.create_timer(120.0)
	t.timeout.connect(func() -> void:
		if _waiting:
			_waiting = false
			_cleanup()
			failed.emit("Auth capture timed out waiting for the redirect")
	)

func _pick_port() -> int:
	for p in range(49152, 49262):
		var probe := TCPServer.new()
		if probe.listen(p, "127.0.0.1") == OK:
			probe.stop()
			return p
	return 0

func _discover_token_url(auth_url: String) -> String:
	# Try OIDC discovery on the auth host's origin.
	var origin := _origin_of(auth_url)
	if origin.is_empty():
		return ""
	var http := HTTPRequest.new()
	_tree.root.add_child(http)
	http.request(origin + "/.well-known/openid-configuration")
	for _i in range(40):
		await _tree.process_frame
		if http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			var parsed = JSON.parse_string(http.get_body_string())
			http.queue_free()
			if parsed is Dictionary:
				return String(parsed.get("token_endpoint", ""))
			return ""
	http.queue_free()
	return ""

func _origin_of(url: String) -> String:
	var scheme_end := url.find("://")
	if scheme_end < 0:
		return ""
	var rest := url.substr(scheme_end + 3)
	var slash := rest.find("/")
	var host_port := rest if slash < 0 else rest.substr(0, slash)
	var q := host_port.find("?")
	if q >= 0:
		host_port = host_port.substr(0, q)
	return url.substr(0, scheme_end) + "://" + host_port

func _on_frame() -> void:
	if not _waiting:
		return
	if not _server.is_connection_available():
		return
	var conn: StreamPeerTCP = _server.take()
	if conn == null:
		return
	conn.set_no_delay(true)
	_buf = PackedByteArray()
	# Read the request headers over a few frames, then answer.
	var head_text := ""
	for _i in range(30):
		while conn.get_available_bytes() > 0:
			_buf.append_array(conn.get_partial_data(conn.get_available_bytes())[1])
		head_text = _buf.get_string_from_utf8()
		if head_text.contains("\r\n\r\n"):
			break
		await _tree.process_frame
	var reply := "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nConnection: close\r\n\r\n<html><body style=\"background:#111820;color:#e6edf3;font-family:system-ui\"><p>JO captured your auth - you can close this tab.</p></body></html>"
	conn.put_data(reply.to_utf8_buffer())
	conn.disconnect_from_host()
	_waiting = false
	_handle_query(head_text)

func _handle_query(head_text: String) -> void:
	var first_line := head_text.split("\r\n")[0]
	var q := first_line.find("?")
	if q < 0:
		_cleanup()
		failed.emit("Callback arrived without parameters")
		return
	var query := first_line.substr(q + 1)
	var sp := query.find(" ")
	if sp >= 0:
		query = query.substr(0, sp)
	var params := {}
	for pair in query.split("&"):
		var kv := pair.split("=", false)
		if kv.size() == 2:
			params[kv[0]] = kv[1].uri_decode()
	var token := String(params.get("token", params.get("access_token", "")))
	if not token.is_empty():
		_cleanup()
		token_ready.emit(token)
		return
	var code := String(params.get("code", ""))
	if code.is_empty():
		_cleanup()
		failed.emit("Callback carried no code or token")
		return
	if _token_url.is_empty():
		_cleanup()
		failed.emit("No token endpoint discovered; cannot exchange code")
		return
	_http = HTTPRequest.new()
	_tree.root.add_child(_http)
	_http.request(
		_token_url,
		PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]),
		HTTPClient.METHOD_POST,
		"grant_type=authorization_code&code=%s&redirect_uri=%s&client_id=%s" % [
			code.uri_encode(), _callback_uri.uri_encode(), _client_id.uri_encode()
		]
	)
	_http.request_completed.connect(_on_token_response, CONNECT_ONE_SHOT)

func _on_token_response(_result: int, _code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	var token := ""
	if parsed is Dictionary:
		token = String(parsed.get("access_token", ""))
	if _http != null:
		_http.queue_free()
		_http = null
	_cleanup()
	if token.is_empty():
		failed.emit("Token endpoint refused the code exchange")
	else:
		token_ready.emit(token)

func _cleanup() -> void:
	_server.stop()
