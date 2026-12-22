extends RefCounted
## Local 25 cm masks for obstacles smaller than a pixel on the base map.
## Separate low-clearance cells for the mast. Shared by free ride & races.
var directory: Dictionary = {}
var bytes: PackedByteArray
var has_overhead = false


func wet_edge(path: String):
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var width = f.get_32()
	var height = f.get_32()
	if width != 4096 or height < 256 or height > 16384:
		push_error("Invalid quay field")
		return null
	var data = f.get_buffer(f.get_length() - 8).decompress(width * height, FileAccess.COMPRESSION_ZSTD)
	f.close()
	if data.size() != width * height:
		push_error("Truncated quay field")
		return null
	var stamp = Image.create_from_data(width, height, false, Image.FORMAT_R8, data)
	return ImageTexture.create_from_image(stamp)


func load_banks(path):
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "FEN1":
		push_error("Invalid marine obstruction table")
		return
	var n = f.get_32()
	var size = f.get_32()
	if size != 8192 * n or size > 268435456:
		push_error("Invalid marine obstruction size")
		return
	for i in n:
		var k = f.get_32()
		directory[k] = 8192 * i
		if k >= 262144:
			has_overhead = true
	var stream = f.get_buffer(f.get_length() - f.get_position())
	bytes = stream.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != size:
		push_error("Truncated marine obstruction table")
		directory.clear()
	f.close()


func blocked(point: Vector2, rig: bool) -> bool:
	var a = int((point.x + 16000.) * 4.)
	var b = int((point.y + 9600.) * 4.)
	var idx = (a >> 8) + ((b >> 8) << 9)
	var off: int = directory.get(idx, -1)
	var index = ((b & 255) << 5) + ((a & 255) >> 3)
	var mark = 1 << (a & 7)
	if off >= 0 and (bytes[off + index] & mark) != 0:
		return true
	if rig and has_overhead:
		off = directory.get(idx + 262144, -1)
		return off >= 0 and (bytes[off + index] & mark) != 0
	return false


func mast_ahead(pos: Vector2, bow: Vector2, v: float) -> float:
	if not has_overhead:
		return -1.
	var view = clampf(13. + v * 3.18, 27., 68.)
	var p = pos
	for i in ceili(view):
		p += bow
		if blocked(p, true):
			# Leave the separate warnings about fixed piers and land unchanged.
			return -1. if blocked(p, false) else float(i + 1)
	return -1.
