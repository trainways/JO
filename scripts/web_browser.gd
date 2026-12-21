extends RefCounted

## In-app web browser with real page rendering.
##
## Pages render through a native WebView (godot_wry / WebKitGTK) hosted in the
## artefact pane's WebHost slot: a full browser engine (JS, CSS, images) bounded
## to the content rect, with the Godot nav bar above it. The addon keeps the
## native overlay in sync with the node's visibility, so closing the browser or
## switching viewer tabs hides the page too; the WebView stays in the tree
## (hidden) so the page survives tab switches.
##
## Domain allow/block lists come from config so the child stays in curated
## territory:
##
##   web_in_app  — bool, open links in this view instead of the OS browser
##   web_allow   — array of domain substrings; when non-empty, ONLY these open
##   web_block   — array of domain substrings; these never open in-app

signal navigate_requested(url: String)

var _host: Control = null
var _config: RefCounted = null

var _root: VBoxContainer = null
var _address: LineEdit = null
var _webview: Node = null
var _back_btn: Button = null
var _fwd_btn: Button = null

var _history: Array = []
var _hist_idx := -1
var _current_url := ""

func setup(host: Control, config_mgr: RefCounted) -> void:
	_host = host
	_config = config_mgr

## Build the browser UI inside the host (hidden until a link opens). The
## native WebView itself is created lazily on the first open().
func build() -> void:
	if _host == null or _root != null:
		return
	_root = VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 4)
	_host.add_child(_root)

	# Nav bar: back / forward / reload / address / go / close.
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	_root.add_child(nav)

	_back_btn = _nav_button("◀")
	_back_btn.tooltip_text = _tr("web.back")
	_back_btn.pressed.connect(_go_back)
	nav.add_child(_back_btn)

	_fwd_btn = _nav_button("▶")
	_fwd_btn.tooltip_text = _tr("web.forward")
	_fwd_btn.pressed.connect(_go_forward)
	nav.add_child(_fwd_btn)

	var reload := _nav_button("↻")
	reload.tooltip_text = _tr("web.reload")
	reload.pressed.connect(func() -> void: _fetch(_current_url))
	nav.add_child(reload)

	_address = LineEdit.new()
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.placeholder_text = "https://…"
	_address.text_submitted.connect(func(url: String) -> void: _fetch(url))
	nav.add_child(_address)

	var go := _nav_button(_tr("web.go"))
	go.pressed.connect(func() -> void: _fetch(_address.text))
	nav.add_child(go)

	var close := _nav_button("✕")
	close.tooltip_text = _tr("web.close")
	close.pressed.connect(close_browser)
	nav.add_child(close)

	_root.visible = false

func _nav_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.custom_minimum_size = Vector2(30, 28)
	return b

## Open a URL in the browser. Returns false when the domain is blocked or the
## WebView is unavailable (the caller can then fall back to the system browser).
func open(url: String) -> bool:
	if url.is_empty():
		return false
	if not _allowed(url):
		return false
	if _root == null:
		build()
	if not _ensure_webview():
		return false
	_root.visible = true
	_webview.update_visibility()
	_fetch(url, true)
	return true

func close_browser() -> void:
	if _root != null:
		_root.visible = false
	if _webview != null:
		_webview.update_visibility()

func is_open() -> bool:
	return _root != null and _root.visible

# --- webview ---------------------------------------------------------------

## Create the native WebView on first use. Properties must be set before the
## node enters the tree: its _ready builds the native webview from them.
func _ensure_webview() -> bool:
	if _webview != null:
		return true
	if not ClassDB.class_exists("WebView"):
		return false
	_webview = ClassDB.instantiate("WebView")
	_webview.full_window_size = false  # bound to this rect, not the whole window
	_webview.devtools = false
	_webview.background_color = Color(1.0, 1.0, 1.0)
	_webview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_webview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_webview.page_load_finished.connect(_on_page_finished)
	_webview.visible = false
	_root.add_child(_webview)
	# Sync the native overlay with the (hidden) tree state once settled.
	Callable(_webview, "update_visibility").call_deferred()
	return true

func _on_page_finished(url) -> void:
	# Track the final URL (redirects included) so reload is accurate.
	if url is String and not (url as String).is_empty():
		_current_url = url

# --- navigation -------------------------------------------------------------

func _fetch(url: String, push_history: bool = false) -> void:
	url = _normalize_url(url)
	if url.is_empty() or not _allowed(url):
		return
	if push_history:
		# Trim any forward history, then push.
		if _hist_idx < _history.size() - 1:
			_history = _history.slice(0, _hist_idx + 1)
		_history.append(url)
		_hist_idx = _history.size() - 1
		_update_nav_buttons()
	_current_url = url
	_address.text = url
	if _webview != null:
		_webview.load_url(url)
	navigate_requested.emit(url)

func _go_back() -> void:
	if _hist_idx > 0:
		_hist_idx -= 1
		_fetch(_history[_hist_idx])

func _go_forward() -> void:
	if _hist_idx < _history.size() - 1:
		_hist_idx += 1
		_fetch(_history[_hist_idx])

func _update_nav_buttons() -> void:
	if _back_btn != null:
		_back_btn.disabled = _hist_idx <= 0
	if _fwd_btn != null:
		_fwd_btn.disabled = _hist_idx >= _history.size() - 1

## Accept bare hosts ("example.com") as well as full URLs.
func _normalize_url(url: String) -> String:
	url = url.strip_edges()
	if url.is_empty():
		return ""
	if url.begins_with("http://") or url.begins_with("https://") or url.begins_with("res://"):
		return url
	return "https://" + url

# --- allow / block lists ----------------------------------------------------

func _setting(key: String, default: Variant) -> Variant:
	if _config != null:
		return _config.get_setting(key, default)
	return default

func _allowed(url: String) -> bool:
	if not bool(_setting("web_in_app", true)):
		return false
	var host := _url_host(url)
	var block: Array = _setting("web_block", [])
	for b in block:
		if host.contains(String(b).to_lower()):
			return false
	var allow: Array = _setting("web_allow", [])
	if not allow.is_empty():
		for a in allow:
			if host.contains(String(a).to_lower()):
				return true
		return false
	return true

func _url_host(url: String) -> String:
	var rest := url
	for prefix in ["https://", "http://"]:
		if rest.begins_with(prefix):
			rest = rest.trim_prefix(prefix)
			break
	var slash := rest.find("/")
	if slash >= 0:
		rest = rest.substr(0, slash)
	var at := rest.find("@")
	if at >= 0:
		rest = rest.substr(at + 1)
	var colon := rest.find(":")
	if colon >= 0:
		rest = rest.substr(0, colon)
	return rest.to_lower()

func _tr(key: String) -> String:
	return TranslationServer.translate(key)