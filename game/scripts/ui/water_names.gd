extends RefCounted
## English local names remain consistent across both game languages.
## The precomputed field propagates along water paths (9 m cells).
var catalogue = []
var zones = PackedByteArray()
var origin = Vector2.ZERO
var width = 0
var height = 0
var pitch = 1.
var current = 0
var pending = 0
var since = .0
var last_time = -1.
var last_point = Vector2.INF


func read():
	var info = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("places.json")))
	if info == null:
		return
	catalogue = info.list
	origin = Vector2(info.grid[0], info.grid[1])
	width = int(info.grid[2])
	height = int(info.grid[3])
	pitch = float(info.grid[4])
	zones = FileAccess.get_file_as_bytes(preload("res://assets.gd").path("places.bin"))
	if zones.size() != width * height:
		push_error("Geographic name grid size mismatch")
		width = 0


func sample_index(pos):
	var cell = (pos - origin) / pitch
	if cell.x < 0. or cell.y < 0. or cell.x >= width or cell.y >= height:
		return 0
	return int(zones[int(cell.y) * width + int(cell.x)])


func place(pos, t):
	var sample_ = sample_index(pos)
	if last_time < .0 or t < last_time or last_point.distance_squared_to(pos) > 1225.:
		current = sample_
		pending = current
		since = t
	elif sample_ != pending:
		since = t
		pending = sample_
	elif t - since > (.49 if pending else 1.72):
		current = pending
	last_point = pos
	last_time = t
	return str(catalogue[current - 1][0]) if current > 0 and current <= catalogue.size() else ""


func occupied(rect, boxes):
	for box in boxes:
		if box.intersects(rect):
			return true
	return false


func label_chart(h, r, c, ink):
	# Label geographic water areas independently of the stamp pins. Budget
	# for the selected tooltip, route controls, rider arrow and map scale.
	if ink.zoom < 1.37:
		return
	var area = ink.chart
	var blocks = [
		Rect2(area.end.x - 123., area.position.y, 123., 174.),
		Rect2(area.position.x, area.end.y - 74., 196., 74.),
		Rect2(area.end - Vector2(97., 75.), Vector2(97., 75.))
	]
	var center = ink.charted(r.pos)
	blocks.append(Rect2(center - Vector2(22., 22.), Vector2(44., 44.)))
	for j in c.sites.size():
		var site = c.sites[j]
		var pt = ink.charted(c.point2(site.point))
		if not area.has_point(pt):
			continue
		blocks.append(Rect2(pt - Vector2(15., 15.), Vector2(30., 30.)))
		if j == ink.pin:
			var wd = ink.length(ink.head, c.text(h, site.title), 17) + 46.
			var x = clampf(pt.x, area.position.x + wd * .5 + 5., area.end.x - wd * .5 - 5.)
			var y = pt.y - 32. if pt.y > area.position.y + 75. else pt.y + 42.
			blocks.append(Rect2(x - wd * .5, y - 26., wd, 42.))
	var density = 2 if ink.zoom >= 2.89 else (1 if ink.zoom >= 1.77 else 0)
	var cap = 16 if density > 0 else 7
	var placed = 0
	var px = 16 if ink.zoom >= 3.115 else 14
	for level in density + 1:
		for row in catalogue:
			if int(row[3]) != level:
				continue
			var p = ink.charted(Vector2(row[1], row[2]))
			if not area.grow(-12.).has_point(p):
				continue
			var name_ = str(row[0])
			var w = ink.length(ink.body, name_, px) + 15.
			var search = [Vector2.ZERO, Vector2(0., -24.), Vector2(0., 24.), Vector2(0., -44.), Vector2(0., 44.)]
			if level < 2:
				for k in [-1., 1.]:
					search.append(Vector2(k * (.5 * w + 17.), .0))
					search.append(Vector2(k * (.5 * w + 11.), -29.))
					search.append(Vector2(k * (.5 * w + 11.), 29.))
			for offset in search:
				var point = p + offset
				var b = Rect2(point - Vector2(w * .5, 13.), Vector2(w, 27.))
				if not area.grow(-4.).encloses(b) or occupied(b, blocks):
					continue
				ink.type(h, name_, point.x, point.y + 5., px, Color("a9cfe4"), 1, ink.body, .84)
				blocks.append(b.grow(8.))
				placed += 1
				if placed >= cap:
					return
				break
