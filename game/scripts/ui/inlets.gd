extends RefCounted
## A second page of the exploration chart. The thumbnails are snapshots of
## this world. The actual landing is in the running game, with real traffic,
## current craft and weather. It never advances a competition or time trial.
var active = false
var riding = -1
var discover = true
const GALLERY = "Highlights"
const HOMES = "Harbour homes"
var coast_count = 0


func named(h, i):
	if points[i].size() > 11:
		return h.l(points[i][10], points[i][11])
	return points[i][1]


func group_title(h, key):
	if key == HOMES:
		return h.l("Harbour homes", "临水住宅")
	return h.l("Highlights", "沿岸精选") if key == GALLERY else key


var digits = ""
var entered = 0
var unknown = false
var points = []
var areas = []
var zones = {}
var centers = PackedVector2Array()
var targets = PackedVector2Array()
var names = {}
var slot = 0
var bay = 0
var order = 0
var cover = -1
var preview
var stream


func read():
	points = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("shoreviews.json")))
	for i in points.size():
		var item = points[i]
		if not zones.has(item[1]):
			zones[item[1]] = []
		zones[item[1]].append(i)
		centers.append(Vector2(item[2], item[3]))
		targets.append(Vector2(item[6], item[7]))
		names[item[0]] = i
	areas = zones.keys()
	areas.sort()
	coast_count = names.get("00_001", points.size())
	if areas.has(HOMES):
		areas.erase(HOMES)
		areas.push_front(HOMES)
	if areas.has(GALLERY):
		areas.erase(GALLERY)
		areas.push_front(GALLERY)


func thumbnail():
	if cover == slot and preview != null:
		return preview
	if stream == null:
		stream = FileAccess.open(preload("res://assets.gd").path("shoreviews.bin"), FileAccess.READ)
	if stream == null:
		return null
	var row = points[slot]
	stream.seek(int(row[8]))
	var image = Image.new()
	if image.load_jpg_from_buffer(stream.get_buffer(int(row[9]))) != OK:
		return null
	preview = ImageTexture.create_from_image(image)
	cover = slot
	return preview


func number(i):
	return points[i][0].replace("_", " · ")


func near(p, coast = false):
	var best = 1.e20
	var n = 0
	for i in points.size():
		var d = centers[i].distance_squared_to(p)
		if coast:
			d = minf(d, targets[i].distance_squared_to(p))
		if d < best:
			best = d
			n = i
	return n


func select(r, c, i, fit = true, noise = true):
	slot = posmod(i, points.size())
	var where = points[slot][1]
	bay = areas.find(where)
	order = zones[where].find(slot)
	if fit:
		var ink = c.ink
		if ink.zoom < 2.1:
			ink.zoom = 6.1
		var mid = centers[slot].lerp(targets[slot], .44)
		if ink.chart.size.x < 140. or not ink.chart.grow(-101.).has_point(ink.charted(mid)) or ink.ppm < .09:
			ink.map_center = mid
			ink.clamp_center()
	if noise:
		c.chime.hit("tap", .42, 1.03)
	r.ui.queue_redraw()


func choose_area(r, c, k):
	var place = areas[posmod(k, areas.size())]
	var options = zones[place]
	if place in [GALLERY, HOMES]:
		favourites(r, c, place == HOMES)
		return
	var i = options[int(options.size() * .5)]
	if place == "Iron Cove" and names.has("01_330"):
		i = names["01_330"]
	if place == "Rodd Island" and names.has("11_002"):
		i = names["11_002"]
	select(r, c, i)
	var low = centers[i]
	var high = low
	for id in options:
		low = low.min(centers[id]).min(targets[id])
		high = high.max(centers[id]).max(targets[id])
	c.ink.map_center = (low + high) * .5
	c.ink.zoom = clampf(
		minf(
			21200. / maxf(1450., (high.x - low.x) * 1.38 + 278.),
			10400. / maxf(880., (high.y - low.y) * 1.37 + 338.)
		),
		1.33,
		12.1
	)
	c.ink.clamp_center()


func step(r, c, d):
	var items = zones[areas[bay]]
	select(r, c, items[posmod(order + d, items.size())])


