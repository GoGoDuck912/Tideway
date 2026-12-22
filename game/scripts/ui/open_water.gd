extends RefCounted
## Real-time front end and live race graphics. Canvas coordinates expand
## from 1440 × 900. Input rectangles share the same positions as the art.
var dark = Color("041725")
var night = Color("041420")
var pale = Color("f3fbfa")
var soft = Color("c4d4d8")
var accent = Color("68fbd4")
var warm = Color("ff8251")
var gold = Color("ffcf71")
var rule = Color("c4f7f83d")
var dim = Color("0a2333de")
var fade: GradientTexture2D
var foot: GradientTexture2D
var shadow: GradientTexture2D
var body: Font
var slant: FontVariation
var head: Font
var cn: Font
var mono: Font
var buttons = []
var aim_point = Vector2(-400., -400.)
var hot_buttons = []
var bar_key = ""
var pin = 0
var map_center = Vector2.ZERO
var chart = Rect2()
var ppm = .0
var zoom = 1.
var panning = false
var pan_from = Vector2.ZERO
var drag = Vector2.ZERO


func gradient(v):
	var g = GradientTexture2D.new()
	g.width = 512
	g.height = 8
	if v:
		g.width = 8
		g.height = 256
		g.fill_to = Vector2(0, 1)
	var q = Gradient.new()
	q.colors = PackedColorArray(
		[
			Color(night, .995),
			Color(night, .911),
			Color(night, .761),
			Color(night, .355),
			Color(night, .081),
			Color(night, .0)
		]
	)
	q.offsets = PackedFloat32Array([.0, .225, .427, .677, .878, 1.])
	g.gradient = q
	return g


func install(r):
	fade = gradient(false)
	foot = gradient(true)
	foot.fill_from = Vector2(0., 1.)
	foot.fill_to = Vector2.ZERO
	shadow = GradientTexture2D.new()
	shadow.width = 184
	shadow.height = 48
	shadow.fill = GradientTexture2D.FILL_RADIAL
	shadow.fill_from = Vector2(.5, .5)
	shadow.fill_to = Vector2(.5, 1.)
	var gr = Gradient.new()
	gr.colors = PackedColorArray([Color(night, .833), Color(night, .0)])
	shadow.gradient = gr
	var h = r.instruments
	cn = h.face(["PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans CJK SC"], 750)
	head = h.face(["Avenir Next", "Helvetica Neue", "Arial"], 865)
	head.fallbacks = [cn]
	body = h.face(["Avenir Next", "Helvetica Neue", "Arial"], 620)
	body.fallbacks = [cn]
	slant = FontVariation.new()
	slant.base_font = head
	slant.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-.208, 1.), Vector2.ZERO)
	mono = h.face(["Menlo", "SF Mono", "Monaco", "Courier New"], 635)
	mono.fallbacks = [cn]


func clear():
	buttons.clear()
	hot_buttons.clear()
	panning = false


func rect(h, x, y, w, d, c):
	h.ui.draw_rect(Rect2(x, y, w, d), c)


func type(h, t, x, y, s, c, a = 0, font = null, shade = .0):
	h.words(t, x, y, roundi(s), c, a, font if font != null else body, shade)


func fit(h, t, x, y, s, c, lim, a = 0, font = null):
	var face = font if font != null else body
	var w = face.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(s)).x
	var px = mini(s, floori(s * lim / maxf(w, 1.)))
	type(h, t, x, y, px, c, a, face, .16)


func length(f, s, n):
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(n)).x


func line(h, x, y, a, b, c, width = 1.):
	h.line(Vector2(x, y), Vector2(a, b), c, width)


func hot(box, op, arg = 0):
	buttons.append([box, op, arg])
	return box.has_point(aim_point)


func chip(h, x, y, w, caption, op, value = 0):
	var b = Rect2(x, y, w, 37.)
	var focused = hot(b, op, value)
	var chosen = bar_key == op and op != ""
	var tint = warm if op == "quit" else accent
	h.tag_box(b, tint if chosen else (Color("28606a") if focused else Color("061d2cca")), 6, 1)
	type(h, caption, x + w * .5, y + 24, 15, dark if chosen else pale, 1, body)


func chev(h, x, y, dir, c, s = 6.):
	h.path(
		[Vector2(x - dir * .54 * s, y - s), Vector2(x + dir * .54 * s, y), Vector2(x - dir * .54 * s, y + s)],
		c,
		2.4
	)


func arrow(h, x, y, r, c, sz = 15.):
	var p = Vector2(x, y)
	var d = Vector2.RIGHT.rotated(r) * sz
	var v = d.rotated(PI * .5) * .414
	h.line(p - d * .7, p + d * .671, c, 2.65)
	h.path([p + d * .29 - v, p + d * .698, p + d * .29 + v], c, 2.6)


func slash(h, x, y, w, d, shear, col):
	h.ui.draw_colored_polygon(
		PackedVector2Array(
			[Vector2(x + shear, y), Vector2(x + w + shear, y), Vector2(x + w, y + d), Vector2(x, y + d)]
		),
		col
	)


func flagship(h, x, y, sc = 1.):
	# Three breaking lines form a wake monogram, aligned with the wordmark.
	for j in 3:
		var b = Vector2(x + (2 - j) * 3. * sc, y + j * 7.63 * sc)
		var a = PackedVector2Array(
			[
				b,
				b + Vector2(14, -5) * sc,
				b + Vector2(26, -1) * sc,
				b + Vector2(42, -6) * sc,
				b + Vector2(36.4, -.2) * sc,
				b + Vector2(25.3, 3.5) * sc,
				b + Vector2(13, -.6) * sc,
				b + Vector2(-3, 4.45) * sc
			]
		)
		h.ui.draw_colored_polygon(a, accent)
	type(h, "TIDEWAY", x + sc * 53., y + 19. * sc, 38. * sc, pale, 0, slant)


func credits(h):
	h.shade(h.w - 316., h.h + 4., 649., 64., .79)
	type(
		h,
		"© OpenStreetMap contributors  ·  ODbL 1.0     /     © Department Customer Service     /     USGS",
		h.w - 34.,
		h.h - 13.,
		12,
		Color("ebf3efcf"),
		2,
		h.regular,
		.931
	)


func pointer(r, c, e):
	if e is InputEventMouseMotion:
		aim_point = e.position
		if c.screen == "map" and panning:
			map_center = pan_from - (e.position - drag) / maxf(.001, ppm)
			clamp_center()
		r.ui.queue_redraw()
		return
	if not e is InputEventMouseButton:
		return
	aim_point = e.position
	if not e.pressed:
		if c.screen == "map" and panning:
			panning = false
			if drag.distance_to(e.position) < 7. and chart.has_point(e.position):
				pick(r, c, e.position)
		return
	if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		var delta = 1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if c.screen == "home":
			c.cycle_route(r, delta)
		if c.screen == "locker":
			if c.locker.page == 0:
				c.locker.choose(r, c, c.locker.selected + delta)
			else:
				c.locker.change(r, c, c.locker.page + delta)
		if c.screen == "map":
			if chart.has_point(e.position):
				var pos = world(e.position)
				var prev = zoom
				zoom = clampf(zoom * pow(1.227, -delta), .87, 17.)
				map_center = pos + (map_center - pos) * prev / zoom
				clamp_center()
			else:
				bump(r, c, delta)
			r.ui.queue_redraw()
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	r.gamepad.active = false
	for idx in range(buttons.size() - 1, -1, -1):
		var b = buttons[idx]
		if not b[0].has_point(e.position):
			continue
		if b[1] == "locate":
			locate(r, c, b[2])
		elif b[1] == "frame":
			fit_map(c)
		elif b[1] == "zoom":
			zoom = clampf(zoom * pow(1.61, b[2]), .87, 17.)
		else:
			c.action(r, b[1], b[2])
		return
	if c.screen == "map" and chart.has_point(e.position):
		panning = true
		pan_from = map_center
		drag = e.position


func play_pointer(r, c, p):
	if r.photo or r.close_camera or r.orbit:
		return false
	for b in hot_buttons:
		if b[0].has_point(p):
			c.action(r, b[1], b[2])
			return true
	return false


func atlas_region(h, bounds, area, tint):
	# Chart coordinates can extend beyond the survey in a wide window, or
	# when zooming about a point at the edge of the atlas. Leave a neat
	# graticule outside the survey. Edge clamping stretches piers into lines.
	var crop = area.intersection(Rect2(Vector2.ZERO, h.chart.get_size()))
	if crop.size != area.size:
		var ink = Color("183140")
		h.ui.draw_rect(bounds, ink)
		var unit = clampf(bounds.size.x / area.size.x * 250., 18., 90.)
		var at = bounds.position + (-area.position * bounds.size / area.size).posmod(unit)
		for j in ceili(bounds.size.x / unit):
			var x = at.x + j * unit
			if x < bounds.end.x:
				h.ui.draw_line(Vector2(x, bounds.position.y), Vector2(x, bounds.end.y), Color("eefbff12"))
		for j in ceili(bounds.size.y / unit):
			var y = at.y + j * unit
			if y < bounds.end.y:
				h.ui.draw_line(Vector2(bounds.position.x, y), Vector2(bounds.end.x, y), Color("eefbff12"))
	if not crop.has_area():
		return
	var dest = Rect2(
		bounds.position + (crop.position - area.position) * bounds.size / area.size,
		crop.size * bounds.size / area.size
	)
	h.ui.draw_texture_rect_region(h.chart, dest, crop, tint)


