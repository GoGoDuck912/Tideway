extends RefCounted
## A local, non-driving input monitor. Always works without a recognized pad.
## No global input emulation, device serials or calibration of macOS settings.
var from_page = -1
var calibration = false
var steps = []
var hint = ""
var until = 0
var boxes = []
var pointer = Vector2(-101., -101.)
var hull = PackedVector2Array()
const NAMES = ["A", "B", "X", "Y"]


func reset():
	steps.clear()
	calibration = false
	hint = ""
	until = 0


func enter(r):
	reset()
	from_page = r.instruments.guide.page if r.club.screen == "help" else -1
	r.club.guide_page(r, 3)
	r.gamepad.stop()


func leave(r, p):
	p.interlock()
	reset()
	if from_page >= 0:
		r.instruments.guide.page = from_page
	else:
		r.club.close_guide(r)
	r.ui.queue_redraw()


func note(key):
	hint = key
	until = Time.get_ticks_msec() + 2400


func save(r, p):
	r.instruments.guide.store(r.instruments, r)
	p.interlock()
	reset()
	note("saved")


func command(r, p, key):
	if key in [KEY_ESCAPE, KEY_P]:
		if calibration:
			reset()
		else:
			leave(r, p)
		return
	if p.layout.key.is_empty():
		note("missing")
		return
	match key:
		KEY_TAB:
			if p.layout.cycle():
				save(r, p)
		KEY_C:
			if p.layout.solo:
				p.rumble = not p.rumble
				if not p.rumble:
					p.stop()
				r.instruments.guide.store(r.instruments, r)
				note("on" if p.rumble else "off")
			else:
				reset()
				calibration = true
		KEY_V:
			if not p.rumble:
				note("off")
			elif p.device >= 0 and p.device in Input.get_connected_joypads():
				Input.start_joy_vibration(p.device, .38, .48, .2)
				p.vibrated = true
				note("pulse")
			else:
				note("press")


func face_step(r, p, k):
	if k in steps:
		note("duplicate")
		return
	hint = ""
	steps.append(k)
	if steps.size() < 4:
		return
	var mapping = [0, 0, 0, 0]
	for i in 4:
		mapping[steps[i]] = i
	if p.layout.change(p.layout.Mode.CUSTOM, mapping):
		save(r, p)


func handle(r, p, e):
	if e is InputEventKey:
		if e.pressed and not e.echo and not (e.alt_pressed or e.meta_pressed or e.ctrl_pressed):
			command(r, p, e.keycode)
		elif e.pressed and e.meta_pressed and e.keycode in [KEY_W, KEY_Q]:
			r.finish_app()
	elif e is InputEventJoypadButton and e.pressed:
		var k = e.button_index
		if k == JOY_BUTTON_START or (p.layout.solo and k == JOY_BUTTON_BACK):
			command(r, p, KEY_ESCAPE)
		elif calibration:
			if k in p.layout.FACE:
				face_step(r, p, k)
		elif k == JOY_BUTTON_LEFT_STICK or (p.layout.solo and k == JOY_BUTTON_RIGHT_STICK):
			command(r, p, KEY_TAB)
		elif p.layout.solo and k == JOY_BUTTON_LEFT_SHOULDER:
			command(r, p, KEY_C)
		elif p.layout.solo and k == JOY_BUTTON_RIGHT_SHOULDER:
			command(r, p, KEY_V)
		elif k == JOY_BUTTON_RIGHT_STICK:
			command(r, p, KEY_V)
		elif k == JOY_BUTTON_BACK:
			command(r, p, KEY_C)
	elif e is InputEventMouseMotion:
		pointer = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for item in boxes:
			if item[0].has_point(e.position):
				command(r, p, item[1])
				break
	r.ui.queue_redraw()