func favourites(r, c, houses = false):
	if not active or c.screen != "map":
		open(r, c)
	digits = ""
	unknown = false
	var n = names.get("21_001" if houses else "00_001", 0)
	if riding >= coast_count and c.live and points[riding][1] == points[n][1]:
		n = riding
	select(r, c, n, false, false)
	c.ink.zoom = 7.12
	c.ink.map_center = centers[n].lerp(targets[n], .42)
	c.ink.clamp_center()
	c.chime.hit("tap", .52)
	r.ui.queue_redraw()


func open(r, c, home = false):
	if c.screen != "map":
		c.suspend(r, "map")
	var ink = c.ink
	ink.clear()
	active = true
	digits = ""
	unknown = false
	var n = near(r.pos)
	if home:
		n = int(names.get("01_330", n))
	elif riding >= 0 and centers[riding].distance_to(r.pos) < 178.:
		n = riding
	select(r, c, n, false, false)
	ink.zoom = 6.4
	ink.map_center = centers[n].lerp(targets[n], .44)
	ink.clamp_center()
	c.chime.hit("near", .54)
	r.ui.queue_redraw()


func toggle(r, c):
	if active:
		active = false
		c.ink.clear()
		c.ink.open_map(r, c)
		r.ui.queue_redraw()
	else:
		open(r, c)


func mark(r, c):
	c.focus = -1
	c.goal = true
	c.aim = centers[slot]
	c.aim_name = named(r.instruments, slot)
	c.resume(r)
	c.tell(r, "Waypoint   /   " + c.aim_name, "已标记   /   " + c.aim_name)
	c.chime.hit("near")


func available(r, q):
	var delta = q - r.ferry
	var crossing = absf(delta.dot(r.fh)) <= 13.89 and absf(delta.cross(r.fh)) <= 6.036
	return not crossing and r.safe(q) and not r.near_hull(q)


func sight(r, q, center):
	var steps = ceili(q.distance_to(center) / 3.)
	for n in range(1, steps):
		var p = q.lerp(center, float(n) / steps)
		if r.shore_depth(p) < .1:
			return false
	return true


func spot(r, i):
	var center = centers[i]
	if available(r, center):
		return center
	# The mast has a taller clearance envelope than a ski. Avoid moving
	# through a bank when finding a launch beside an active berth.
	for j in range(1, 12):
		for k in 16:
			var q = center + Vector2.UP.rotated(k * TAU / 16.) * (j * 3.7)
			if available(r, q) and sight(r, q, center):
				return q
	return Vector2.INF


func launch(r, c, i):
	if c.current != c.FREE or i < 0 or i >= points.size():
		return false
	var selected = points[i]
	var target = centers[i]
	var poi = c.nearest_base(target)
	c.choice = c.FREE
	c.district = poi
	c.settings[c.FREE] = int(r.sail)
	c.prepare(r)
	r.clock = float(selected[5])
	r.pos = target
	r.animate_passage(r.clock + r.passage_offset)
	r.update_ferry()
	r.maritime(.0)
	var start = spot(r, i)
	if not start.is_finite():
		c.jump_to(r, poi)
		c.tell(r, "No clearance  /  Moved to safe launch", "当前船只无法靠近，已返回附近下水点")
		return false
	r.pos = start
	r.yaw = deg_to_rad(float(selected[4])) if start == target else c.yaw_toward(targets[i] - start)
	r.drift = Vector2.ZERO
	r.speed = .0
	r.racing = false
	r.delay = .0
	r.orbit = false
	if r.sail:
		var axis = r.sailor.axis(r)
		if absf(angle_difference(axis, r.yaw)) < .94:
			r.yaw = axis + (.98 if angle_difference(axis, r.yaw) >= .0 else -.98)
		r.trim = r.sheet_angle(absf(angle_difference(axis, r.yaw)))
		r.sailor.reset(r)
	c.last = start
	c.anchor = start
	c.focus = -1
	c.goal = false
	c.next_visit = .0
	c.note_end = .0
	c.stamp = -1
	c.local_names.last_time = -1.
	c.restart_focus = -1
	r.vessel_contacts.read(r)
	r.records.clear()
	r.spray_system.clear_trail()
	r.jet_dynamics.clear()
	r.pursuit.cut()
	r.view()
	r.motor()
	riding = i
	discover = false
	slot = i
	active = false
	bay = areas.find(selected[1])
	order = zones[selected[1]].find(i)
	var text = named(r.instruments, i) + "   /   " + number(i)
	var advance_key = "R3" if r.gamepad.active else ",  ."
	if r.gamepad.active and r.gamepad.layout.solo:
		c.tell(r, text, text, 3.75)
	else:
		c.tell(r, text + "      " + advance_key + "   Next view", text + "      " + advance_key + "  沿岸切换", 3.75)
	c.chime.hit("near", .66)
	r.ui.queue_redraw()
	return true