func mini_course(h, r, c, t, x, y, w, d):
	var path = PackedVector2Array()
	var bounds = Rect2(c.point2(t.points[0]), Vector2.ZERO)
	for row in t.points:
		var v = c.point2(row)
		bounds = bounds.expand(v)
		path.append(v)
	if c.choice in [c.FREE, c.STYLE]:
		bounds = Rect2(c.go_position(c.row()), Vector2.ZERO)
		path.clear()
	var scale = minf((w - 54.) / maxf(1650., bounds.size.x), (d - 44.) / maxf(980., bounds.size.y))
	var mid = bounds.get_center()
	var region = Rect2(
		(mid + Vector2(15714., 9500.) - Vector2(w, d) * .5 / scale) * .25, Vector2(w, d) * .25 / scale
	)
	var b = Rect2(x, y, w, d)
	var target = b.get_center()
	atlas_region(h, b, region, Color("def2ffe7"))
	h.ui.draw_rect(b, Color("03162637"))
	h.ui.draw_rect(b, rule, false, 1.)
	for i in path.size():
		path[i] = target + (path[i] - mid) * scale
	if path.size():
		h.path(path, Color("00131ffa"), 5.)
		h.path(path, accent, 2.35)
		h.ui.draw_circle(path[-1], 6., warm, true, -1, true)
		h.ui.draw_circle(path[-1], 6.5, pale, false, 1.9, true)
		h.ui.draw_circle(path[0], 5.8, night, true, -1, true)
		h.ui.draw_circle(path[0], 5.5, pale, false, 2.1, true)
	else:
		for item in c.sites:
			var pt = target + (c.point2(item.point) - mid) * scale
			if b.grow(-6.).has_point(pt):
				h.ui.draw_circle(pt, 4.1, gold if c.book.data.seals.has(item.id) else pale, true, -1, true)
		h.ui.draw_circle(target, 14., accent, false, 2.21, true)
		h.ui.draw_circle(target, 4.3, accent, true, -1, true)
	line(h, x + w - 16, y + 11, x + w - 16, y + 23, pale, 1.4)
	type(h, "N", x + w - 16, y + 34, 10, pale, 1, mono, .72)