func status(h, p):
	if calibration:
		if hint == "duplicate" and until > Time.get_ticks_msec():
			return (
				h.l("Already used. Press a different button for %s.", "这个按键已经用过，请为 %s 按另一个面键。")
				% NAMES[steps.size()]
			)
		var step = str(steps.size() + 1) + "  /  4"
		return (
			step
			+ "     "
			+ (
				h.l("Press the physical %s button.    + or Esc cancels.", "请按手柄上印着 %s 的实体按键。　按 + 或 Esc 取消。")
				% NAMES[steps.size()]
			)
		)
	if until > Time.get_ticks_msec():
		match hint:
			"missing":
				return h.l("Connect a gamepad and press a button first.", "请先连接手柄，再按一下任意按键。")
			"saved":
				return h.l(
					"Layout applied. Test A, B, X and Y here before you ride.", "布局已应用。出发前可在此检查 A、B、X、Y 是否对应实体按键。"
				)
			"off":
				return h.l("Impact feedback is off.", "触水震动已关闭。")
			"on":
				return h.l("Impact feedback is on.", "触水震动已开启。")
			"pulse":
				return h.l(
					"Sent a short pulse. Rumble depends on the controller and driver.", "已发送短震指令。能否震动取决于手柄和驱动。"
				)
			"press":
				return h.l("Press a button on the controller to test rumble.", "请先按一下手柄上的按键，再测试震动。")
	if p.layout.key.is_empty():
		return h.l(
			"Connect in macOS Bluetooth, then press a button here. No restart needed.",
			"在 macOS 蓝牙设置里连接手柄，回到这里按任意键即可，无需重启。"
		)
	if p.layout.solo:
		return h.l(
			"Horizontal · Stick drives. South confirms, east backs out. SL / SR reverse and drive.",
			"横握单只。摇杆转向及调速，下键确认、右键返回。SL 倒车，SR 加速。"
		)
	return h.l(
		"Move the sticks or press any button. If the letters differ, choose Calibrate.",
		"拨动摇杆或按键检查输入。如果亮起的字母与按键不符，请选择「校正字母」。"
	)


func cap(h, at, txt, lit, radius = 15.):
	var bg = h.green if lit else Color("254650")
	h.ui.draw_circle(at, radius + 1.6, Color("02151e"), true, -1., true)
	h.ui.draw_circle(at, radius, bg, true, -1., true)
	h.ui.draw_arc(at, radius, .0, TAU, 48, Color("d6fff042") if not lit else h.green, 1., true)
	h.words(txt, at.x, at.y + 5., 15, h.corners if lit else h.white, 1, h.f, .0)


func stick(h, q, axis, click, tag):
	h.ui.draw_circle(q, 36., Color("061620"), true, -1., true)
	h.ui.draw_arc(q, 36., .0, TAU, 66, h.green if axis.length() > .13 else h.border, 1.5, true)
	var tip = q + axis.limit_length() * 16.
	h.ui.draw_circle(tip, 19., h.green if click else Color("284d57"), true, -1., true)
	h.ui.draw_arc(tip, 16., .0, TAU, 48, Color("6c999c"), 1.25, true)
	h.words(tag, tip.x, tip.y + 4., 12, h.corners if click else h.white, 1, h.f, .0)


func one_pad(h, p, at, left):
	var down = p.buttons
	var keys = {}
	for raw in down:
		keys[p.layout.button(raw)] = true
	for sign_ in [-1, 1]:
		var side = at + Vector2(sign_ * 107., -98.)
		var hit = keys.has(JOY_BUTTON_LEFT_SHOULDER if sign_ < 0 else JOY_BUTTON_RIGHT_SHOULDER)
		h.tag_box(Rect2(side - Vector2(52., 15.), Vector2(104., 30.)), h.green if hit else Color("274955"), 12, 1)
		h.words("SL" if sign_ < 0 else "SR", side.x, side.y + 4., 14, h.corners if hit else h.white, 1, h.f, .0)
	h.tag_box(Rect2(at - Vector2(234., 87.), Vector2(468., 174.)), Color("12313b"), 78, 2)
	stick(h, at + Vector2(-134., 0.), left, keys.has(JOY_BUTTON_LEFT_STICK), "L3")
	cap(h, at + Vector2(0., -36.), "±", keys.has(JOY_BUTTON_START), 17.)
	h.mark(at + Vector2(-13., 30.), .96, h.green)
	for i in 4:
		var at_key = at + Vector2(130., 0.) + [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP][i] * 44.
		cap(h, at_key, ["↓", "→", "←", "↑"][i], keys.has(i), 20.)
	h.words(h.l("HORIZONTAL  /  FACE BUTTONS", "横握　/　按面键位置操作"), at.x, at.y + 126., 14, h.chalk, 1)


