extends RefCounted
## A local kit locker. Optional rewards are visual only. Every course,
## craft, competition and starting point is available from the first ride.
const ENAMEL = ["f85824", "e5eeec", "02b4e5", "19bc8b", "ce384b", "8a69ff", "fdac23", "202941"]
const EDGE = ["f2eeea", "00aade", "e0f3fd", "e8eaab", "f7ddd7", "7cfff0", "fff6d9", "e7b254"]
const LABEL = [
	["Ember", "余烬橙"],
	["Whitecap", "白浪"],
	["Pacific", "太平洋蓝"],
	["Norfolk", "南洋杉绿"],
	["Rosella", "玫瑰鹦鹉红"],
	["Jacaranda", "蓝花楹紫"],
	["Aurelia", "日冕金"],
	["Midnight", "午夜鎏金"]
]
const LINK = [
	["Original finish", "初始涂装"],
	["Original finish", "初始涂装"],
	["Finish a time trial", "完成一场有效计时"],
	["Collect 5 stamps", "收集 5 枚印记"],
	["Win a race", "赢得一次竞速"],
	["Medal in freestyle", "花式挑战获得奖牌"],
	["Win a cup", "赢下一座奖杯"],
	["Collect every stamp", "集齐全部印记"]
]
var unlocked = []
var id_ = 0
var selected = 0
var current = -1
var page = 0
var age = .0
var cup_titles = 0
var count = 0
var visits = 0
var stars = 0
var best = []
var records = []
var ledger = []
var carves = []
var buttons = []
var nose = 0.
var origin = Vector2()
var shade = Color("f0f5f8")


func install(r, c):
	compute(c)
	var previous = c.book.data.options.get("paint", 0)
	if (
		c.book.valid_num(previous)
		and int(previous) >= 0
		and int(previous) < LABEL.size()
		and unlocked[int(previous)]
	):
		id_ = int(previous)
	apply(r, id_)


func compute(c):
	var b = c.book
	var data = b.data
	var won = false
	var solo = false
	var feat = false
	visits = 0
	count = 0
	stars = 0
	cup_titles = 0
	ledger = []
	carves = []
	for place in c.sites:
		if data.seals.has(place.id):
			visits += 1
	for course in c.COURSES:
		var hi = {}
		var races = []
		for level in 3:
			var row = b.read(c.key_for(c.RACE, course, level), course)
			if not row.is_empty():
				if hi.is_empty() or row.value < hi.value:
					hi = row
				won = won or row.star == 3
				stars += clampi(int(row.star), 0, 3)
			races.append(row)
		var time = b.read(c.key_for(c.TRIAL, course, 0), course)
		if not time.is_empty():
			solo = true
			stars += clampi(int(time.star), 0, 3)
		if not hi.is_empty() or not time.is_empty():
			count += 1
		ledger.append([hi, time, races])
	for arena in c.arenas:
		var row = []
		for craft in 2:
			var heat = b.read(c.key_for(c.STYLE, arena[0], craft), arena[0])
			if not heat.is_empty():
				feat = feat or heat.star > 0
				stars += clampi(int(heat.star), 0, 3)
			row.append(heat)
		carves.append(row)
	for k in data.cups:
		cup_titles += int(data.cups[k].trophies)
	unlocked = [true, true, solo, visits >= 5, won, feat, cup_titles > 0, visits >= c.sites.size()]


func apply(r, i):
	if current == i:
		return
	var a = Color(ENAMEL[i]).srgb_to_linear()
	var b = Color(EDGE[i]).srgb_to_linear()
	var c = Vector4(a.r, a.g, a.b, 1. if i else .0)
	var d = Vector3(b.r, b.g, b.b)
	for n in [0, 2, 13, 15, 17, 18]:
		if not r.tailoring.finishes.has(n):
			continue
		var finish = r.tailoring.finishes[n]
		finish.set_shader_parameter("panel_enamel", c)
		finish.set_shader_parameter("sail_border", d)
	for character in r.sports:
		character.cut.set_shader_parameter("panel_enamel", c)
		for jacket in character.supported:
			jacket.set_shader_parameter("panel_enamel", c)
	if r.fabric.size():
		r.fabric[0].set_shader_parameter("panel_enamel", c)
		r.fabric[0].set_shader_parameter("sail_border", d)
	current = i