func home(h, r, c):
	clear()
	var w = h.w
	var H = h.h
	var top = floorf((H - 900.) * .42)
	var x = maxf(58., roundf(w * .049))
	var wide = w > 1750.
	var edge = w - x
	var p = r.gamepad.active
	var layout = r.gamepad.layout
	var sel = c.choice
	var bright = accent
	h.ui.draw_texture_rect(fade, Rect2(0, 0, maxf(890., w * .697), H), false)
	h.ui.draw_texture_rect(foot, Rect2(0, H - 279. - top * .5, w, 279. + top * .5), false)
	if not c.attract:
		h.ui.draw_rect(Rect2(0., 0., w, H), Color(night, .21))
	flagship(h, x, top + 66., 1.064)
	if edge - x >= 1248 or not c.attract:
		line(h, x + 272, top + 54, x + 272, top + 89, Color("dae9ed60"))
		type(h, "SYDNEY", x + 295, top + 67, 15, pale, 0, head)
		type(h, "HARBOUR SERIES", x + 295, top + 87, 12, accent, 0, mono)
	bar_key = c.toolbar
	if c.attract:
		chip(
			h,
			edge - 830.,
			top + 51.,
			165.,
			(("±" if layout.solo else layout.label("LT")) if p else "V") + h.l("    Highlights", "　沿岸精选"),
			"highlights"
		)
	if c.attract:
		chip(
			h,
			edge - 652.,
			top + 51,
			157.,
			(("±" if layout.solo else layout.label("RT")) if p else "I") + h.l("    Bays", "　沿岸机位"),
			"shores"
		)
	if c.live:
		chip(
			h,
			edge - 496.,
			top + 51,
			152.,
			(layout.position("B") if p else "Esc") + h.l("   Resume", "　返回游戏"),
			"resume"
		)
	var locker_key = layout.label("Back") if p else "N"
	if p and layout.solo:
		locker_key = "SL"
	chip(h, edge - (646. if c.live else 482.), top + 51., 138., locker_key + h.l("   Locker", "　档案"), "locker")
	chip(
		h,
		edge - 331.,
		top + 51,
		126.,
		(layout.position("Y") if p else "P") + h.l("    Controls", "　操作说明"),
		"controls",
		2 if p else 0
	)
	chip(h, edge - 196., top + 51, 115., h.l("/    EN  ·  ZH", "/   English"), "lang")
	chip(h, edge - 71., top + 51, 71., h.l("Quit", "退出"), "quit")
	bar_key = ""
	if c.toolbar != "":
		var hint = h.l("← →   Select     A   Confirm     B   Cancel", "← →　选择　　 A　确认　　 B　取消")
		if c.asking_exit:
			hint = h.l("Quit Tideway?    A   Quit     B   Cancel", "退出游戏？　 再按 A 退出　　 B 取消")
		hint = layout.position(hint)
		var bw = maxf(374., length(body, hint, 16) + 38.)
		h.tag_box(Rect2(edge - bw, top + 100., bw, 42.), Color("061822ed"), 8, 1)
		type(h, hint, edge - bw * .5, top + 127., 16, warm if c.asking_exit else accent, 1, body)
	var cy = top + 176.
	type(h, h.l("PLAY", "选择玩法"), x, cy - 7, 16, accent, 0, head)
	line(h, x + 96., cy - 13, x + 421., cy - 13, rule, 1.)
	var cursor_y = cy + 23.
	var summary = [
		["Pass every gate and beat three rivals.", "与三名骑手交锋，按顺序穿过每一道航标。"],
		["Set a time, then race your ghost.", "逐段对比个人纪录，挑战上次的最快路线。"],
		["Collect all %d stamps on either craft." % c.sites.size(), "随时换帆板，收集港湾里的 %d 枚地标印记。" % c.sites.size()],
		["Link carves and jumps. Stick the landing.", "高速压弯、反切和起跳，稳稳落水续上连击。"],
		["Follow a guided route. Take over anytime.", "沿途自动调速和切镜，随时接管驾驶。"],
		["Three races. Every finish earns points.", "三站累计积分，每站结束自动保存进度。"]
	]
	if c.settings[c.STYLE] == 1:
		summary[3] = ["Tack or gybe, then power out of the turn.", "迎风、顺风交替换舷，出弯重新加速得分。"]
	for i in c.MODE.size():
		var chosen = i == sel
		var y = cursor_y
		var base = 74. if chosen else 50.
		var was = hot(Rect2(x - 12., y - 12., 428., base - 3.), "card", i)
		var col = pale if was or chosen else Color("c7d3d8")
		if chosen:
			slash(h, x - 6., y - 8., 6.6, 53., 6., bright)
		type(
			h,
			"%02d" % (i + 1),
			x + 17.,
			y + (27. if chosen else 22.),
			14,
			bright if chosen else Color("b1c3c9"),
			0,
			mono,
			.45
		)
		var txt = c.text(h, c.MODE[i])
		type(
			h,
			txt,
			x + 62.,
			y + (35. if chosen else 25.),
			(47 if h.cn else 46) if chosen else (26 if h.cn else 25),
			col,
			0,
			head if chosen else body,
			.49
		)
		if chosen:
			var box = Rect2(x + 293., y + 2., 128., 36.)
			var hover = hot(box, "toggle", 1)
			h.tag_box(box, bright if hover else Color("174344ed"), 5)
			type(
				h,
				c.setting(h),
				box.get_center().x - 8.,
				box.position.y + 24.,
				16,
				dark if hover else accent,
				1,
				body
			)
			chev(h, box.end.x - 14., box.position.y + 18., 1, dark if hover else accent, 4.7)
		cursor_y += base
	type(h, c.text(h, summary[sel]), x, cursor_y + 16., 17, Color("d6e6e8"), 0, h.regular, .62)
	var py = H - 260. - top
	var label = (
		h.l("START", "出发地") if sel == c.FREE else h.l("ARENA", "训练水域") if sel == c.STYLE else h.l("COURSE", "航线")
	)
	if sel == c.SERIES:
		label = h.l("CUP", "杯赛")
	type(h, label, x, py, 15, accent, 0, head)
	var seq = c.course + 1
	var count = c.COURSES.size()
	if sel == c.FREE:
		seq = c.district + 1
		count = c.bases.size()
	if sel == c.STYLE:
		seq = c.arena + 1
		count = c.arenas.size()
	if sel == c.SERIES:
		seq = c.series.cup + 1
		count = c.series.LEGS.size()
	type(h, "%02d   /   %02d" % [seq, count], x + 420., py, 14, soft, 2, mono, .63)
	var t = c.selected_route()
	var open = sel == c.FREE or sel == c.STYLE
	var title = c.text(h, c.lookup[c.row()[0]].title) if open else c.text(h, t.title)
	var km = "%.2f km" % (t.metres * .001)
	var sub = t.start + "   →   " + t.end
	if h.cn:
		sub = (
			sub
			. replace("Circular Quay", "环形码头")
			. replace("Manly Wharf", "曼利码头")
			. replace("Olympic Park Wharf", "奥林匹克公园码头")
			. replace("Darling Harbour", "达令港")
			. replace("Cockle Bay", "考克尔湾")
			. replace("Fort Denison", "丹尼森堡")
			. replace("Cockatoo Island", "鹦鹉岛")
			. replace("Harbour Bridge", "海港大桥")
			. replace("Walsh Bay", "沃尔什湾")
			. replace("South Head", "南岬")
		)
	if h.cn:
		sub = (
			sub
			. replace("Birkenhead Point", "伯肯黑德角")
			. replace("Woolwich", "伍尔维奇")
			. replace("Linley Point", "林利角")
			. replace("White Bay", "怀特湾")
			. replace("Rozelle Bay", "罗泽尔湾")
			. replace("Abbotsford", "阿伯茨福德")
			. replace("Canada Bay", "加拿大湾")
			. replace("Brays Bay", "布雷斯湾")
			. replace("Majors Bay", "梅杰斯湾")
		)
	if t.laps > 1:
		sub = h.l("Circuit     ·     2 laps", "环形赛道　·　2 圈")
	if sel == c.FREE:
		sub = (
			h.l("No time limit", "不限时")
			+ "   /   "
			+ str(c.book.data.seals.size())
			+ h.l(" of %d stamps" % c.sites.size(), " / %d 枚印记" % c.sites.size())
		)
	if sel == c.STYLE:
		sub = (
			h.l("Windsurf     ·     120 s", "帆板　·　120 秒")
			if c.settings[c.STYLE]
			else h.l("Jet ski     ·     90 s", "水上摩托　·　90 秒")
		)
	var league = c.series.current(c)
	if sel == c.SERIES:
		title = c.text(h, c.series.TITLES[c.series.cup])
		sub = h.l("Stage %d / 3    ·    ", "第 %d / 3 站　·　") % (league.scores.size() + 1) + c.text(h, t.title)
	for j in [-1, 1]:
		var bx = x + (0. if j < 0 else 377.)
		var b = Rect2(bx, py + 20., 44., 55.)
		var hover = hot(b, "route", j)
		if hover:
			h.tag_box(b, Color("215560c3"), 5)
		chev(h, bx + 22., py + 46., j, accent if hover else pale, 8.5)
	fit(h, title, x + 210., py + 49., 29., pale, 329., 1, head)
	fit(h, sub, x + 210., py + 77., 16., soft, 344., 1, h.regular)
	var ride = Rect2(x, py + 107., 421., 65.)
	var start = hot(ride, "start")
	slash(h, x, ride.position.y, 411., 65., 10., Color("b7ffec") if start else accent)
	var launch_text = (
		h.l("CONTINUE", "继续杯赛") if sel == c.SERIES and league.scores.size() > 0 else h.l("START", "出　发")
	)
	type(h, launch_text, x + 31., ride.position.y + 41., 24, dark, 0, head)
	type(h, layout.position("A") if p else "RETURN", x + 336., ride.position.y + 39., 14, dark, 2, mono)
	arrow(h, x + 376., ride.position.y + 33., .0, dark, 18.)
	var mx = edge - 305.
	var my = H - 248. - top
	mini_course(h, r, c, t, mx, my, 305., 122.)
	var info = km + "     " + str(t.places.size()) + h.l(" gates", " 道航标")
	if open:
		info = h.l("Bay discovery", "港湾探索") if sel == c.FREE else h.l("Skill run", "技巧挑战")
	type(h, info, mx, my + 150., 17, pale, 0, head, .93)
	var prior = c.book.data.results.get(c.selected_key(), {})
	var score = (
		("PB  " + (str(int(prior.value)) if sel == c.STYLE else r.stamp(prior.value)))
		if not prior.is_empty() and sel in [c.RACE, c.TRIAL, c.STYLE]
		else ""
	)
	if score == "":
		score = h.l("NEW", "未挑战") if not open and sel != c.CRUISE else "TIDEWAY"
	if sel == c.SERIES:
		score = h.l("BEST  %d / 27", "最佳  %d / 27") % league.best if league.best > 0. else h.l("3 STAGES", "共 3 站")
	type(h, score, edge, my + 150., 14, accent, 2, mono, .95)
	var label_y = H - 37.
	var command = h.l(
		"↑ ↓    Mode      ← →    Route      Tab    Options      1    Manly      2    Olympic Park",
		"↑ ↓   玩法　　← →   路线　　Tab   选项　　1   曼利　　2   奥林匹克公园"
	)
	if p:
		var prefix = layout.profile(h) if layout.is_nintendo else h.l("Gamepad", "手柄")
		command = (
			prefix
			+ "     ·     "
			+ h.l("↑ ↓   Mode     ← →   Route     X   Options     A   Start", "↑ ↓  玩法　　← →  路线　　X  选项　　A  出发")
		)
		if layout.solo:
			command = h.l(
				"Joy-Con    ·   Stick   Select     ←   Options     ↑   Controls     ↓   Start",
				"单只横握　·　摇杆　选择　　左键　选项　　上键　操作　　下键　出发"
			)
		if layout.is_nintendo:
			command += "     " + layout.label("Start") + h.l("   Toolbar", "  顶栏")
	var test_box = Rect2(edge - 438., H - 67., 195., 41.)
	var test_hot = hot(test_box, "padcheck")
	var test_tag = (("Stick" if layout.solo else "L3") if p else "G") + h.l("    Controller test", "　手柄检测")
	h.tag_box(test_box, Color("234d56") if test_hot else Color("0b2b36d8"), 8, 1)
	type(h, test_tag, test_box.get_center().x, label_y - 3., 15, accent, 1, body)
	fit(h, command, x, label_y, 15, soft, test_box.position.x - x - 22., 0, body)
	var play = Rect2(edge - 231., H - 65., 231., 37.)
	var see = hot(play, "film")
	type(
		h,
		(("SR" if layout.solo else "R3") if p else "Shift + P") + h.l("   /   Play film   ▶", "   /   观看短片   ▶"),
		edge,
		label_y,
		15,
		accent if see else pale,
		2,
		body,
		.84
	)
	var about = Rect2(x - 5., H - 29., 224., 28.)
	var highlighted = hot(about, "credits") or c.toolbar == "credits"
	type(h, h.l("F1    Credits & data", "F1    制作与数据来源"), x, H - 11., 14, accent if highlighted else soft, 0, body)
	if c.attract:
		var ferry_link = Rect2(x + 220., H - 29., 206., 28.)
		var emphasis = hot(ferry_link, "ferry") or c.toolbar == "ferry"
		type(h, h.l("F3    Ferry tour", "F3    渡轮之旅"), x + 225., H - 11., 14, accent if emphasis else soft, 0, body)
	credits(h)


func fit_map(_club):
	map_center = Vector2(-3130., -2150.)
	zoom = 1.


func clamp_center():
	map_center = map_center.clamp(Vector2(-14750., -8460.), Vector2(8950., 2480.))


func world(p):
	return (p - chart.get_center()) / maxf(.0001, ppm) + map_center


func charted(p):
	return chart.get_center() + (p - map_center) * ppm


func open_map(r, c):
	c.inlets.active = false
	pin = c.focus if c.focus >= 0 else c.nearest_site(r.pos, true)
	if pin < 0:
		pin = c.nearest_site(r.pos)
	fit_map(c)


func locate(r, c, i):
	pin = posmod(i, c.sites.size())
	var p = c.point2(c.sites[pin].point)
	if zoom > 1.11 or chart.size.x < 96. or not chart.grow(-48.).has_point(charted(p)):
		map_center = p
	c.chime.hit("tap", .481, .93 + pin * .0037)
	r.ui.queue_redraw()


func bump(r, c, delta):
	if c.inlets.active:
		c.inlets.choose_area(r, c, c.inlets.bay + delta)
		return
	locate(r, c, pin + delta)


func pick(r, c, p):
	if c.inlets.active:
		c.inlets.pick(r, c, p)
		return
	var nearest = c.nearest_site(world(p))
	if nearest >= 0 and charted(c.point2(c.sites[nearest].point)).distance_to(p) < 26.:
		if pin == nearest:
			c.select_map(r, pin)
		else:
			locate(r, c, nearest)
		return
	var q = world(p)
	if not r.safe(q) or r.near_hull(q):
		c.chime.hit("miss")
		map_center = q
		clamp_center()
		zoom = clampf(zoom * 1.54, 1., 17.)
		r.ui.queue_redraw()
		return
	c.focus = -1
	c.goal = true
	c.aim = q
	c.aim_name = ""
	c.resume(r)
	c.tell(r, "Custom waypoint   /   N   Chart", "已标记水面　　N 地图")
	c.chime.hit("near")