func shell(h, p, at, left, right):
	if p.layout.solo:
		one_pad(h, p, at, left)
		return
	if hull.is_empty():
		var rail = Curve2D.new()
		var mirror = []
		for node in [
			[Vector2(0, -85), Vector2(60, 0)],
			[Vector2(166, -94), Vector2(45, 9)],
			[Vector2(225, 9), Vector2(8, 43)],
			[Vector2(220, 118), Vector2(-34, 20)],
			[Vector2(122, 87), Vector2(-30, -31)],
			[Vector2(0, 86), Vector2(-54, 0)]
		]:
			rail.add_point(node[0], -node[1], node[1])
		var half = rail.tessellate(5, 4.)
		for v in half:
			mirror.push_front(Vector2(-v.x, v.y))
		hull = half
		for idx in range(1, mirror.size()):
			hull.append(mirror[idx])
	var keys = p.buttons
	for side in [-1, 1]:
		var target_button = JOY_BUTTON_LEFT_SHOULDER if side < 0 else JOY_BUTTON_RIGHT_SHOULDER
		var mid = at + Vector2(side * 135., -105.)
		var lit = keys.has(target_button)
		h.tag_box(Rect2(mid - Vector2(48., 14.), Vector2(96., 29.)), h.green if lit else Color("274955"), 12, 1)
		h.words(
			p.layout.label("LB" if side < 0 else "RB"),
			mid.x,
			mid.y + 4.,
			14,
			h.corners if lit else h.white,
			1,
			h.f,
			.0
		)
	var outline = Transform2D(.0, at) * hull
	h.ui.draw_colored_polygon(outline, Color("112e39"))
	h.path(outline, Color("37616a"), 1.8)
	h.mark(at + Vector2(-13., -18.), .91, h.green if not p.layout.key.is_empty() else h.chalk)
	cap(h, at + Vector2(-48., -53.), p.layout.label("Back"), keys.has(JOY_BUTTON_BACK), 20.)
	cap(h, at + Vector2(48., -53.), p.layout.label("Start"), keys.has(JOY_BUTTON_START), 20.)
	stick(h, at + Vector2(-144., -23.), left, keys.has(JOY_BUTTON_LEFT_STICK), "L3")
	stick(h, at + Vector2(78., 38.), right, keys.has(JOY_BUTTON_RIGHT_STICK), "R3")
	var dirs = [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP]
	for i in 4:
		cap(
			h,
			at + Vector2(-78., 38.) + [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP][i] * 25.,
			["↓", "→", "←", "↑"][i],
			keys.has(dirs[i]),
			12.5
		)
	for i in 4:
		var facekey = p.layout.button(i)
		var pos = at + Vector2(144., -23.) + [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP][i] * 34.
		cap(h, pos, NAMES[facekey], keys.has(i), 16.)


func meter(h, x, y, label, value, split = false):
	var w = 244.
	h.words(label, x, y, 15, h.chalk)
	var readout = "%+.2f" % value if split else ("%d%%" % roundi(value * 100.))
	h.words(readout, x + w, y, 15, h.white, 2)
	h.tag_box(Rect2(x, y + 8., w, 6.), Color("31505a"), 3)
	var half = w * .5 if split else w
	var centre = x + w * .5 if split else x
	if absf(value) * half > 1.:
		var start = centre + minf(.0, value * half)
		h.tag_box(
			Rect2(start, y + 8., absf(value) * half, 6.),
			h.green if absf(value) > (.13 if split else .044) else Color("759ba2"),
			3
		)
	if split:
		h.line(Vector2(centre, y + 5.), Vector2(centre, y + 17.), h.white, 1.)


func action(h, x, y, w, title, code, main = false):
	var box = Rect2(x, y, w, 44.)
	boxes.append([box, code])
	var hover = box.has_point(pointer)
	var tone = Color("b3ffed") if hover else h.green
	h.tag_box(box, tone if main else (Color("295360") if hover else Color("183743")), 9, 0 if main else 1)
	h.words(title, x + w * .5, y + 28., 16, h.corners if main else h.white, 1, h.f, .0)