func observe(r, c):
	if launch(r, c, slot):
		c.lookout.enter(r, c)


func cycle(r, c, d, continuous = false):
	var i = riding if riding >= 0 else near(r.pos)
	if continuous and i < coast_count:
		launch(r, c, posmod(i + d, coast_count))
		return
	var list = zones[points[i][1]]
	var idx = posmod(list.find(i) + d, list.size())
	if list.size() > 1:
		launch(r, c, list[idx])
	else:
		launch(r, c, posmod(i + d, coast_count))


func code_input(r, c, k):
	if Time.get_ticks_msec() - entered > 6400 or digits.length() >= 5:
		digits = ""
	if k == KEY_BACKSPACE:
		digits = digits.left(maxi(0, digits.length() - 1))
		unknown = false
	else:
		unknown = false
		digits += str(k - KEY_KP_0 if k >= KEY_KP_0 else k - KEY_0)
	entered = Time.get_ticks_msec()
	if digits.length() == 5:
		var name_ = digits.left(2) + "_" + digits.right(3)
		unknown = not names.has(name_)
		if unknown:
			c.chime.hit("miss")
		else:
			var i = names[name_]
			select(r, c, i)
			c.ink.map_center = centers[i].lerp(targets[i], .48)
			c.ink.zoom = 8.88
			c.ink.clamp_center()
			digits = ""
	r.ui.queue_redraw()


func command(r, c, k):
	if (
		(k >= KEY_0 and k <= KEY_9)
		or (k >= KEY_KP_0 and k <= KEY_KP_9)
		or (k == KEY_BACKSPACE and digits != "" and Time.get_ticks_msec() - entered < 6400)
	):
		code_input(r, c, k)
		return
	unknown = false
	digits = ""
	match k:
		KEY_UP, KEY_W:
			choose_area(r, c, bay - 1)
		KEY_DOWN, KEY_S:
			choose_area(r, c, bay + 1)
		KEY_PAGEUP:
			choose_area(r, c, bay - 7)
		KEY_PAGEDOWN:
			choose_area(r, c, bay + 7)
		KEY_LEFT, KEY_A, KEY_COMMA:
			step(r, c, -1)
		KEY_RIGHT, KEY_D, KEY_PERIOD:
			step(r, c, 1)
		KEY_TAB:
			select(r, c, near(r.pos))
		KEY_E:
			observe(r, c)
		KEY_SPACE:
			launch(r, c, slot)
		KEY_ENTER, KEY_KP_ENTER:
			mark(r, c)
		KEY_BACKSPACE:
			c.goal = false
			c.focus = -1
			c.resume(r)
		KEY_ESCAPE, KEY_P, KEY_N:
			c.resume(r)


func click(r, c, op, n):
	match op:
		"bayview":
			toggle(r, c)
		"bayselect":
			choose_area(r, c, n)
		"baystep":
			step(r, c, n)
		"baymark":
			mark(r, c)
		"bayeye":
			observe(r, c)
		"bayjump":
			launch(r, c, slot)
		"bayhere":
			select(r, c, near(r.pos))


func pick(r, c, pt):
	var i = near(c.ink.world(pt), true)
	select(r, c, i)
	c.ink.map_center = centers[i].lerp(targets[i], .46)
	c.ink.zoom = maxf(3.87, c.ink.zoom)
	c.ink.clamp_center()