func dot(h, p, ink, selected = false, inside = false):
	if selected:
		h.ui.draw_circle(p, 17.1, Color(ink, .22), true, -1., true)
		h.ui.draw_circle(p, 14.7, pale, false, 1.53, true)
	h.ui.draw_circle(p, 8.9 if selected else 6.74, night, true, -1, true)
	h.ui.draw_circle(p, 7.12 if selected else 4.93, ink, inside, 2.1 if not inside else -1., true)


func route_trace(h, c, key, col):
	var data = c.routes[key].points
	var edges = PackedVector2Array(
		[chart.position, Vector2(chart.end.x, chart.position.y), chart.end, Vector2(chart.position.x, chart.end.y)]
	)
	var line_ = PackedVector2Array()
	for a in data:
		line_.append(charted(c.point2(a)))
	for arc in Geometry2D.intersect_polyline_with_polygon(line_, edges):
		if arc.size() > 1:
			h.path(arc, Color(night, .822), 5.1)
			h.path(arc, col, 2.3)


func chart_reader(h, r, c, x, y, right):
	# Show a preview on hover so the whole chart can be explored without
	# dropping a pin. Controllers get the water area of the selected stamp.
	var follow = not r.gamepad.active and chart.has_point(aim_point)
	var pt = world(aim_point) if follow else c.point2(c.sites[pin].point)
	var i = c.local_names.sample_index(pt)
	if i < 1 or i > c.local_names.catalogue.size():
		return
	var distance = h.distance_fmt(pt.distance_to(r.pos))
	var label = c.local_names.catalogue[i - 1][0]
	var at = right - 91.
	var room = at - (x + 407.)
	if room < 115.:
		return
	fit(h, label, at, y, 19, pale, room, 2, head)
	fit(h, distance, right, y, 16, accent, 81., 2, mono)


func map_page(h, r, c):
	buttons.clear()
	hot_buttons.clear()
	var w = h.w
	var height = h.h
	var x = maxf(42., w * .036)
	var y = 47.
	var gap = 43.
	var side = 409.
	var right = w - x
	var left = right - side
	h.ui.draw_rect(Rect2(0., 0., w, height), Color("03141ff4"))
	flagship(h, x, y + 11., .79)
	var browsing = c.inlets.active
	var page_name = h.l("Landmarks", "地标印记") if browsing else h.l("Bays", "沿岸机位")
	chip(
		h,
		x + 226.,
		y - 2.,
		146.,
		(r.gamepad.layout.position("Y") if r.gamepad.active else "I") + "    " + page_name,
		"bayview"
	)
	var progress = c.book.data.seals.size()
	var title_view = h.l("Landmark stamps", "地标印记") + "     %02d / %02d" % [progress, c.sites.size()]
	if browsing:
		title_view = (
			h.l("%d groups    /    %d views", "%d 组    /    %d 机位")
			% [c.inlets.areas.size(), c.inlets.points.size()]
		)
	fit(h, title_view, left, y + 27, 19, pale, side - 154., 0, head)
	chip(
		h,
		right - 140.,
		y - 2.,
		140.,
		(r.gamepad.layout.position("B") if r.gamepad.active else "Esc") + h.l("    Ride", "　继续"),
		"resume"
	)
	var my = y + 71.
	chart = Rect2(x, my, left - x - gap, height - my - 139.)
	ppm = minf(chart.size.x / 21200., chart.size.y / 10400.) * zoom
	var area = Rect2((world(chart.position) + Vector2(15714., 9500.)) * .25, chart.size / ppm * .25)
	h.ui.draw_rect(chart, Color("061826"))
	atlas_region(h, chart, area, Color(.94, 1., 1., .97))
	h.ui.draw_rect(chart, Color("071c2f38"))
	route_trace(h, c, "quay", Color("f2d2859c"))
	route_trace(h, c, "east", Color("6de3c7b8"))
	route_trace(h, c, "olympic", Color("f09965d6"))
	h.ui.draw_rect(chart, rule, false, 1.)
	var guidepoint = c.inlets.centers[c.inlets.slot] if browsing else c.point2(c.sites[pin].point)
	c.navigator.trace(h, r, c, self, guidepoint)
	c.local_names.label_chart(h, r, c, self)
	if browsing:
		c.inlets.draw_points(h, r, c, self)
		fit(h, c.inlets.named(h, c.inlets.slot), left - gap, my - 41., 19, accent, left - gap - x - 394., 2, head)
	else:
		chart_reader(h, r, c, x, my - 41., left - gap)
	var center = charted(r.pos)
	# Paint the selected destination last. Keep symbols inside the chart.
	for j in 0 if browsing else c.sites.size() + 1:
		if j == pin:
			continue
		var k = pin if j == c.sites.size() else j
		var site = c.sites[k]
		var pt = charted(c.point2(site.point))
		if not chart.grow(-18.).has_point(pt):
			continue
		var got = c.book.data.seals.has(site.id)
		var chosen = k == pin
		dot(h, pt, gold if got else (accent if chosen else pale), chosen, got or chosen)
		if chosen:
			var s = c.text(h, site.title)
			var size = length(head, s, 17) + 30.
			var lx = clampf(pt.x, chart.position.x + size * .5 + 9., chart.end.x - size * .5 - 9.)
			var ly = pt.y - 32. if pt.y > chart.position.y + 75. else pt.y + 42.
			h.tag_box(Rect2(lx - size * .5, ly - 22., size, 32.), dark, 6)
			type(h, s, lx, ly, 17, pale, 1, head)
	if chart.grow(-16.).has_point(center):
		var u = Vector2.UP.rotated(r.yaw)
		var side1 = u.rotated(PI * .5)
		h.ui.draw_circle(center, 11., dark, true, -1, true)
		h.ui.draw_colored_polygon(
			PackedVector2Array(
				[center + u * 13., center - u * 9. - side1 * 8., center - u * 4., center - u * 9. + side1 * 8.]
			),
			warm
		)
	for j in 2:
		var b = Rect2(chart.end.x - 61., my + 18. + 48. * j, 42., 42.)
		var focused = hot(b, "zoom", 1 if j == 0 else -1)
		h.tag_box(b, accent if focused else dark, 6, 1)
		type(
			h,
			"+" if j == 0 else "−",
			b.get_center().x,
			b.get_center().y + 8.,
			24,
			dark if focused else pale,
			1,
			head
		)
	chip(h, chart.end.x - 109., my + 118., 90., h.l("Fit", "全览"), "frame")
	var units = 1000 if zoom < 2. else (500 if zoom < 5. else 100)
	var at = Vector2(chart.position.x + 25., chart.end.y - 26.)
	h.tag_box(Rect2(at.x - 9., at.y - 29., maxf(114., units * ppm + 18.), 39.), Color("061a29db"), 5)
	line(h, at.x, at.y, at.x + units * ppm, at.y, pale, 3.)
	type(h, "%d m" % units, at.x, at.y - 9., 13, pale, 0, mono)
	type(h, "N   ↑", chart.end.x - 21., chart.end.y - 21., 16, pale, 2, head, .76)
	if browsing:
		c.inlets.panel(h, r, c, self, left, my, right)
		return
	# Place list remains legible at any zoom. One column, continuous scrolling.
	var rows = 8
	var row_h = 48.
	var start = clampi(pin - 3, 0, c.sites.size() - rows)
	for j in rows:
		var k = j + start
		var item = c.sites[k]
		var selected = k == pin
		var i_y = my + j * row_h
		var b = Rect2(left, i_y, side, row_h - 4.)
		var mouse = hot(b, "locate", k)
		if selected:
			h.tag_box(b, Color("16433f"), 5)
		elif mouse:
			h.tag_box(b, Color("153241"), 5)
		var got = c.book.data.seals.has(item.id)
		type(h, "%02d" % (k + 1), left + 13., i_y + 28, 15, accent if selected else soft, 0, mono)
		fit(
			h,
			c.text(h, item.title),
			left + 58.,
			i_y + 29,
			19,
			accent if selected else pale,
			219.,
			0,
			head if selected else body
		)
		type(h, h.distance_fmt(r.pos.distance_to(c.point2(item.point))), right - 49., i_y + 28, 14, soft, 2, mono)
		dot(h, Vector2(right - 22., i_y + 22), gold if got else soft, false, got)
	var site = c.sites[pin]
	var v_y = my + 400.
	var left_secs = height - 159. - v_y
	fit(h, c.text(h, site.title), left, v_y + 35., 27, pale, side - 111., 0, head)
	var got = c.book.data.seals.has(site.id)
	type(
		h,
		h.l("Collected", "已收集") if got else h.l("Find this spot", "待探索"),
		right,
		v_y + 34.,
		16,
		gold if got else accent,
		2
	)
	fit(h, c.text(h, site.clue), left, v_y + 74., 16, soft, side, 0, h.regular)
	type(
		h,
		h.l("Within %d m to collect", "驶入 %d 米范围即可收集") % int(site.radius),
		left,
		v_y + 103.,
		16,
		accent if not got else soft,
		0,
		body
	)
	var base = c.go_position(c.bases[int(site.launch)])
	var travel_note = (
		h.l("Ride from launch", "从下水点航行") + "    /    " + h.distance_fmt(base.distance_to(c.point2(site.point)))
	)
	if c.navigator.page_metres > 0.:
		travel_note = (
			h.l("Water route", "水路")
			+ "   "
			+ h.distance_fmt(c.navigator.page_metres)
			+ "      ·      "
			+ h.l("From launch", "下水点起")
			+ "   "
			+ h.distance_fmt(base.distance_to(c.point2(site.point)))
		)
	fit(h, travel_note, left, v_y + 137., 15, soft, side, 0, body)
	var by = height - 188.
	var mark = Rect2(left, by, side * .524, 51.)
	h.tag_box(mark, pale if hot(mark, "pin", pin) else accent, 6)
	type(
		h,
		(r.gamepad.layout.position("A") if r.gamepad.active else "Return") + h.l("    Mark", "　标记目的地"),
		mark.get_center().x,
		by + 32.,
		16,
		dark,
		1,
		body
	)
	var travel = Rect2(mark.end.x + 13., by, right - mark.end.x - 13., 51.)
	h.tag_box(travel, Color("225063") if hot(travel, "jump", pin) else Color("133342"), 6, 1)
	type(
		h,
		(r.gamepad.layout.position("X") if r.gamepad.active else "Space") + h.l("   Travel", "　附近出发"),
		travel.get_center().x,
		by + 32.,
		16,
		pale,
		1,
		body
	)
	var help = (
		h
		. l(
			"↑ ↓   Choose     •     Tab   Nearest uncollected     •     Drag to pan, scroll to zoom and click open water to set a waypoint.",
			"↑ ↓   选择地标　　Tab   最近未收集　　拖动地图，滚轮缩放，点击水面自定目的地。"
		)
	)
	if r.gamepad.active:
		help = r.gamepad.layout.prompts(
			h.l(
				"↑ ↓   Select     ← →   Skip six     L3   Nearest uncollected     LT / RT   Highlights / Homes",
				"↑ ↓  选择　　← →  跳六处　　L3  最近未收集　　LT / RT  精选 / 住宅"
			)
		)
	fit(h, help, x, height - 85., 17, pale, right - x - 282., 0, body)
	type(h, h.l("Routes are for play only.", "航线仅供游戏使用。"), x, height - 48., 14, soft, 0, h.regular)
	type(
		h,
		(
			(("±" if r.gamepad.layout.solo else "R3") if r.gamepad.active else "Backspace")
			+ h.l("    Clear destination", "　清除目的地")
		),
		right,
		height - 85.,
		16,
		soft,
		2
	)
	credits(h)


