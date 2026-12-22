extends RefCounted
## A relative helm. The pointer remains visible and free. Releasing the
## button, changing cameras or leaving the window always lets go of the helm.
var held = false
var down = false
var live = false
var origin = Vector2.ZERO
var cursor = Vector2.ZERO
var amount = Vector2.ZERO
var radius = 92.
var enabled = true


func cancel():
	held = false
	down = false
	live = false
	amount = Vector2.ZERO


func valid(v):
	return (
		enabled
		and not (
			v.flight
			or v.ferry_tour
			or v.orbit
			or v.film_active
			or v.film_camera
			or v.autopilot
			or v.paused
			or v.finished
			or v.exiting
		)
	)


func limit(a):
	var t = clampf((absf(a) - .068) / .932, .0, 1.)
	return signf(a) * t * (.497 + .503 * t)


func motion(p):
	var drag = (p - origin) / radius
	amount = Vector2(limit(drag.x), -limit(drag.y))
	cursor = origin + drag.clamp(Vector2(-1., -1.), Vector2.ONE) * radius
	if not live and amount.length_squared() > .00001:
		live = true


func handle(v, e):
	if not valid(v):
		cancel()
		return false
	if e is InputEventKey:
		if (
			e.pressed
			and not e.echo
			and (
				e.keycode
				in [
					KEY_R,
					KEY_B,
					KEY_F,
					KEY_T,
					KEY_P,
					KEY_ESCAPE,
					KEY_O,
					KEY_C,
					KEY_BACKSPACE,
					KEY_V,
					KEY_ENTER,
					KEY_KP_ENTER,
					KEY_J
				]
			)
		):
			cancel()
		return false
	if e is InputEventJoypadButton:
		if e.pressed:
			cancel()
		return false
	if e is InputEventMouseMotion:
		if not held:
			return false
		if not (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
			cancel()
			return false
		motion(e.position)
		return true
	if not e is InputEventMouseButton:
		return false
	if e.button_index == MOUSE_BUTTON_LEFT:
		if not e.pressed:
			if not held:
				return false
			cancel()
			return true
		# Cockpit drag is already used to look around. Shift keeps that view
		# steerable without taking over the rider's ordinary eye controls.
		if v.mode == 1 and (not e.shift_pressed or v.scanning != 0):
			return false
		v.gamepad.interlock()
		v.gamepad.active = false
		cancel()
		origin = e.position
		cursor = origin
		held = true
		radius = clampf(v.ui.size.y * .106, 69., 117.)
		return true
	if e.button_index == MOUSE_BUTTON_RIGHT and held:
		down = e.pressed
		return true
	return false


func draw(h, v):
	if not live or not held or not valid(v):
		return
	var cl = h.sunrise if down or amount.y < -.001 else h.green
	var q = cursor
	var m = origin
	var c = h.ui
	var shadow = Color(h.corners, .652)
	var ink = Color(h.white, .548)
	var r = radius
	# A restrained dial, showing only the active movement and neutral point.
	c.draw_circle(m, r, Color(h.corners, .107), true, -1., true)
	for k in 4:
		var a = PI * .5 * k
		var side = Vector2(cos(a), sin(a))
		c.draw_arc(m, r, a - .23, a + .23, 14, shadow, 4., true)
		c.draw_arc(m, r, a - .23, a + .23, 14, ink, 1.8, true)
		h.line(m + side * (r - 6.), m + side * (r + 4.), ink, 1.8)
	c.draw_circle(m, 4., shadow)
	c.draw_circle(m, 2.4, h.white)
	h.line(m, q, shadow, 5.5)
	h.line(m, q, cl, 2.1)
	c.draw_circle(q, 11., shadow, true, -1., true)
	c.draw_circle(q, 9., cl, false, 2.6, true)
	if q.distance_squared_to(m) > 16.:
		var text = "%d%%" % roundi(100. * absf(amount.y))
		if down or absf(amount.y) < .001:
			text = h.l("BRAKE", "刹车") if down else "—"
		var x = clampf(m.x, 39., h.w - 39.)
		var y = clampf(m.y + r + 31., 34., h.h - 24.)
		h.tag_box(Rect2(x - 33., y - 18., 66., 26.), shadow, 8)
		h.words(text, x, y, 15, cl, 1, h.f, .0)