func draw_points(h, r, c, b):
	var box = b.chart.grow(-10.)
	var wide = b.zoom < 2.64
	var gap = 9. if wide else 6.
	var cells = {}
	for n in centers.size():
		var q = b.charted(centers[n])
		if not box.has_point(q) or n == slot:
			continue
		var same = points[n][1] == areas[bay]
		var pixel = Vector2i(q / gap)
		if not same and cells.has(pixel):
			continue
		cells[pixel] = true
		var ink = b.accent if same else Color("c1e6ebbb")
		var radius = (3.86 if same else 2.1) + (.63 if b.zoom > 6.04 else .0)
		h.ui.draw_circle(q, radius + 1.42, b.dark, true, -1., true)
		h.ui.draw_circle(q, radius, ink, true, -1., true)
	var q = b.charted(centers[slot])
	var t = b.charted(targets[slot])
	if box.has_point(t) and box.has_point(q):
		h.line(q, t, Color("101b29dd"), 4.92)
		h.line(q, t, b.gold, 2.41)
		h.ui.draw_circle(t, 6.7, b.dark, true, -1, true)
		h.ui.draw_circle(t, 4., b.gold, true, -1, true)
	if b.chart.grow(-20.).has_point(q):
		b.dot(h, q, b.gold, true, true)
		b.arrow(h, q.x, q.y, deg_to_rad(float(points[slot][4])) - PI * .5, b.dark, 7.05)
		var tx = clampf(q.x, b.chart.position.x + 54., b.chart.end.x - 54.)
		var ty = q.y - 33. if q.y > b.chart.position.y + 66. else q.y + 43.
		h.tag_box(Rect2(tx - 47., ty - 21., 94., 30.), b.dark, 4)
		b.type(h, number(slot), tx, ty, 15, b.gold, 1, b.mono)