func live_button(h, x, y, w, t, act, value = 0):
	var b = Rect2(x, y, w, 34.)
	h.tag_box(b, Color("041722c9"), 7)
	hot_buttons.append([b, act, value])
	type(h, t, x + w * .5, y + 22., 14, pale, 1, body, .27)


func pill(h, txt, y, col = Color.WHITE, size = 17, opacity = 1., max_width = 814.):
	var width = minf(max_width, length(body, txt, size) + 43.)
	var box = Rect2((h.w - width) * .5, y - 26., width, 40.)
	h.tag_box(box, Color(night, .833 * opacity), 20)
	fit(h, txt, h.w * .5, y + 1., size, Color(col, opacity), width - 32., 1, body)


func pace(h, r, c):
	var pad = r.gamepad.active
	var rim = h.w - 39.
	var gap = r.pos.distance_to(r.route[r.gate])
	var bearing = angle_difference(r.yaw, c.yaw_toward(r.route[r.gate] - r.pos))
	var n = r.route.size() - 1
	var cruise = c.current == c.CRUISE
	var race = c.current == c.RACE
	var is_loop = c.route_data.laps == 2
	var laps = "  /  " + h.l("Lap ", "第 ") + str(1 if r.gate <= n / 2 else 2) + h.l(" / 2", " 圈") if is_loop else ""
	h.shade(85., 48., 478., 235., .92)
	h.shade(rim - 17., 68., 372., 238., .952)
	var label = h.l("CRUISE", "观景巡航") if cruise else h.l("RACE", "竞速") if race else h.l("TIME TRIAL", "计时赛")
	if c.series.live:
		label = c.text(h, c.series.TITLES[c.series.entered]) + "  %d / 3" % c.series.round_no
	var col = warm if c.warning and not cruise else accent
	h.mark(Vector2(39., 33.), .891, col)
	type(h, label + "   /   " + c.text(h, c.route_data.title) + laps, 74., 47., 15, pale, 0, body, .845)
	fit(h, (c.route_data.cn if h.cn else c.route_data.places)[r.gate - 1], 38., 86., 30., pale, 378., 0, head)
	var b = h.distance_fmt(gap)
	var width = length(h.digits, b, 22.)
	type(h, b, 40., 116., 22, col, 0, h.digits, .762)
	arrow(h, 62. + width, 108., bearing - PI * .5, col, 14.)
	var x = width + 87.
	if not cruise and r.gate < n:
		var angle = rad_to_deg(
			(r.route[r.gate] - r.route[r.gate - 1]).angle_to(r.route[r.gate + 1] - r.route[r.gate])
		)
		if absf(angle) > 19.:
			var sign_ = 1 if angle > .0 else -1
			var t = h.l("RIGHT", "右弯") if sign_ > 0 else h.l("LEFT", "左弯")
			type(
				h,
				t + "  %d°" % roundi(absf(angle)),
				x,
				115.,
				15,
				Color("ffcb81") if gap < 140. else pale,
				0,
				body,
				.863
			)
	type(h, h.l("GATE", "航标") + "    %02d   /   %02d" % [r.gate, n], rim, 46., 16, accent, 2, body, .896)
	type(h, r.stamp(r.elapsed + c.penalty), rim, 89., 42, pale, 2, h.digits, .78)
	var edge = 174.
	h.grade(
		Vector2(rim - edge, 102.),
		edge,
		clampf(c.road.score(r.pos, r.gate) / maxf(1., c.road.length), .0, 1.),
		accent,
		Color("c4e8f252"),
		3.2
	)
	if race:
		var rank = c.pack.rank
		h.shade(86., 185., 251., 174., .686)
		type(h, "%d" % rank, 40., 180., 53, pale, 0, h.digits, .67)
		type(h, "/ 4", 74., 179., 23, soft, 0, h.digits, .51)
		var t = c.pack.course_lead
		var gap_txt = h.l("LEADING", "领先") if rank == 1 else h.l("TO LEADER", "距领骑")
		type(h, gap_txt, 116., 157., 13, soft, 0, body, .873)
		type(h, h.distance_fmt(absf(t)), 116., 181., 20, accent if rank == 1 else pale, 0, h.digits, .913)
		if c.pack.tow > .035:
			h.grade(Vector2(41., 203.), 141., c.pack.tow, gold, Color("aad3e66a"), 4.)
			type(h, h.l("SLIPSTREAM", "跟艇提速"), 41, 230., 14, gold, 0, body, .84)
	elif cruise:
		type(h, c.setting(h, c.CRUISE), rim, 136., 16, pale, 2, body, .71)
	else:
		var t = r.stamp(c.course_best) if c.course_best > 0. else r.stamp(c.medal_times[2])
		var d = (h.l("BEST", "最佳") if c.course_best > 0. else h.l("GOLD", "金牌")) + "    " + t
		type(h, d if c.valid else h.l("PRACTICE", "练习中"), rim, 136., 16, pale if c.valid else warm, 2, body, .84)
		if c.valid and c.show_ghost:
			var info = ""
			var ink = pale
			if not c.holder.is_empty():
				var lead = c.ghost_lead
				var sign_ = h.l("AHEAD", "领先") if lead > 0. else h.l("BEHIND", "落后")
				info = (
					"PB    "
					+ (h.l("EVEN", "并驾齐驱") if absf(lead) < 1. else sign_ + "   " + h.distance_fmt(absf(lead)))
				)
				ink = accent if lead >= -1. else Color("ffc187")
			elif c.course_best > 0. and r.elapsed > c.course_best:
				info = h.l("PB    FINISHED", "个人回放已到达终点")
			elif c.elapsed < 6.:
				info = h.l("Set your first ghost", "建立个人回放")
			if info != "":
				type(h, info, rim, 161., 16, ink, 2, body, .84)
	var age = c.elapsed - c.last_pass
	if not cruise and age >= 0. and age < 3.7 and not c.events.is_empty():
		var alpha = (1. - smoothstep(2.891, 3.622, age)) * smoothstep(.0, .129, age)
		var t = h.l("GATE", "航标") + " %02d" % c.events.size()
		var tint = accent
		if c.initial.get("times", []).size() > 0:
			t += "     %+.2f s" % c.compare
			if c.compare > .003:
				tint = Color("ffba78")
		elif c.combo > 0:
			t += "    " + h.l("APEX", "切线") + " ×%d" % c.combo
		else:
			t += "    " + r.stamp(c.events[-1])
		pill(h, t, 89. - 14. * smoothstep(.17, 1., age), tint, 16, alpha)
	if not cruise:
		h.gate_pointer(r)


