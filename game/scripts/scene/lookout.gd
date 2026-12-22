extends RefCounted
## Keep the exact photographic pose independent of sail trim and steering.
## This is a live view. No stills, paused ferries or duplicated render pass.
var active = false
var poses = {}
var lens = []
var station = -1
var bearing = .0
var tilt = .0
var scale = .0
var target_scale = .0
var drag = false
var age = .0
var label = ""
var right = Vector2.ZERO


func reset():
	bearing = .0
	tilt = .0
	scale = .0
	target_scale = .0
	drag = false
	right = Vector2.ZERO
	age = .0


func cancel():
	active = false
	station = -1
	reset()


func enter(r, c):
	var b = c.inlets
	if b.riding < 0 or c.current != c.FREE or not c.live:
		return
	if poses.is_empty():
		poses = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("lenses13.json")))
	var idx = b.points[b.riding][0]
	if not poses.has(idx):
		return
	lens = poses[idx]
	station = b.riding
	label = idx.replace("_", "") + "   /   " + b.named(r.instruments, station)
	reset()
	c.note_end = .0
	active = true
	r.spray_system.clear_trail()
	r.jet_dynamics.clear()
	r.ui.queue_redraw()


func leave(r, c):
	var i = station
	cancel()
	if i < 0 or c.inlets.riding != i:
		return
	# A ferry may have crossed the launch during an extended look.
	if not c.inlets.available(r, r.pos):
		var p = c.inlets.spot(r, i)
		if not p.is_finite():
			c.inlets.launch(r, c, i)
			return
		r.pos = p
		c.last = p
		c.anchor = p
	r.vessel_contacts.read(r)
	r.pursuit.cut()
	r.spray_system.clear_trail()
	r.jet_dynamics.clear()
	r.view()
	r.ui.queue_redraw()


func change(r, c, dir, coast = false):
	var b = c.inlets
	cancel()
	b.cycle(r, c, dir, coast)
	if b.riding >= 0:
		enter(r, c)


func turn(d):
	bearing = wrapf(bearing - d.x, -PI, PI)
	tilt = clampf(tilt + d.y, -.64, .83)


func zoom(d):
	target_scale = clampf(target_scale + d, -.33, 1.12)


func update(r, c, dt):
	if station != c.inlets.riding or not c.live or c.screen != "ride" or c.current != c.FREE:
		cancel()
		return false
	if not r.paused:
		age += dt
		r.clock += dt
		r.animate_passage(r.clock + r.passage_offset)
		r.update_ferry()
		if r.ferry_local:
			r.pass_ferry(dt)
		r.maritime(dt)
		scale = lerpf(scale, target_scale, 1. - exp(-13. * dt))
		if right.length() > .17:
			turn(-right * dt * 1.1 * exp(-scale))
	return true


func place(r, c):
	if not active or station < 0:
		return
	var at = c.inlets.centers[station]
	var yaw = deg_to_rad(lens[1]) + bearing
	var angle = clampf(deg_to_rad(lens[2]) + tilt, -.78, 1.03)
	var dir = Vector2(sin(yaw), -cos(yaw))
	var ratio = r.get_viewport().get_visible_rect().size.aspect()
	var tangent = tan(deg_to_rad(lens[3]) * .5) * maxf(1., (16. / 9.) / maxf(.5, ratio))
	r.cam.near = .09
	r.cam.global_position = r.point(at, lens[0])
	r.cam.look_at(r.cam.position + r.point(dir * cos(angle), sin(angle)))
	r.cam.fov = clampf(rad_to_deg(2. * atan(tangent * exp(-scale))), 10., 89.)
	r.jet.hide()
	r.board.hide()
	r.buoys.hide()
	r.water.set_shader_parameter("boat", at - dir * 39.)
	r.water.set_shader_parameter("heading", dir)
	r.water.set_shader_parameter("throttle", .0)
	r.water.set_shader_parameter("wake_transform", Vector4.ZERO)
	r.water.set_shader_parameter("lift", 10.)


