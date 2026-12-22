extends Node
## The web lightbox — a whitelist-only in-app browser, styled like the image
## and model lightboxes.
##
## Opens by fading in a centred card: a slim nav row (back / forward / reload)
## above the native WebView (godot_wry / WebKitGTK). There is no address bar —
## only links the app itself provides are viewable. Every URL opened through
## open() (bookmarks, chat links, markdown links) whitelists its domain for
## the session; navigation to any other domain is bounced back to the last
## allowed page with a gentle notice. ✕ or ESC closes.
##
## Config domain lists remain as an outer filter over the session whitelist:
##
##   web_in_app  — bool, open links in this view instead of the OS browser
##   web_allow   — array of domain substrings; when non-empty, ONLY these open
##   web_block   — array of domain substrings; these never open in-app
##
## Dependency-injected like the other lightboxes: the host supplies the tree
## (overlay parent) and an optional `on_closed` callback.

var _host: Control = null
var _config: RefCounted = null
var _locale: RefCounted = null

var _overlay: ColorRect = null
var _panel: Panel = null
var _close_btn: Button = null
var _back_btn: Button = null
var _fwd_btn: Button = null
var _webview: Node = null
var _notice: Label = null

# Session whitelist: domains the app itself opened (open() adds them). Only
# these are viewable; in-page navigation elsewhere bounces back.
var _whitelist_hosts := {}

var _history: Array = []
var _hist_idx := -1
var _current_url := ""  # last allowed page — the bounce-back / reload target
# True once we've bounced back to _current_url after a blocked navigation.
# If _current_url itself keeps redirecting onward to the blocked host, this
# stops the bounce → redirect → bounce loop instead of reloading forever.
var _bounce_pending := false
var _closing := false
var _on_closed: Callable = Callable()

func setup(host: Control, config_mgr: RefCounted, locale_mgr: RefCounted = null) -> void:
	_host = host
	_config = config_mgr
	_locale = locale_mgr

func is_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)

## Open `url` (an app-provided link) in the lightbox. Returns false when it
## can't open in-app (WebView unavailable, config-blocked) so the caller can
## fall back to the system browser. When the lightbox is already open, the new
## URL navigates in place instead.
func open(url: String, on_closed: Callable = Callable()) -> bool:
	if url.is_empty():
		return false
	url = _normalize_url(url)
	if url.is_empty():
		return false
	# App-provided link: its domain joins the session whitelist.
	_whitelist_hosts[_url_host(url)] = true
	if not _allowed(url):
		return false
	if not ClassDB.class_exists("WebView"):
		return false
	if is_open():
		_load(url, true)
		return true
	_on_closed = on_closed
	_closing = false
	_current_url = ""
	_bounce_pending = false
	_build_lightbox()
	_load(url, true)
	return true

## Close (idempotent): hide the native overlay first (it cannot fade with the
## backdrop), then free. `on_closed` fires once.
func close() -> void:
	if not is_open() or _closing:
		return
	_closing = true
	var overlay := _overlay
	_overlay = null
	_panel = null
	_close_btn = null
	if _webview != null and is_instance_valid(_webview):
		overlay.visible = false
		_webview.update_visibility()
	_webview = null
	if _on_closed.is_valid():
		_on_closed.call()
	_on_closed = Callable()
	overlay.queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_open() and not _closing and event.is_action_pressed("ui_cancel"):
		close()

# --- lightbox construction ----------------------------------------------------

func _build_lightbox() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.85)
	overlay.modulate.a = 0.0
	overlay.z_index = 100
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.add_child(overlay)
	_overlay = overlay
	# Re-layout whenever the backdrop resizes: the content scale settles shortly
	# after launch (and the window can move), so the card and ✕ must follow the
	# live rect rather than a one-shot target.
	overlay.resized.connect(_on_overlay_resized)

	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.z_index = 101
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.13, 0.97)
	sb.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	_panel = panel
	_layout_panel(overlay.size)
	overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	# Nav row: back / forward / reload / (blocked notice). No address bar —
	# navigation happens only through app-provided links and these buttons.
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 4)
	vbox.add_child(nav)
	_back_btn = _nav_button("◀", _tr("web.back"))
	_back_btn.pressed.connect(_go_back)
	nav.add_child(_back_btn)
	_fwd_btn = _nav_button("▶", _tr("web.forward"))
	_fwd_btn.pressed.connect(_go_forward)
	nav.add_child(_fwd_btn)
	var reload := _nav_button("↻", _tr("web.reload"))
	reload.pressed.connect(func() -> void: _load(_current_url, false))
	nav.add_child(reload)
	_notice = Label.new()
	_notice.text = _tr("web.blocked")
	_notice.visible = false
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override("font_size", 12)
	_notice.add_theme_color_override("font_color", Color(0.95, 0.75, 0.45))
	nav.add_child(_notice)

	# The native WebView (created once per lightbox session; it goes away with
	# the card on close, so a fresh one is built per open).
	if _ensure_webview():
		vbox.add_child(_webview)

	# On-screen close (✕), top-right of the window — alongside ESC.
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.tooltip_text = _tr("web.close")
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.z_index = 102
	close_btn.pressed.connect(close)
	overlay.add_child(close_btn)
	_close_btn = close_btn
	_layout_close(overlay.size)

	# Fade the backdrop in; the native page syncs once the fade settles (the
	# native overlay cannot fade with the tween, so it appears after, not during).
	var fade := overlay.create_tween()
	fade.tween_property(overlay, "modulate:a", 1.0, 0.3)
	fade.tween_callback(func() -> void:
		if _webview != null and is_instance_valid(_webview):
			_webview.update_visibility())