func radar(h, r, c, p, s, rad):
	if not c.live:
		return
	var targets = []
	if c.current == c.RACE:
		for b in c.pack.riders:
			if b.time > .0:
				continue
			targets.append([b.pos, c.pack.INK[b.id], false])
	elif c.current == c.TRIAL and not c.holder.is_empty():
		targets.append([Vector2(c.holder[1], c.holder[2]), pale, false])
	elif c.current == c.FREE:
		for i in c.sites.size():
			var a = c.sites[i]
			targets.append([c.point2(a.point), gold if c.book.data.seals.has(a.id) else accent, i == c.focus])
		if c.goal:
			targets.append([c.aim, accent, true])
		if c.goal or c.focus >= 0:
			c.navigator.mini(h, r, p, s, rad)
	for a in targets:
		var delta = (a[0] - r.pos) * s
		var focused = a[2]
		if delta.length() > rad - 5. and not focused:
			continue
		if focused and c.current == c.FREE and c.navigator.follows(r, a[0]):
			if delta.length() > rad - 5.:
				delta = (c.navigator.guide - r.pos) * s
				if delta.length() < rad - 5.:
					continue
		elif focused:
			line(
				h,
				p.x,
				p.y,
				p.x + delta.limit_length(rad - 7.).x,
				p.y + delta.limit_length(rad - 7.).y,
				Color(accent, .645),
				2.
			)
		if delta.length() < 17. and c.current != c.FREE:
			delta = delta.normalized() * 17.
		var pin_ = p + delta.limit_length(rad - 6.)
		var size = 6.4 if focused else 4.1
		h.ui.draw_circle(pin_, size + 1.4, dark, true, -1., true)
		h.ui.draw_circle(pin_, size, a[1], true, -1., true)
		if focused:
			h.ui.draw_circle(pin_, size + 3., pale, false, 1.4, true)


func compass(h, r, p, radius_, show_ring = true):
	if r.orbit:
		return
	var d = p - r.pos
	var bearing = angle_difference(r.yaw, atan2(d.x, -d.y))
	var q = r.point(p, .19)
	var centre = r.cam.unproject_position(q)
	var x = clampf(centre.x, 84., h.w - 84.)
	var y = clampf(centre.y - 27., 185., h.h * .519)
	var visibility = 1. - smoothstep(594., 1737., d.length())
	if r.cam.is_position_behind(q):
		x = 64. if bearing < .0 else h.w - 64.
		y = h.h * .414
	var alpha = .913 - .27 * (1. - visibility)
	var at = Vector2(x, y)
	h.ui.draw_circle(at, 14., Color(night, .735), true, -1., true)
	h.ui.draw_circle(at, 13., Color(accent, alpha), false, 1.65, true)
	arrow(h, x, y, bearing - PI * .5, accent, 11.)
	if show_ring and d.length() > radius_ and d.length() < 385.:
		var prev = null
		for i in 65:
			var a = r.point(p + Vector2.from_angle(i * TAU / 64.) * radius_, .121)
			if r.cam.is_position_behind(a):
				prev = null
				continue
			var proj = r.cam.unproject_position(a)
			if prev != null and i % 3 != 0:
				h.line(prev, proj, Color(accent, .454 * visibility), 1.522)
			prev = proj


func log_ride(h, r, c):
	var n = c.nearest_site(r.pos)
	var a = c.sites[c.focus] if c.focus >= 0 else c.sites[n]
	var target = c.aim if c.goal else c.point2(a.point)
	var d = target - r.pos
	var destination = c.focus >= 0 or c.goal
	h.shade(56., 52., 449., 229., .94)
	h.mark(Vector2(40, 35), .896, accent)
	var place = c.local_names.place(r.pos, c.elapsed)
	var context = place if place != "" else h.l("EXPLORE", "自由探索")
	var guided = destination and c.navigator.follows(r, target)
	var aim_here = c.navigator.guide if guided else target
	var range_text = h.distance_fmt(c.navigator.length_left if guided else d.length())
	var toward = aim_here - r.pos
	var target_kind = (
		h.l("WATER ROUTE", "水路引导") if guided else (h.l("BEARING", "直线方位") if destination else h.l("NEARBY", "附近地标"))
	)
	var avoid = guided and c.navigator.yielding
	if avoid:
		target_kind = h.l("CROSSING TRAFFIC", "注意来船")
	fit(h, context + "   /   " + target_kind, 75., 48., 17, gold if avoid else pale, 379., 0, head)
	var goal_text = c.aim_name if not c.aim_name.is_empty() else h.l("Pinned location", "自选标记")
	fit(h, goal_text if c.goal else c.text(h, a.title), 39., 88., 31, pale, 420., 0, head)
	type(h, range_text, 41., 119., 22, accent, 0, h.digits, .81)
	arrow(
		h,
		64. + length(h.digits, range_text, 22.),
		111.,
		angle_difference(r.yaw, atan2(toward.x, -toward.y)) - PI * .5,
		accent,
		14.
	)
	h.shade(h.w - 78., 58., 309., 155., .91)
	type(
		h,
		h.l("STAMPS", "地标印记") + "   %02d   /   %02d" % [c.book.data.seals.size(), c.sites.size()],
		h.w - 40.,
		47.,
		16,
		gold,
		2,
		head,
		.68
	)
	live_button(
		h,
		h.w - 180.,
		64.,
		141.,
		(
			r.gamepad.layout.label("Back") + h.l("   Chart", "　地图")
			if r.gamepad.active
			else h.l("N   Open map", "N　打开地图")
		),
		"map"
	)
	if destination:
		compass(h, r, aim_here, 31. if c.goal else a.radius, aim_here == target)
	if c.stamp >= 0 and c.elapsed - c.stamped_at < 5.47:
		var item = c.sites[c.stamp]
		var alpha = 1. - smoothstep(4.41, 5.46, c.elapsed - c.stamped_at)
		var w = h.w * .5
		var y = 99. - 11. * smoothstep(.01, .52, c.elapsed - c.stamped_at)
		h.tag_box(Rect2(w - 233., y - 48., 466., 83.), Color(night, .791 * alpha), 10)
		type(
			h,
			(h.l("STAMPED", "收集成功") if c.star else h.l("ARRIVED", "已到达")) + "   /   " + c.text(h, item.title),
			w,
			y - 12.,
			22,
			Color(gold, alpha),
			1,
			head
		)
		fit(h, c.text(h, item.clue), w, y + 15., 16, Color(pale, alpha), 436., 1, body)


func points(h, r, c):
	var m = c.style
	var left = maxf(.0, m.limit - r.elapsed)
	var goal = 0
	for target in m.medal:
		if m.points >= target:
			goal += 1
	h.shade(82., 83., 534., 255., .952)
	h.shade(h.w - 66., 53., 364., 204., .945)
	type(h, h.l("FREESTYLE", "花式挑战") + "     /     " + c.setting(h, c.STYLE), 41., 48., 16, accent, 0, head, .849)
	type(h, str(m.points), 39., 105., 54, pale, 0, h.digits, .91)
	type(h, "PTS", 54. + length(h.digits, str(m.points), 54), 102., 17, accent, 0, head, .878)
	for j in 3:
		var x = 41. + j * 60.
		var v = (
			(float(m.points) if j == 0 else float(m.points - m.medal[j - 1]))
			/ maxf(1., float(m.medal[j] if j == 0 else m.medal[j] - m.medal[j - 1]))
		)
		h.grade(Vector2(x, 122.), 55., v, [Color("f4ae86"), pale, gold][j], Color("ebffff5b"), 5.)
	type(
		h,
		h.l("TARGET", "目标") + "    " + str(m.medal[goal]) if goal < 3 else h.l("GOLD", "金牌"),
		41.,
		151.,
		15,
		gold,
		0,
		head,
		.912
	)
	type(h, h.l("TIME LEFT", "剩余时间"), h.w - 42., 48., 15, pale, 2, head, .88)
	type(h, r.stamp(left), h.w - 41., 101., 50, warm if left < 11. else pale, 2, h.digits, .87)
	var caption = h.l("Line", "动作组") + "   %02d" % (m.stage + 1) + "    /    " + m.cue(h, r)
	pill(h, caption, 58., pale, 18)
	for j in 3:
		rect(h, h.w * .5 - 57. + j * 39., 86., 34., 4., accent if j < m.task else Color("d8e4e791"))
	if m.combo > 0:
		var x = h.w * .5
		h.shade(x, 144., 183., 81., .74)
		type(h, "× %.2f" % (1. + .25 * (m.combo - 1)), x, 152., 32, accent, 1, h.digits, .845)
		h.grade(Vector2(x - 76., 167.), 152., (m.until - r.elapsed) / (12.4 if r.sail else 8.5), accent)
	if r.elapsed - m.last_award < 2.4:
		var fade_ = 1. - smoothstep(1.654, 2.34, r.elapsed - m.last_award)
		var v = c.text(h, m.title)
		if m.last_points > 0:
			v += "    +%d" % (m.last_points + m.stage_bonus)
		pill(h, v, 211., gold if m.stage_bonus else accent, 18, fade_)