func paint(h, r, p):
	var connected = not p.layout.key.is_empty()
	var x = roundf(h.w * .5 - 480.)
	var y = roundf(h.h * .5 - 292.)
	h.ui.draw_rect(Rect2(.0, .0, h.w, h.h), Color("031520a8"))
	h.tag_box(Rect2(x, y, 960., 584.), Color("071c27fa"), 21, 1)
	h.mark(Vector2(x + 40., y + 31.), .86, h.green)
	h.words("T I D E W A Y    /    " + h.l("CONTROLLER", "控制器"), x + 76., y + 42., 14, h.chalk)
	h.words(h.l("Controller test", "手柄检测"), x + 38., y + 93., 36, h.white)
	var device = p.layout.name if connected else h.l("Waiting for a gamepad", "等待连接手柄")
	if p.layout.devices.size() > 1:
		device += "  ·  #" + str(p.layout.selected + 1)
	r.club.ink.fit(h, device, x + 920., y + 45., 18, h.white, 525., 2, r.club.ink.head)
	var mode = p.layout.profile(h) if connected else h.l("Auto", "自动识别")
	h.words(mode, x + 919., y + 86., 19, h.green if connected else h.chalk, 2)
	h.tag_box(Rect2(x + 39., y + 122., 580., 310.), Color("09141cb0"), 14, 1)
	h.tag_box(Rect2(x + 635., y + 122., 285., 310.), Color("0e2631"), 14, 1)
	var a = p.axes
	var left = Vector2(a.get(JOY_AXIS_LEFT_X, .0), a.get(JOY_AXIS_LEFT_Y, .0))
	var right = Vector2(a.get(JOY_AXIS_RIGHT_X, .0), a.get(JOY_AXIS_RIGHT_Y, .0))
	if p.layout.solo and right.length() > left.length():
		left = right
	shell(h, p, Vector2(x + 329., y + 273.), left, right)
	var labels = [
		p.layout.label("LT"),
		p.layout.label("RT"),
		h.l("Left", "左摇杆") + "    X",
		h.l("Left", "左摇杆") + "    Y",
		h.l("Right", "右摇杆") + "    X",
		h.l("Right", "右摇杆") + "    Y"
	]
	var values = [
		maxf(.0, a.get(JOY_AXIS_TRIGGER_LEFT, .0)),
		maxf(.0, a.get(JOY_AXIS_TRIGGER_RIGHT, .0)),
		left.x,
		left.y,
		right.x,
		right.y
	]
	if p.layout.solo:
		labels = ["SL", "SR", h.l("Stick", "摇杆") + "   X", h.l("Stick", "摇杆") + "   Y"]
		values = [
			float(p.buttons.has(JOY_BUTTON_LEFT_SHOULDER)),
			float(p.buttons.has(JOY_BUTTON_RIGHT_SHOULDER)),
			left.x,
			left.y
		]
		h.words(h.l("SINGLE JOY-CON", "单只 JOY-CON"), x + 656., y + 162., 16, h.green)
		for i in 4:
			meter(h, x + 656., y + 211. + i * 58., labels[i], values[i], i >= 2)
	else:
		for i in 6:
			meter(h, x + 656., y + 153. + i * 48., labels[i], values[i], i >= 2)
	r.club.ink.fit(
		h, status(h, p), x + 480., y + 476., 17, h.green if calibration else h.chalk, 874., 1, r.club.ink.body
	)
	boxes.clear()
	action(h, x + 39., y + 505., 220., h.l("L3 / Tab    Layout", "L3 / Tab    切换布局"), KEY_TAB)
	var label_c = (
		h.l("SL / C    Feedback", "SL / C    震动开关")
		if p.layout.solo
		else (p.layout.label("Back") + h.l(" / C    Calibrate", " / C    校正字母"))
	)
	action(h, x + 272., y + 505., 220., label_c, KEY_C)
	action(
		h,
		x + 505.,
		y + 505.,
		220.,
		("SR" if p.layout.solo else "R3") + h.l(" / V    Rumble", " / V    测试震动"),
		KEY_V
	)
	action(
		h,
		x + 738.,
		y + 505.,
		182.,
		(
			(p.layout.label("Start") if connected else "+")
			+ " / Esc    "
			+ (h.l("Cancel", "取消") if calibration else h.l("Back", "返回"))
		),
		KEY_ESCAPE,
		true
	)