func open(r, c):
	compute(c)
	selected = id_
	age = .0
	nose = .0
	page = 0
	c.screen = "locker"
	c.ink.clear()
	apply(r, id_)
	c.chime.hit("open", .53)
	r.ui.queue_redraw()


func back(r, c):
	c.screen = "home"
	apply(r, id_)
	c.ink.clear()
	c.chime.hit("near", .45)
	r.ui.queue_redraw()


func use(r, c, i):
	if i < 0 or i >= unlocked.size():
		return
	selected = i
	if not unlocked[selected]:
		c.chime.hit("tap", .61, .69)
		return
	id_ = selected
	apply(r, id_)
	c.book.data.options.paint = selected
	c.book.save()
	c.chime.hit("stamp", .62, 1.09)


func change(r, c, p):
	page = posmod(p, 3)
	apply(r, selected if page == 0 else id_)
	c.chime.hit("tap", .44)
	c.ink.clear()
	r.ui.queue_redraw()


func choose(r, c, item):
	if page != 0:
		return
	selected = posmod(item, LABEL.size())
	apply(r, selected)
	c.chime.hit("tap", .36, .81 + selected * .046)
	r.ui.queue_redraw()


func keypress(r, c, k, shift):
	if k in [KEY_N, KEY_ESCAPE, KEY_P]:
		back(r, c)
		return
	if k == KEY_TAB:
		change(r, c, page + (-1 if shift else 1))
		return
	if page != 0:
		if k in [KEY_LEFT, KEY_A, KEY_UP, KEY_W]:
			change(r, c, page - 1)
		if k in [KEY_RIGHT, KEY_D, KEY_DOWN, KEY_S]:
			change(r, c, page + 1)
		if k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			back(r, c)
		return
	if k in [KEY_RIGHT, KEY_D, KEY_DOWN, KEY_S]:
		choose(r, c, selected + 1)
	if k in [KEY_LEFT, KEY_A, KEY_UP, KEY_W]:
		choose(r, c, selected - 1)
	if k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		use(r, c, selected)
	r.ui.queue_redraw()


func action(r, c, op, num):
	match op:
		"locker":
			open(r, c)
		"locker_exit":
			back(r, c)
		"locker_paint":
			choose(r, c, num)
		"locker_page":
			change(r, c, num)
		"locker_apply":
			use(r, c, selected)
		"locker_course":
			back(r, c)
			c.choice = c.TRIAL
			c.course = num
		"locker_skill":
			back(r, c)
			c.choice = c.STYLE
			c.arena = num
		"locker_cup":
			back(r, c)
			c.choice = c.SERIES
			c.series.cup = num
	r.ui.queue_redraw()


func camera(r):
	var jet = not r.sail
	var aim = r.point(r.pos, (.719 if jet else 2.095) + r.wave(r.pos) * .55 + r.fly)
	# Both sides of the stern. Slow sway, no spinning horizon.
	var heading = r.yaw + 1.13 + .554 * sin(age * .183 - .69)
	var aspect = r.ui.size.aspect()
	var radius = 7.67 * maxf(1., 1.578 / aspect) if jet else 11.49
	var boom = Vector3(-sin(heading), .0, cos(heading)) * radius
	var drift = .087 * cos(age * .279)
	var camera = aim + boom + Vector3.UP * ((.697 if jet else .614) + drift)
	var side = (aim - camera).normalized().cross(Vector3.UP).normalized()
	r.cam.position = camera
	r.cam.fov = 28.8 if jet else 31.7
	var offset = radius * clampf((.0925 if jet else .112) * aspect, .135, .233)
	r.cam.look_at(aim - side * offset)
	r.buoys.hide()