func ready_set(h, r, c):
	var t = c.countdown
	var mid = h.w * .5
	var size = h.h
	var count = clampi(ceili(t), 1, 3)
	var go = t <= .0
	var text_ = str(count) if not go else h.l("GO", "出发")
	var progress = 1. - clampf(t - (count - 1), .0, 1.)
	var pulse = c.elapsed - c.launch if go else progress
	var alpha = 1. - smoothstep(.43, 1.09, pulse) if go else 1.
	var centre = Vector2(mid, size * .32)
	var radius = 63. + 8. * exp(-pulse * 12.)
	h.ui.draw_circle(centre, radius, Color(night, alpha * .689), true, -1, true)
	h.ui.draw_arc(centre, radius, -PI * .5, TAU - PI * .5, 91, Color(pale, .33 * alpha), 2.1, true)
	h.ui.draw_arc(
		centre, radius, -PI * .5, TAU * maxf(progress, .012) - PI * .5, 91, Color(accent, .94 * alpha), 4., true
	)
	type(
		h,
		text_,
		mid,
		centre.y + (16. if go else 28.),
		43 if go else 82,
		Color(accent if go else pale, alpha),
		1,
		head if go else h.digits,
		.14
	)


func skippers(h, r, c):
	if not c.current in [c.RACE, c.TRIAL] or not c.boats.render or r.orbit or r.aerial_view:
		return
	var taken = []
	for j in c.boats.rigs.size():
		var m = c.boats.rigs[j]
		if not m.visible:
			continue
		var p = m.position + Vector3.UP * 1.725
		var distance = m.position.distance_to(r.jet.position)
		if distance > 177. or r.cam.is_position_behind(p):
			continue
		var tag = r.cam.unproject_position(p)
		if tag.x < 65. or tag.x > h.w - 65. or tag.y < 172. or tag.y > h.h * .73:
			continue
		var opacity = 1. - smoothstep(134., 177., distance)
		if j == 3:
			opacity *= smoothstep(2.04, 5.43, distance)
		var title = c.pack.NAME[j] if j < 3 else h.l("PB", "最佳")
		var tint = c.pack.INK[j] if j < 3 else Color("8dfce7")
		var story = Rect2(tag.x - 30., tag.y - 29., 60., 21.5)
		for other in taken:
			if story.intersects(other):
				story.position.y = other.position.y - 22.5
		taken.append(story)
		var center = story.get_center()
		if distance < 92. or c.countdown > 0.:
			h.ui.draw_line(Vector2(tag.x, story.end.y + 1.), tag, Color(tint, opacity * .77), 1., true)
			h.ui.draw_rect(story, Color(night, opacity * .733))
			h.ui.draw_rect(Rect2(story.position, Vector2(2.3, story.size.y)), Color(tint, opacity))
			type(h, title, center.x + 1., center.y + 4.7, 13, Color(pale, .95 * opacity), 1, head, .0)
		h.ui.draw_circle(tag, 2.67, Color(tint, opacity), true, -1, true)


func ride(h, r, c):
	clear()
	var p = r.gamepad.active
	var cruise = c.current == c.CRUISE
	var free_ = c.current == c.FREE
	var heat = c.current == c.STYLE
	if not h.simple:
		if heat:
			points(h, r, c)
		elif free_:
			log_ride(h, r, c)
		else:
			pace(h, r, c)
		skippers(h, r, c)
		h.radar(r)
		if not heat:
			live_button(
				h,
				39.,
				h.h - ((308. if r.sail else 197.) if free_ else 184.),
				148.,
				(
					(
						(r.gamepad.layout.label("Start") + " › X" if free_ else r.gamepad.layout.label("Back"))
						+ h.l("   Modes", "　玩法")
					)
					if p
					else h.l("Enter   Modes", "回车　选择玩法")
				),
				"home"
			)
	else:
		if not r.free:
			h.gate_pointer(r)
		if heat:
			pill(h, "%d     ·     %s" % [c.style.points, r.stamp(maxf(.0, c.style.limit - r.elapsed))], 57., pale)
	h.meters(r)
	if c.countdown > .0 or c.elapsed - c.launch < 1.09:
		ready_set(h, r, c)
	var high = h.h - 39.
	var caption = ""
	var tint = pale
	if cruise:
		if h.simple and c.elapsed > 5.:
			caption = ""
		elif p:
			caption = h.l("↑   Take over          Y   Camera          Start   Help", "↑  接管驾驶　　 Y  视角　　 Start  帮助")
		else:
			caption = h.l(
				"T   Take over        C   View        Shift T   Auto camera", "T　接管驾驶　　 C　切换视角　　 Shift T　自动运镜"
			)
	elif not r.racing or (c.elapsed < 6.67 and not h.simple):
		if heat and r.sail:
			caption = h.l(
				"W / S    Trim         Z / X   Tack / Gybe        Build speed between turns",
				"W / S　调帆　　 Z / X　迎风 / 顺风换舷　　 出弯后重新加速"
			)
		elif heat:
			caption = h.l(
				"W    Throttle        A / D    Carve        G    Jump        Keep the chain alive",
				"W　油门　　 A / D　压弯　　 G　腾空　　 连续完成动作加分"
			)
		elif r.sail:
			caption = h.l(
				"W / S   Trim      Z / X   Tack / Gybe      B   Jet ski      N   Chart      I    Bays",
				"W / S　调帆　　 Z / X　迎风 / 顺风换舷　　 B　水上摩托　　 N　地图　　 I　沿岸"
			)
		elif free_:
			caption = h.l(
				"WASD   Ride     B   Windsurf     N   Chart     I   Bays     C   View     P   Help",
				"WASD　驾驶　　 B　帆板　　 N　地图　　 I　沿岸　　 C　视角　　 P　帮助"
			)
		else:
			caption = h.l(
				"W    Throttle      A / D   Steer      Space   Brake      C   View      P   Help",
				"W　油门　　 A / D　转向　　 空格　刹车　　 C　视角　　 P　帮助"
			)
		if p:
			caption = (
				h.l(
					"RT / LT   Trim       LB / RB   Tack / Gybe      Y   View       Start   Help",
					"RT / LT　调帆　　LB / RB　换舷　　Y　视角　　Start　帮助"
				)
				if r.sail
				else h.l(
					"RT   Ride       Left stick   Turn      B   Brake       A   Jump       Start   Help",
					"RT　油门　　 左摇杆　转向　　 B　刹车　　 A　起跳　　 Start　帮助"
				)
			)
	if p:
		caption = r.gamepad.layout.prompts(caption)
		if caption != "" and r.gamepad.layout.solo and not cruise:
			caption = (
				h.l("Stick ↑ ↓   Trim     SL / SR   Tack / Gybe     ±   Help", "摇杆前后　调帆　　SL / SR　换舷　　±　帮助")
				if r.sail
				else h.l(
					"SR / SL   Drive     Stick   Steer    →   Brake    ↓   Jump     ±   Help",
					"SR / SL　前进倒车　　摇杆　转向　　右键　刹车　　下键　起跳　　±　帮助"
				)
			)
	if c.warning and not free_ and not heat and not cruise:
		caption = (
			h.l("Missed gate     /     Turn back or press ", "错过航标　/　掉头，或按 ")
			+ ("↓" if p else "Backspace")
			+ h.l("", " 返回上一航标")
		)
		tint = warm
	if r.delay > .0 and r.notice != "":
		caption = h.ride_notice(r)
	elif r.sail and c.air_gap > 0.:
		caption = (
			h.l("Low span in %d m     /     Aim for the widest opening", "前方 %d 米桥底较低　/　驶向较宽桥孔中央")
			% ceili(c.air_gap)
		)
		tint = warm
	elif c.note_end > c.elapsed:
		caption = c.text(h, c.note)
		tint = accent
	if caption != "":
		pill(h, caption, high, tint, 16, 1., h.w - 497.)
	r.pointer_input.draw(h, r)
	credits(h)


