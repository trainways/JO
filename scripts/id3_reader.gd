extends RefCounted
## Minimal ID3v2 (2.3/2.4) tag reader: title, artist, album and embedded cover.
## Godot exposes no ID3 API, so we parse the frames ourselves.

static func read(path: String) -> Dictionary:
	var out := {"title": "", "artist": "", "album": "", "cover": null}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var head := f.get_buffer(10)
	if head.size() < 10 or head.slice(0, 3).get_string_from_ascii() != "ID3":
		f.close()
		return out
	var major := head[4]
	var flags := head[5]
	var size := _synchsafe(head, 6)
	f.seek(10)
	var end := 10 + size
	var data := f.get_buffer(mini(size, f.get_length() - 10))
	f.close()
	# Extended header (v2.3 flag bit) — skip it.
	if major == 3 and (flags & 0x40) != 0 and data.size() >= 4:
		var ext := _synchsafe(data, 0)
		data = data.slice(4 + ext, data.size())
	var i := 0
	while i + 10 <= data.size():
		var fid := data.slice(i, i + 4).get_string_from_ascii()
		if not fid.begins_with("T") and not fid.begins_with("APIC") and fid != "TXXX":
			break
		var fsize := _frame_size(data, i + 4, major)
		if fsize <= 0 or i + 10 + fsize > data.size():
			break
		var body := data.slice(i + 10, i + 10 + fsize)
		match fid:
			"TIT2": out["title"] = _text_frame(body)
			"TPE1": out["artist"] = _text_frame(body)
			"TALB": out["album"] = _text_frame(body)
			"APIC": out["cover"] = _cover_frame(body)
		i += 10 + fsize
	return out

static func _synchsafe(b: PackedByteArray, at: int) -> int:
	if at + 3 >= b.size():
		return 0
	return (b[at] & 0x7f) << 21 | (b[at + 1] & 0x7f) << 14 | (b[at + 2] & 0x7f) << 7 | (b[at + 3] & 0x7f)

static func _frame_size(b: PackedByteArray, at: int, major: int) -> int:
	if at + 3 >= b.size():
		return 0
	if major >= 4:
		return _synchsafe(b, at)
	return b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3]

static func _text_frame(body: PackedByteArray) -> String:
	if body.is_empty():
		return ""
	var enc := body[0]
	var raw := body.slice(1, body.size())
	match enc:
		0:
			return raw.get_string_from_ascii()
		1:
			return raw.get_string_from_utf8()
		_:
			# UTF-16 with BOM
			return raw.get_string_from_utf16()

static func _cover_frame(body: PackedByteArray) -> Variant:
	if body.size() < 4:
		return null
	var enc := body[0]
	var p := 1
	# MIME type (null-terminated)
	var mime_end := body.find(0, p)
	if mime_end < 0:
		return null
	var mime := body.slice(p, mime_end).get_string_from_ascii()
	p = mime_end + 1
	# Description (null-terminated, encoding-dependent)
	if enc == 1 or enc == 2:
		# UTF-16: description ends at first double-null
		var q := p
		while q + 1 < body.size() and not (body[q] == 0 and body[q + 1] == 0):
			q += 2
		p = q + 2
	else:
		var d := body.find(0, p)
		if d < 0:
			return null
		p = d + 1
	if p >= body.size():
		return null
	p += 1  # picture type byte
	var pic := body.slice(p, body.size())
	var img := Image.new()
	var err: int = OK
	if mime.to_lower() == "image/jpeg" or mime.to_lower() == "image/jpg":
		err = img.load_jpg_from_buffer(pic)
	else:
		err = img.load_png_from_buffer(pic)
	if err != OK:
		return null
	return img