func panel(h, r, c, b, left, my, right):
	var w = right - left
	var hgt = h.h
	var rows = 6
	var start = clampi(bay - 2, 0, areas.size() - rows)
	var step_y = 41.
	for j in rows:
		var idx = start + j
		var key = areas[idx]
		var item = Rect2(left, my + step_y * j, w, step_y - 3.)
		var t = item.position.y + 26.
		var is_selected = bay == idx
		var hover = b.hot(item, "bayselect", idx)
		if hover or is_selected:
			h.tag_box(item, Color("16433f") if is_selected else Color("153241"), 6)
		var ink = b.accent if is_selected else b.pale
		b.type(h, "%02d" % (idx + 1), left + 13., t, 15, b.accent if is_selected else b.soft, 0, b.mono)
		b.fit(h, group_title(h, key), left + 56., t, 18, ink, w - 151., 0, b.head if is_selected else b.body)
		b.type(
			h,
			"%d" % zones[key].size() + h.l(" views", " 处"),
			right - 12.,
			t - 1.,
			14,
			b.accent if is_selected else b.soft,
			2,
			b.mono
		)
	var top = my + 256.
	var by = hgt - 188.
	var pic = thumbnail()
	var width = minf(w, (by - top - 100.) * 16. / 9.)
	var shot = Rect2(left, top, w, width * 9. / 16.)
	h.tag_box(shot, b.dark, 6)
	if pic != null:
		h.ui.draw_texture_rect(pic, Rect2(shot.get_center().x - width * .5, top, width, shot.size.y), false)
	h.tag_box(Rect2(left + 11., top + 10., 108., 27.), Color("021522e0"), 4)
	b.type(h, number(slot), left + 65., top + 29., 14, b.gold, 1, b.mono)
	var watch = b.hot(shot, "bayeye")
	var eye = Rect2(right - 133., top + 10., 122., 27.)
	h.tag_box(eye, b.accent if watch else Color("021522ed"), 4)
	b.fit(
		h,
		(("±" if r.gamepad.layout.solo else "R3") if r.gamepad.active else "E") + h.l("   Live view", "  水面取景"),
		eye.get_center().x,
		top + 29.,
		14,
		b.dark if watch else b.accent,
		108.,
		1,
		b.body
	)
	var sh = shot.end.y + 12.
	b.chip(h, left, sh, 51., "←", "baystep", -1)
	b.chip(h, right - 51., sh, 51., "→", "baystep", 1)
	var track = zones[areas[bay]]
	var word = group_title(h, areas[bay]) + "     " + str(order + 1) + " / " + str(track.size())
	b.fit(h, word, left + w * .5, sh + 25., 17, b.pale, w - 125., 1, b.head)
	var note = h.l("Direct", "直线距离") + "   " + h.distance_fmt(centers[slot].distance_to(r.pos))
	if c.navigator.page_metres > .01:
		note = h.l("Water route", "水路引导") + "   " + h.distance_fmt(c.navigator.page_metres)
	b.fit(h, note, left, sh + 64., 15, b.soft, w - 124., 0, b.body)
	b.fit(
		h,
		("L3" if r.gamepad.active else "Tab") + h.l("   Nearest", "  最近机位"),
		right,
		sh + 64.,
		15,
		b.accent,
		128.,
		2,
		b.body
	)
	b.hot(Rect2(right - 125., sh + 39., 125., 33.), "bayhere")
	var flag = Rect2(left, by, w * .45, 51.)
	h.tag_box(flag, Color("225063") if b.hot(flag, "baymark") else Color("133342"), 6, 1)
	b.type(
		h,
		(r.gamepad.layout.position("A") if r.gamepad.active else "Return") + h.l("  Mark", "　标记"),
		flag.get_center().x,
		by + 32.,
		16,
		b.pale,
		1,
		b.body
	)
	var jump = Rect2(flag.end.x + 13., by, right - flag.end.x - 13., 51.)
	h.tag_box(jump, b.pale if b.hot(jump, "bayjump") else b.accent, 6)
	b.type(
		h,
		(r.gamepad.layout.position("X") if r.gamepad.active else "Space") + h.l("   Start here", "　在此下水"),
		jump.get_center().x,
		by + 32.,
		16,
		b.dark,
		1,
		b.head
	)
	var cue = h.l(
		"↑ ↓   Group     ← →   View     •     Select on map or type a 5-digit code, e.g. 01330",
		"↑ ↓   分组　　← →   机位　　点击地图或直接输入 5 位机位号，如 01330"
	)
	if not digits.is_empty() and Time.get_ticks_msec() - entered < 6400:
		cue = (
			(h.l("Not found    /    ", "未找到机位　/　") if unknown else h.l("View number    /    ", "定位机位　/　"))
			+ digits.rpad(5, "_")
		)
	if r.gamepad.active:
		cue = h.l(
			"↑ ↓   Group     ← →   View     L3   Nearest     R3   Live view", "↑ ↓　分组　　← →　机位　　L3　最近机位　　R3　水面取景"
		)
	if r.gamepad.active and r.gamepad.layout.solo:
		cue = h.l("Stick ↑ ↓  Group     ← →  View     ±  Live view", "摇杆 ↑ ↓　分组　　← →　机位　　±　水面取景")
	b.fit(h, cue, b.chart.position.x, hgt - 85., 17, b.pale, b.chart.size.x + 30., 0, b.body)
	var more = h.l(
		"V  Highlights    H  Homes     •     Select the image to view from the water.",
		"V　沿岸精选　　H　临水住宅　　点预览图或按 E 水面取景。"
	)
	if r.gamepad.active:
		more = r.gamepad.layout.prompts(
			h.l(
				"LT   Highlights      RT   Homes      Y   Landmarks      B   Return", "LT　沿岸精选　　RT　临水住宅　　Y　地标　　B　返回"
			)
		)
	b.fit(h, more, b.chart.position.x, hgt - 48., 14, b.soft, b.chart.size.x, 0, h.regular)
	var keys = h.l("Ride    ,   .   View    + Shift   Coast", "下水后　 ,   .  同湾切换　加 Shift 沿岸切换")
	if points[slot][1] == HOMES:
		keys = h.l("Ride   ,   .   Next house view", "下水后用　 ,   .　沿岸看住宅")
	elif slot >= coast_count:
		keys = h.l("Ride    ,   .   Browse all 48 highlights", "下水后用　 ,   .　逐个游览 48 处精选景点")
	if r.gamepad.active:
		keys = h.l("R3    Next view when riding", "下水后按 R3 切换机位")
	if r.gamepad.active and r.gamepad.layout.solo:
		keys = h.l("SL   Highlights      SR   Homes", "SL　沿岸精选　　SR　住宅")
	b.fit(h, keys, right, hgt - 85., 16, b.soft, w, 2, b.body)
	b.credits(h)