func finish(h, r, c):
	clear()
	if c.series.live and not c.series.order_.is_empty():
		standings(h, r, c)
		return
	var x = h.w * .5 - 373.
	var y = h.h * .5 - 268.
	var top = y + 55.
	var right = x + 746.
	var pad = r.gamepad.active
	var pod = c.current == c.RACE
	var heat = c.current == c.STYLE
	var cruise = c.current == c.CRUISE
	var title = (
		h.l("Cruise complete", "巡航抵达")
		if cruise
		else h.l("Personal best", "刷新个人最佳") if c.pb and c.course_best > .0 else h.l("Run complete", "完成挑战")
	)
	if pod:
		title = [
			h.l("Victory", "夺得冠军"), h.l("Second place", "亚军"), h.l("Third place", "季军"), h.l("Fourth place", "第四名")
		][c.pack.rank - 1]
	if not c.valid and not cruise:
		title = h.l("Practice complete", "完成练习")
	rect(h, 0., 0., h.w, h.h, Color("04141f78"))
	h.tag_box(Rect2(x - 40., y, 826., 536.), Color("031a28f5"), 16, 1)
	h.mark(Vector2(x, top - 13.), 1., accent)
	type(h, "TIDEWAY    /    " + c.text(h, c.MODE[c.current]), x + 41., top, 17, accent, 0, head)
	var venue = c.text(h, c.lookup[c.arenas[c.arena][0]].title) if heat else c.text(h, c.route_data.title)
	type(h, venue, right - 138., top, 17, pale, 2, body)
	chip(h, right - 117., top - 26., 117., h.l("/    EN  ·  ZH", "/   English"), "lang")
	type(h, title, x - 3., top + 79., 51, pale, 0, head)
	if c.medal > 0:
		var col = [Color("f1a77a"), Color("d7eeff"), gold][c.medal - 1]
		var names = [["BRONZE", "铜牌"], ["SILVER", "银牌"], ["GOLD", "金牌"]]
		type(h, c.text(h, names[c.medal - 1]), right - 45., top + 72., 21, col, 2, head)
		var p = Vector2(right - 17., top + 65.)
		h.ui.draw_circle(p, 17., col, false, 3., true)
		h.ui.draw_circle(p, 12., col, true, -1, true)
	line(h, x, top + 113., right, top + 113., rule)
	var cells = []
	if heat:
		cells = [
			[h.l("Score", "总得分"), str(c.style.points)],
			[h.l("Best combo", "最长连击"), "×%d" % c.style.best],
			[h.l("Moves", "完成动作"), str(c.style.waves)],
			[h.l("Sets", "动作组"), str(c.style.stage)]
		]
	else:
		cells = [
			[h.l("Time", "完成用时"), r.stamp(c.value)],
			[h.l("Distance", "实际航程"), "%.2f km" % (c.actual_trip * .001)],
			[h.l("Gates", "航标"), str(r.gate)],
			[h.l("Contacts", "碰撞次数"), str(r.count)]
		]
	for k in cells.size():
		var q = x + [0., 247., 472., 647.][k]
		type(h, cells[k][0], q, top + 158., 16, soft)
		type(h, cells[k][1], q, top + 214., 43, pale, 0, h.digits)
	var tag = h.l("New record", "新纪录") if c.pb else h.l("Personal best", "个人最佳")
	var best = (
		maxf(c.value, c.course_best) if heat else minf(c.value, c.course_best) if c.course_best > .0 else c.value
	)
	var rec = tag + "    " + (str(int(best)) if heat else r.stamp(best))
	if cruise:
		rec = h.l("Take over at the last waypoint, or cruise another route.", "留在终点继续驾驶，或选择下一段巡航。")
	if not c.valid and not cruise:
		rec = h.l("Recovery used. Your saved time is unchanged.", "本次用了航标救援，保留上次有效纪录。")
	if not c.book.message.is_empty():
		rec = h.l("Could not save. This result is held in memory.", "存档失败，成绩暂存在本次游戏中。")
	fit(h, rec, x, top + 276., 20., accent, 738., 0, head)
	var detail = ""
	if heat:
		detail = (
			(h.l("Tacks %d     •     Gybes %d", "迎风换舷 %d 次　　顺风换舷 %d 次") % [c.style.count[1], c.style.count[2]])
			if r.sail
			else (
				h.l("Carves %d     •     Reversals %d     •     Landings %d", "压弯 %d 次　　反切 %d 次　　落水 %d 次")
				% [c.style.count[1], c.style.count[2], c.style.count[0]]
			)
		)
	elif pod:
		detail = (
			h.l("Apex gates %d      •      Recovery +%.0f s", "精准过标 %d 次　　救援加时 %.0f 秒") % [c.perfect, c.penalty]
		)
	elif not cruise:
		detail = (
			h.l("Gold", "金")
			+ "   "
			+ r.stamp(c.medal_times[2])
			+ "     /     "
			+ h.l("Silver", "银")
			+ "   "
			+ r.stamp(c.medal_times[1])
			+ "     /     "
			+ h.l("Bronze", "铜")
			+ "   "
			+ r.stamp(c.medal_times[0])
		)
	else:
		detail = c.setting(h, c.CRUISE)
	type(h, detail, x, top + 317., 17, soft)
	line(h, x, top + 351., right, top + 351., rule)
	for j in 3:
		var b = Rect2(x + 258. * j, top + 388., 230., 54.)
		var hover = hot(b, ["restart", "free", "home"][j])
		h.tag_box(b, accent if j == 0 else (Color("205769") if hover else Color("163648")), 7)
		var key = r.gamepad.layout.position(["A", "Y", "B"][j]) if pad else ["Return", "F", "Esc"][j]
		type(
			h,
			key + "    " + [h.l("Retry", "再来一局"), h.l("Explore", "继续探索"), h.l("Modes", "选择玩法")][j],
			b.get_center().x,
			b.get_center().y + 6.,
			18,
			dark if j == 0 else pale,
			1,
			body
		)
	credits(h)


func standings(h, r, c):
	var s = c.series
	var x = roundf(h.w * .5) - 397.
	var y = roundf(h.h * .5) - 316.
	var w = 794.
	var right = x + w
	var level = c.setting(h, c.SERIES)
	var lead = s.position
	var headline = h.l("Series champion", "杯赛总冠军") if lead == 1 else h.l("Overall   # %d", "总排名　第 %d 名") % lead
	if not s.complete:
		headline = h.l("Stage %d   /   3", "第 %d 站　/　共 3 站") % s.round_no
	var road = s.heat_title(h, c, s.round_no - 1)
	rect(h, .0, .0, h.w, h.h, Color("04151dae"))
	h.tag_box(Rect2(x - 48., y - 8., w + 96., 648.), Color("031a28f8"), 17, 1)
	h.mark(Vector2(x, y + 38.), 1., accent)
	type(h, c.text(h, s.TITLES[s.entered]) + "   /   " + level, x + 42., y + 49., 18, accent, 0, head)
	chip(h, right - 121., y + 23., 121., h.l("/    EN  ·  ZH", "/   English"), "lang")
	fit(h, headline, x - 2., y + 118., 48., gold if s.complete and lead == 1 else pale, w - 311., 0, head)
	type(h, h.l("Stage time", "本站用时") + "    " + r.stamp(c.value), right, y + 87., 18, pale, 2, head)
	fit(h, road + "     /    # %d" % c.pack.rank, right, y + 117., 17., soft, 302., 2, body)
	line(h, x, y + 148., right, y + 148., rule)
	var band = [x + 296., x + 412., x + 528., x + 692.]
	type(h, h.l("STANDINGS", "积分排名"), x + 22., y + 185., 14, soft, 0, head)
	for j in 4:
		var caption = h.l("SCORE", "积分") if j == 3 else h.l("RACE %d", "第 %d 站") % (j + 1)
		type(h, caption, band[j], y + 185., 14, accent if j == 3 else soft, 1, head)
	for j in 4:
		var id_ = s.standings[j]
		var player = id_ == s.YOU
		var at = y + 225. + j * 51.
		var tint = accent if player else c.pack.INK[id_]
		if player:
			rect(h, x, at - 23., w, 49., Color("14403f"))
			rect(h, x, at - 23., 3., 49., accent)
		else:
			line(h, x, at + 26., right, at + 26., Color("bfdad933"))
		type(h, "%02d" % (j + 1), x + 22., at + 8., 18, gold if j == 0 else soft, 0, mono)
		h.ui.draw_circle(Vector2(x + 82., at + 1.), 4.68, tint, true, -1, true)
		type(h, s.name_for(h, c, id_), x + 104., at + 9., 20, pale, 0, head)
		for k in 3:
			var gain = ("+" + str(s.REWARD[s.result[k].find(id_)])) if k < s.result.size() else "–"
			type(h, gain, band[k], at + 8., 17., pale if k < s.result.size() else Color("ccecf456"), 1, mono)
		type(h, str(s.points[id_]), band[3], at + 12., 31, accent if player else pale, 1, h.digits)
	var progress = (
		h.l("Next", "下一站") + "   /   " + s.heat_title(h, c, s.round_no)
		if not s.complete
		else h.l("Total", "总用时") + "    " + r.stamp(s.seconds)
	)
	var label = (
		h.l("Cup best", "杯赛纪录") + "   %d / 27" % s.current(c).best
		if s.complete
		else h.l("Standings saved", "进度已保存")
	)
	if not c.book.message.is_empty():
		label = h.l("Unable to save", "无法存档")
	fit(h, progress, x, y + 452., 21., pale, w - 204., 0, head)
	fit(h, label, right, y + 452., 17., accent, 199., 2, body)
	var rule_tip = h.l(
		"9 / 6 / 4 / 2 pts at your finish. Ties go to wins, then last stage.",
		"冲线时按进度排名，依次得 9、6、4、2 分。同分先比胜场，再比末站名次。"
	)
	fit(h, rule_tip, x, y + 495., 16., soft, w - 9., 0, h.regular)
	line(h, x, y + 521., right, y + 521., rule)
	var again = h.l("New cup", "再战杯赛") if s.complete else h.l("Next race", "下一站")
	for j in 3:
		var b = Rect2(x + 274. * j, y + 548., 246., 55.)
		var hover = hot(b, ["restart", "free", "home"][j])
		h.tag_box(b, (pale if hover else accent) if j == 0 else (Color("205769") if hover else Color("163648")), 7)
		var k = r.gamepad.layout.position(["A", "Y", "B"][j]) if r.gamepad.active else ["Return", "F", "Esc"][j]
		type(
			h,
			k + "    " + [again, h.l("Explore", "继续探索"), h.l("Modes", "选择玩法")][j],
			b.get_center().x,
			b.get_center().y + 6.,
			18,
			dark if j == 0 else pale,
			1,
			body
		)
	credits(h)