func paint(h, r, c):
	var u = c.ink
	u.clear()
	var x = maxf(53., roundf(h.w * .05))
	var y = roundf((h.h - 900.) * .5)
	var right = h.w - x
	var box = Rect2(0., .0, h.w, h.h)
	if page == 0:
		h.ui.draw_texture_rect(u.fade, Rect2(.0, .0, maxf(h.w * .688, 974.), h.h), false)
		h.ui.draw_texture_rect(u.foot, Rect2(.0, h.h - 268., h.w, 268.), false)
	else:
		u.rect(h, .0, .0, h.w, h.h, Color("031523f6"))
	u.flagship(h, x, y + 62., 1.)
	var base = x + 281.
	var names = [h.l("Liveries", "我的涂装"), h.l("Courses", "赛道纪录"), h.l("Trophies", "挑战与奖杯")]
	for j in 3:
		var area = Rect2(base + j * 143., y + 43., 131., 39.)
		var hover = u.hot(area, "locker_page", j)
		h.tag_box(area, u.accent if page == j else Color("22526b" if hover else "0a2231e3"), 5.)
		u.type(h, names[j], area.get_center().x, y + 69., 16, u.dark if page == j else u.pale, 1, u.body)
	u.chip(h, right - 249., y + 43., 107., h.l("/    EN  ·  ZH", "/    English"), "lang")
	u.chip(
		h,
		right - 126.,
		y + 43.,
		126.,
		(r.gamepad.layout.position("B") if r.gamepad.active else "Esc") + h.l("   Back", "　返回"),
		"locker_exit"
	)
	if page == 0:
		u.type(h, h.l("HARBOUR CLUB", "港湾俱乐部"), x, y + 158., 16, u.accent, 0, u.head, .76)
		u.fit(h, c.text(h, LABEL[selected]), x - 3., y + 222., 48., u.pale, 446., 0, u.head)
		var ms = h.l("Career", "累计航程") + "   %.1f km" % (c.book.data.distance * .001)
		ms += "     /     %d" % int(c.book.data.finishes) + h.l(" finishes", " 次完赛")
		u.fit(h, ms, x, y + 263., 18, u.soft, 478., 0, u.body)
		for i in LABEL.size():
			var by = y + 313. + 44. * i
			var rect = Rect2(x - 12., by - 24., 429., 41.)
			var hover = u.hot(rect, "locker_paint", i)
			if i == selected or hover:
				h.tag_box(rect, Color("1c4654ee" if i == selected else "122b3ed1"), 4)
			if i == selected:
				u.slash(h, x - 12., by - 24., 4., 41., 3., u.accent)
			var locked = not unlocked[i]
			u.slash(h, x + 12., by - 16., 45., 23., 4., Color(ENAMEL[i]))
			u.slash(h, x + 47., by - 16., 8., 23., 4., Color(EDGE[i]))
			u.fit(
				h, c.text(h, LABEL[i]), x + 81., by + 3., 21, u.pale if selected == i else u.soft, 147., 0, u.head
			)
			var lab = (
				h.l("Equipped", "使用中")
				if id_ == i
				else h.l("Unlocked", "已解锁") if unlocked[i] else c.text(h, LINK[i])
			)
			u.fit(h, lab, x + 394., by + 2., 15, u.accent if id_ == i else u.soft, 164., 2, u.body)
		var line = (
			h.l("Equip for both sports", "摩托艇和帆板共用涂装")
			if unlocked[selected]
			else h.l("Preview only   /   ", "仅预览　/　") + c.text(h, LINK[selected])
		)
		if not c.book.message.is_empty():
			line = h.l("Settings could not be saved", "设置暂时无法保存")
		u.fit(h, line, x, y + 702., 17, u.soft, 431., 0, h.regular)
		var apply_ = Rect2(x, y + 730., 416., 59.)
		var colour = u.accent if unlocked[selected] else Color("234754")
		var hot = u.hot(apply_, "locker_apply")
		u.slash(h, x, y + 730., 409., 59., 9., u.pale if hot and unlocked[selected] else colour)
		var label = h.l("EQUIP", "使用涂装") if unlocked[selected] else h.l("LOCKED", "尚未解锁")
		u.type(h, label, x + 23., y + 768., 21, u.dark if unlocked[selected] else u.soft, 0, u.head)
		u.type(
			h,
			r.gamepad.layout.position("A") if r.gamepad.active else "RETURN",
			x + 384.,
			y + 767.,
			13,
			u.dark if unlocked[selected] else u.soft,
			2,
			u.mono
		)
		var stats = (
			h.l("Stamps   %d / %d      •      Cup wins   %d", "印记   %d / %d　　 杯赛夺冠   %d")
			% [visits, c.sites.size(), cup_titles]
		)
		u.type(h, stats, right, y + 793., 17, u.pale, 2, u.body, .84)
	else:
		tables(h, r, c, x, y, right)
	var controls = h.l(
		"↑ ↓   Preview         Tab   Change page         Esc   Back", "↑ ↓   预览涂装　　Tab   翻页　　Esc   返回"
	)
	if r.gamepad.active:
		controls = h.l(
			"D-pad   Preview        X   Change page        A   Equip        B   Back", "十字键　预览　　X　翻页　　A　使用涂装　　B　返回"
		)
	elif page != 0:
		controls = h.l("Tab   Change page      •      Click a row to select an event", "Tab   翻页　　 点击任意一行选中对应赛事")
	if r.gamepad.active and r.gamepad.layout.solo:
		controls = h.l(
			"Stick   Preview      ←   Change page      ↓   Equip      →   Back", "摇杆　预览　　左键　翻页　　下键　使用　　右键　返回"
		)
	u.fit(h, controls, x, y + 854., 16, u.soft, right - x - 16., 0, u.body)
	u.credits(h)


