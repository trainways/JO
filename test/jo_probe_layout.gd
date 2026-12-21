extends Node
# Test-only layout probe — NOT part of the production app.
# Reports real sizes/scroll-mode of the gallery + jukebox scroll containers
# so the phantom-scrollbar issue can be diagnosed with numbers.

func _ready() -> void:
	if OS.get_name() == "Linux" and OS.get_environment("DISPLAY") != "" and OS.get_environment("GDK_BACKEND") == "":
		OS.set_environment("GDK_BACKEND", "x11")
	var scene := load("res://scenes/ai_interface.tscn")
	var ui: Control = scene.instantiate()
	add_child(ui)
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		_report(ui, "startup")
		ui.call("_select_tab", "gallery")
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			_report(ui, "gallery-active")
			ui.call("_select_tab", "jukebox")
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				_report(ui, "jukebox-active")
				get_tree().quit()
			)
		)
	)

func _report(ui: Node, tag: String) -> void:
	var gp := ui.get_node_or_null("RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/GalleryPane")
	var gs := ui.get_node_or_null("RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/GalleryPane/GalleryScroll")
	var gl := ui.get_node_or_null("RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/GalleryPane/GalleryScroll/GalleryList")
	var jp := ui.get_node_or_null("RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/JukeboxPane")
	var ts := ui.get_node_or_null("RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/JukeboxPane/TrackScroll")
	var tl := ui.get_node_or_null("RootVBox/MainSplit/ViewerPanel/ViewerMargin/ViewerBox/JukeboxPane/TrackScroll/TrackList")
	print("[%s] GalleryPane size=%s" % [tag, _s(gp)])
	print("[%s] GalleryScroll size=%s vmode=%d hmode=%d" % [tag, _s(gs), _i(gs, "vertical_scroll_mode"), _i(gs, "horizontal_scroll_mode")])
	print("[%s] GalleryList size=%s min=%s" % [tag, _s(gl), _m(gl)])
	if gl != null:
		for col in gl.get_children():
			print("[%s]   col min=%s size=%s kids=%d" % [tag, _m(col), _s(col), col.get_child_count()])
	print("[%s] JukeboxPane size=%s" % [tag, _s(jp)])
	print("[%s] TrackScroll size=%s vmode=%d" % [tag, _s(ts), _i(ts, "vertical_scroll_mode")])
	print("[%s] TrackList size=%s min=%s kids=%d" % [tag, _s(tl), _m(tl), tl.get_child_count() if tl != null else -1])

func _s(n: Node) -> String:
	if n == null:
		return "null"
	return str((n as Control).size)

func _m(n: Node) -> String:
	if n == null:
		return "null"
	return str((n as Control).get_combined_minimum_size())

func _i(n: Node, prop: String) -> int:
	if n == null:
		return -1
	return int((n as Node).get(prop))