func _ensure_webview() -> bool:
	if _webview != null and is_instance_valid(_webview):
		return true
	if not ClassDB.class_exists("WebView"):
		return false
	_webview = ClassDB.instantiate("WebView")
	_webview.full_window_size = false  # bound to the card, not the whole window
	_webview.devtools = false
	_webview.background_color = Color(1.0, 1.0, 1.0)
	_webview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_webview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Reactive whitelist: any navigation (including in-page link clicks) to a
	# non-whitelisted domain is bounced back to the last allowed page.
	_webview.page_load_started.connect(_on_page_started)
	_webview.page_load_finished.connect(_on_page_finished)
	_webview.visible = false
	return true

func _layout_panel(vp: Vector2) -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	var w := vp.x * 0.90
	var h := vp.y * 0.88
	_panel.position = Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5)
	_panel.size = Vector2(w, h)

func _layout_close(vp: Vector2) -> void:
	if _close_btn == null or not is_instance_valid(_close_btn):
		return
	_close_btn.position = Vector2(vp.x - 56, 12)

func _on_overlay_resized() -> void:
	if not is_open():
		return
	var vp := _overlay.size
	_layout_panel(vp)
	_layout_close(vp)

func _nav_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(34, 30)
	return b

# --- navigation + whitelist ----------------------------------------------------

func _load(url: String, push_history: bool) -> void:
	url = _normalize_url(url)
	if url.is_empty():
		return
	if not _allowed(url):
		# Not viewable: stay on (or return to) the last allowed page.
		_bounce_to_last_allowed()
		return
	if push_history:
		if _hist_idx < _history.size() - 1:
			_history = _history.slice(0, _hist_idx + 1)
		_history.append(url)
		_hist_idx = _history.size() - 1
		_update_nav_buttons()
	_current_url = url
	if _webview != null:
		_webview.load_url(url)

func _go_back() -> void:
	if _hist_idx > 0:
		_hist_idx -= 1
	_load(_history[_hist_idx], false)

func _go_forward() -> void:
	if _hist_idx < _history.size() - 1:
		_hist_idx += 1
	_load(_history[_hist_idx], false)

func _update_nav_buttons() -> void:
	if _back_btn != null:
		_back_btn.disabled = _hist_idx <= 0
	if _fwd_btn != null:
		_fwd_btn.disabled = _hist_idx >= _history.size() - 1

func _on_page_started(url) -> void:
	if url is String and not String(url).is_empty() and not _allowed(String(url)):
		_bounce_to_last_allowed()

func _on_page_finished(url) -> void:
	if not (url is String) or String(url).is_empty():
		return
	if _allowed(String(url)):
		# Track the final URL (redirects included) as the bounce-back target.
		_current_url = String(url)
		_bounce_pending = false
	else:
		_bounce_to_last_allowed()

## A navigation left the whitelist: gentle notice + bounce back to the last
## allowed page. _bounce_pending breaks the loop where that page itself keeps
## redirecting onward to the blocked host.
func _bounce_to_last_allowed() -> void:
	_show_notice()
	if _current_url.is_empty() or _webview == null:
		return
	if _bounce_pending:
		return
	_bounce_pending = true
	_webview.load_url(_current_url)

func _show_notice() -> void:
	if _notice == null or not is_instance_valid(_notice):
		return
	_notice.visible = true
	var t := _host.get_tree().create_timer(2.5)
	t.timeout.connect(func() -> void:
		if _notice != null and is_instance_valid(_notice):
			_notice.visible = false)

## Accept bare hosts ("example.com") as well as full URLs.
func _normalize_url(url: String) -> String:
	url = url.strip_edges()
	if url.is_empty():
		return ""
	if url.begins_with("http://") or url.begins_with("https://") or url.begins_with("res://"):
		return url
	return "https://" + url

# --- allow / block lists --------------------------------------------------------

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
	# Session whitelist: only domains the app itself opened are viewable.
	return _whitelist_hosts.has(host)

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
	var host := rest.to_lower()
	# www. and the bare host are the same site — a redirect between them (very
	# common) must not read as a departure from the whitelist.
	if host.begins_with("www."):
		host = host.substr(4)
	return host

func _tr(key: String) -> String:
	# JO's TranslationServer holds no translations — locale_manager owns en.json.
	# TranslationServer.translate would render the raw key (e.g. "web.blocked").
	if _locale != null:
		return _locale.get_text(key)
	return key