func value(h, u, r, x, y, entry, time = true):
	if entry.is_empty():
		u.type(h, "–", x, y, 18, u.soft, 1, u.mono)
		return
	var label = r.stamp(entry.value) if time else str(int(entry.value))
	var code = clampi(int(entry.star), 0, 3)
	var medal = [u.soft, Color("f69c75"), Color("cfdee7"), u.gold][code]
	if code > 0:
		var anchor = Vector2(x - (79. if time else 55.), y - 7.)
		h.ui.draw_circle(anchor, 6., medal, true, -1, true)
		h.ui.draw_circle(anchor, 8.5, medal, false, 1., true)
	u.type(h, label, x, y, 20, u.pale, 1, u.mono)


func tables(h, r, c, x, y, right):
	var u = c.ink
	var w = right - x
	var captions = [
		h.l("Distance", "航程"),
		h.l("Courses", "完成赛道"),
		h.l("Stamps", "地标印记"),
		h.l("Medal points", "奖牌积分"),
		h.l("Trophies", "杯赛夺冠")
	]
	var vals = [
		"%.1f km" % (c.book.data.distance * .001),
		"%d / %d" % [count, c.COURSES.size()],
		"%d / %d" % [visits, c.sites.size()],
		str(stars),
		str(cup_titles)
	]
	for i in 5:
		var sx = x + w * i * .2
		u.type(h, captions[i], sx, y + 157., 17, u.soft)
		u.type(h, vals[i], sx, y + 205., 37, u.pale, 0, h.digits)
	u.line(h, x, y + 229., right, y + 229., u.rule)
	if page == 1:
		var columns = [
			h.l("COURSE", "航线"),
			h.l("TRIAL", "个人计时"),
			h.l("ROOKIE", "竞速 · 轻松"),
			h.l("SPORT", "竞速 · 运动"),
			h.l("PRO", "竞速 · 职业")
		]
		var xpos = [x, x + w * .371, x + w * .548, x + w * .727, x + w * .907]
		for i in 5:
			u.type(h, columns[i], xpos[i], y + 274., 16, u.accent, 0 if i == 0 else 1, u.head)
		for i in c.COURSES.size():
			var route = c.routes[c.COURSES[i]]
			var dy = 501. / c.COURSES.size()
			var yy = y + 304. + dy * i
			var area = Rect2(x - 14., yy - 17., w + 28., dy - 1.)
			if u.hot(area, "locker_course", i):
				h.tag_box(area, Color("18424f"), 4.)
			u.fit(h, c.text(h, route.title), x, yy + 5., 21, u.pale, w * .258, 0, u.head)
			value(h, u, r, xpos[1], yy + 5., ledger[i][1])
			for j in 3:
				value(h, u, r, xpos[2 + j], yy + 5., ledger[i][2][j])
			u.line(h, x, yy + dy - 17.5, right, yy + dy - 17.5, Color("f2fbfe1c"))
		u.fit(
			h,
			h.l(
				"Best valid times     /     The dot shows your highest medal in each event.",
				"列出各项最快的有效成绩，圆点标注曾获得的最高奖牌。"
			),
			x,
			y + 817.,
			16,
			u.soft,
			w - 15.,
			0,
			h.regular
		)
	else:
		var x1 = x + .47 * w
		var x2 = x + .792 * w
		u.type(h, h.l("FREESTYLE", "花式挑战"), x, y + 271., 16, u.accent, 0, u.head)
		u.type(h, h.l("JET SKI", "水上摩托"), x1, y + 271., 16, u.accent, 1, u.head)
		u.type(h, h.l("WINDSURF", "帆板"), x2, y + 271., 16, u.accent, 1, u.head)
		for i in c.arenas.size():
			var step_y = 294. / c.arenas.size()
			var yy = y + 301. + step_y * i
			var area = Rect2(x - 14., yy - 18., w + 28., step_y - 1.)
			if u.hot(area, "locker_skill", i):
				h.tag_box(area, Color("18424f"), 4.)
			u.fit(h, c.text(h, c.lookup[c.arenas[i][0]].title), x, yy + 3., 20, u.pale, w * .32, 0, u.head)
			value(h, u, r, x1, yy + 3., carves[i][0], false)
			value(h, u, r, x2, yy + 3., carves[i][1], false)
		u.line(h, x, y + 584., right, y + 584., u.rule)
		var cols = [h.l("CUP SERIES", "港湾杯赛"), h.l("ROOKIE", "轻松"), h.l("SPORT", "运动"), h.l("PRO", "职业")]
		var xloc = [x, x + w * .359, x + w * .619, x + w * .878]
		for j in 4:
			u.type(h, cols[j], xloc[j], y + 613., 16, u.accent, 0 if j == 0 else 1, u.head)
		for i in c.series.LEGS.size():
			var step_y = 159. / c.series.LEGS.size()
			var yy = y + 641. + step_y * i
			var area = Rect2(x - 14., yy - 16., w + 28., step_y - 1.)
			if u.hot(area, "locker_cup", i):
				h.tag_box(area, Color("18424f"), 4.)
			u.fit(h, c.text(h, c.series.TITLES[i]), x, yy + 3., 20, u.pale, w * .221, 0, u.head)
			for grade in 3:
				var q = c.series.read(c.book, i, grade)
				var str_ = "–"
				if q.champion > 0:
					str_ = "#%d   •   %d / 27" % [q.champion, q.best]
				if q.scores.size():
					str_ = h.l("Stage %d / 3", "第 %d / 3 站") % (q.scores.size() + 1)
				u.fit(
					h,
					str_,
					xloc[grade + 1],
					yy + 3.,
					18.,
					u.accent if q.scores.size() else u.gold if q.champion == 1. else u.pale,
					w * .225,
					1,
					u.body
				)
		u.fit(
			h,
			h.l(
				"Cup placements and points are personal bests. A saved stage takes priority.",
				"尚未完赛的杯赛显示下一站，已完赛的显示历史最佳名次和最高积分。"
			),
			x,
			y + 817.,
			16,
			u.soft,
			w - 15.,
			0,
			h.regular
		)