func paint(h, r, c):
	if age > 4.25:
		return
	var a = 1. - smoothstep(3.36, 4.25, age)
	var tip = h.l(
		"Drag to look    Scroll to zoom    ,  .   Next     I   Map     E   Ride",
		"拖动环顾　 滚轮缩放　 ,  .  切换　 I  地图　 E  驾驶"
	)
	if r.gamepad.active:
		tip = r.gamepad.layout.prompts(
			h.l(
				"Right stick   Look     LB / RB   Next     Back   Chart     A   Ride",
				"右摇杆　环顾　　LB / RB　切换　　Back　地图　　A　驾驶"
			)
		)
	if r.gamepad.active and r.gamepad.layout.solo:
		tip = h.l("Stick   Look    SL / SR   Next     ±   Chart    ↓   Ride", "摇杆　环顾　　SL / SR　切换　　±　地图　　下键　驾驶")
	var width = minf(621., h.w - 24.)
	var box = Rect2((h.w - width) * .5, h.h - 91., width, 66.)
	h.tag_box(box, Color(.012, .06, .085, .83 * a), 13)
	c.ink.fit(h, label, h.w * .5, h.h - 65., 18, Color(.98, .99, .97, a), width - 18., 1, c.ink.body)
	c.ink.fit(h, tip, h.w * .5, h.h - 41., 15, Color(.61, .92, .89, a), width - 18., 1, c.ink.body)


func input(r, c, e):
	if e is InputEventMouseMotion:
		if drag:
			turn(e.relative * .00236 * exp(-scale))
		return true
	if e is InputEventMagnifyGesture:
		zoom(log(maxf(.01, e.factor)))
		return true
	if e is InputEventPanGesture:
		zoom(-e.delta.y * .085)
		return true
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			drag = e.pressed
		if e.pressed:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom(.115 * e.factor)
			if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom(-.115 * e.factor)
			if e.button_index == MOUSE_BUTTON_RIGHT:
				reset()
		return true
	if e is InputEventJoypadMotion:
		r.gamepad.active = true
		if e.axis == JOY_AXIS_RIGHT_X:
			right.x = e.axis_value
		if e.axis == JOY_AXIS_RIGHT_Y:
			right.y = e.axis_value
		return true
	if e is InputEventJoypadButton:
		r.gamepad.active = true
		if not e.pressed:
			return true
		match e.button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				change(r, c, -1)
			JOY_BUTTON_RIGHT_SHOULDER:
				change(r, c, 1)
			JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START:
				leave(r, c)
			JOY_BUTTON_BACK:
				leave(r, c)
				c.inlets.open(r, c)
			JOY_BUTTON_Y:
				reset()
			JOY_BUTTON_DPAD_UP:
				zoom(.2)
			JOY_BUTTON_DPAD_DOWN:
				zoom(-.2)
		return true
	if e is InputEventKey:
		if not e.pressed:
			return false
		r.gamepad.active = false
		var k = e.keycode
		if k in [KEY_UP, KEY_EQUAL, KEY_KP_ADD]:
			zoom(.165)
			return true
		if k in [KEY_DOWN, KEY_MINUS, KEY_KP_SUBTRACT]:
			zoom(-.165)
			return true
		if e.echo:
			return true
		if k in [KEY_COMMA, KEY_PERIOD, KEY_LEFT, KEY_RIGHT]:
			change(r, c, 1 if k in [KEY_PERIOD, KEY_RIGHT] else -1, e.shift_pressed)
			return true
		if k in [KEY_HOME, KEY_R]:
			reset()
			return true
		if k in [KEY_I, KEY_V, KEY_H]:
			leave(r, c)
			c.inlets.open(r, c)
			if k != KEY_I:
				c.inlets.favourites(r, c, k == KEY_H)
			return true
		if k in [KEY_E, KEY_SPACE, KEY_ESCAPE]:
			leave(r, c)
			return true
		if k in [KEY_SHIFT, KEY_ALT, KEY_CTRL, KEY_META]:
			return true
		if k not in [KEY_M, KEY_Q, KEY_SLASH]:
			leave(r, c)
	return false
