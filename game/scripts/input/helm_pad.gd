extends RefCounted
## Analogue inputs share the keyboard's simulation and camera. A single
## controller owns the craft. Neutral events from other pads are ignored.
var device = -1
var active = false
var injecting = false
var focus = true
var brake = false
var power = .0
var astern = .0
var helm = .0
var aim = Vector2.ZERO
var rumble = true
var vibrated = false
var lost = false
var detached = false
var layout = preload("res://scripts/input/pad_layout.gd").new()
var tester = preload("res://scripts/input/pad_check.gd").new()
var throttle_stick = .0
var axes = {}
var blocked = {}
var buttons = {}
var _game
var _trigger_menu = {}
var _solo_drive = Vector2.ZERO


func install(r):
	_game = weakref(r)
	for id in Input.get_connected_joypads():
		layout.add(id)
	if not Input.joy_connection_changed.is_connected(connection):
		Input.joy_connection_changed.connect(connection)


func stop():
	if vibrated and device >= 0:
		Input.stop_joy_vibration(device)
	vibrated = false


func release():
	throttle_stick = .0
	_solo_drive = Vector2.ZERO
	brake = false
	power = .0
	astern = .0
	helm = .0
	aim = Vector2.ZERO
	stop()


func _clear_ui():
	if not _game:
		return
	var r = _game.get_ref()
	if not r:
		return
	r.club.stick = Vector2.ZERO
	r.club.reset_toolbar()
	r.club.lookout.right = Vector2.ZERO
	r.ui.queue_redraw()


func interlock():
	# Do not convert a held menu stick or a paused trigger into fresh throttle.
	for axis in axes:
		if not centered(axis, axes[axis]):
			blocked[axis] = true
	release()
	_clear_ui()


func _clear_pad():
	release()
	axes.clear()
	buttons.clear()
	blocked.clear()
	_trigger_menu.clear()
	tester.reset()
	_clear_ui()


func connection(id: int, connected: bool):
	if connected:
		layout.add(id)
		if device == id:
			layout.select(id)
		_clear_ui()
		return
	layout.remove(id)
	if id == device:
		lost = active
		detached = active
		vibrated = false
		_clear_pad()
		device = -1
		active = false
	else:
		_clear_ui()


func foreground(open: bool):
	focus = open
	if not open:
		interlock()
		buttons.clear()
		tester.reset()
	elif device in Input.get_connected_joypads():
		for axis in blocked.keys():
			if centered(axis, Input.get_joy_axis(device, axis)):
				blocked.erase(axis)
				axes[axis] = .0


func check(r):
	if not lost:
		return
	lost = false
	if r.film_active or r.flight or r.ferry_tour or r.finished or r.autopilot or r.paused:
		return
	if r.club.enabled:
		if r.club.live and r.club.screen == "ride" and not r.club.lookout.active:
			r.club.guide_page(r, 2)
	elif r.racing:
		r.paused = true
		r.rest_eyes()
		r.instruments.guide.page = 2
		r.ui.queue_redraw()


func curve(value: float, cut: float, bias: float) -> float:
	var t = clampf((absf(value) - cut) / (1. - cut), 0., 1.)
	return signf(value) * lerpf(t, t * t, bias)


func lever():
	if power > .0 or astern > .0:
		return power - astern
	if _solo_drive != Vector2.ZERO:
		return _solo_drive.x - _solo_drive.y
	return throttle_stick


func look():
	return Vector2(-aim.x * 1.446, -aim.y * (1.101 if aim.y > .0 else .826))


func pulse(shock: float):
	if device < 0 or not (focus and active and rumble) or shock < .359:
		return
	if not Input.get_connected_joypads().has(device):
		return
	var k = clampf((shock - .359) * 1.261, .0, 1.)
	Input.start_joy_vibration(device, .084 + .223 * k, .101 + .424 * k, .039 + .104 * k)
	vibrated = true


func press(r, key, shift = false):
	injecting = true
	r.instruments.guide.press(r.instruments, r, key, shift)
	injecting = false


func centered(axis: int, value: float) -> bool:
	if axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		return value <= .044
	return absf(value) <= (.17 if axis == JOY_AXIS_LEFT_Y else .128)


func testing(r):
	return r.club.enabled and r.club.screen == "help" and r.instruments.guide.page == 3 and not r.film_active


func route(r, e):
	# The club, lookout, pause sheet and film used to see different raw buttons.
	# Normalize a copy once at ingress, leaving InputMap and other nodes untouched.
	var test = testing(r)
	var joy_button = e is InputEventJoypadButton
	var motion = e is InputEventJoypadMotion
	if not (joy_button or motion):
		if test:
			tester.handle(r, self, e)
			return null
		return e
	if motion and (e.axis < 0 or e.axis > JOY_AXIS_TRIGGER_RIGHT or not is_finite(e.axis_value)):
		return null
	var neutral = motion and centered(e.axis, e.axis_value)
	if not focus:
		if motion and e.device == device:
			axes[e.axis] = e.axis_value
			if neutral:
				blocked.erase(e.axis)
			else:
				blocked[e.axis] = true
		return null
	if e.device != device:
		# Only a deliberate + / Start can take control away from another pad.
		var transfer = device >= 0
		if transfer and not (joy_button and e.pressed and e.button_index == JOY_BUTTON_START):
			return null
		if (motion and neutral) or (joy_button and not e.pressed):
			return null
		if (
			motion
			and r.club.enabled
			and r.club.screen in ["home", "map", "end", "locker"]
			and absf(e.axis_value) < .5
		):
			return null
		if transfer or (layout.selected != -1 and layout.selected != e.device):
			_clear_pad()
		device = e.device
		if not layout.devices.has(device):
			layout.add(device)
		layout.select(device)
		if transfer:
			active = true
			return null
	if motion:
		axes[e.axis] = e.axis_value
		if neutral:
			blocked.erase(e.axis)
			_trigger_menu.erase(e.axis)
		elif blocked.has(e.axis) and not test:
			return null
	else:
		if e.pressed:
			buttons[e.button_index] = true
		else:
			buttons.erase(e.button_index)
	if (joy_button and e.pressed) or (motion and not neutral):
		active = true
		detached = false
	if test:
		tester.handle(r, self, e)
		return null
	if joy_button:
		var mapped = layout.button(e.button_index)
		if layout.solo and mapped == JOY_BUTTON_START and r.club.enabled and not r.film_active:
			if r.club.lookout.active:
				mapped = JOY_BUTTON_BACK
			elif r.club.screen == "map":
				mapped = JOY_BUTTON_RIGHT_STICK
		if mapped != e.button_index:
			e = e.duplicate()
			e.button_index = mapped
		if mapped == JOY_BUTTON_B and not e.pressed:
			brake = false
	elif layout.solo and r.club.lookout.active and e.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		e = e.duplicate()
		e.axis = JOY_AXIS_RIGHT_X if e.axis == JOY_AXIS_LEFT_X else JOY_AXIS_RIGHT_Y
	elif layout.solo and not r.club.lookout.active and e.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		e = e.duplicate()
		e.axis = JOY_AXIS_LEFT_X if e.axis == JOY_AXIS_RIGHT_X else JOY_AXIS_LEFT_Y
	if (
		motion
		and r.club.enabled
		and r.club.screen in ["home", "map"]
		and not r.film_active
		and not r.ferry_tour
		and not r.club.credits.visible
		and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
	):
		if e.axis_value > .58 and not _trigger_menu.has(e.axis):
			_trigger_menu[e.axis] = true
			if r.club.screen == "map" or r.club.attract:
				r.club.menu_key(
					r,
					KEY_V if e.axis == JOY_AXIS_TRIGGER_LEFT else (KEY_I if r.club.screen == "home" else KEY_H),
					false
				)
		return null
	return e


func handle(r, event):
	if event is InputEventKey or event is InputEventMouseButton:
		if event.pressed and not injecting:
			if (
				event is InputEventKey
				and event.keycode in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_SPACE]
			):
				interlock()
				active = false
			elif r.paused or r.film_active or (lever() == .0 and helm == .0 and not brake):
				active = false
		return false
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return false
	if not focus or event.device != device:
		return true
	if event is InputEventJoypadMotion:
		if r.film_active or r.flight or r.ferry_tour or r.paused or r.finished:
			release()
			return true
		var trigger = event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]
		var raw = maxf(.0, event.axis_value) if trigger else event.axis_value
		var value = curve(raw, .044 if trigger else .128, .13 if trigger else .539)
		match event.axis:
			JOY_AXIS_LEFT_X:
				helm = value
			JOY_AXIS_LEFT_Y:
				if layout.is_nintendo:
					throttle_stick = -curve(raw, .19, .46)
			JOY_AXIS_TRIGGER_LEFT:
				astern = value
			JOY_AXIS_TRIGGER_RIGHT:
				power = value
			JOY_AXIS_RIGHT_X:
				aim.x = value
			JOY_AXIS_RIGHT_Y:
				aim.y = value
		return true
	var key = event.button_index
	if layout.solo and not (r.sail or r.film_active or r.flight or r.ferry_tour or r.paused or r.finished):
		if key == JOY_BUTTON_RIGHT_SHOULDER:
			_solo_drive.x = 1. if event.pressed else .0
			return true
		if key == JOY_BUTTON_LEFT_SHOULDER:
			_solo_drive.y = 1. if event.pressed else .0
			return true
	if not event.pressed:
		return true
	if r.film_active:
		match key:
			JOY_BUTTON_A:
				if r.film_loaded:
					press(r, KEY_ENTER)
			JOY_BUTTON_B, JOY_BUTTON_BACK:
				press(r, KEY_ESCAPE)
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER:
				press(r, KEY_LEFT)
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER:
				press(r, KEY_RIGHT)
			JOY_BUTTON_START:
				press(r, KEY_SPACE)
			JOY_BUTTON_Y:
				press(r, KEY_M)
		return true
	if r.flight or r.ferry_tour:
		if key in [JOY_BUTTON_BACK, JOY_BUTTON_B]:
			press(r, KEY_ESCAPE)
		return true
	if key == JOY_BUTTON_BACK:
		press(r, KEY_P, true)
		return true
	if r.finished:
		match key:
			JOY_BUTTON_A, JOY_BUTTON_START:
				press(r, KEY_R)
			JOY_BUTTON_B:
				press(r, KEY_F)
			JOY_BUTTON_X:
				press(r, KEY_ENTER, true)
			JOY_BUTTON_Y:
				press(r, KEY_SLASH)
		return true
	if r.paused:
		match key:
			JOY_BUTTON_START, JOY_BUTTON_A, JOY_BUTTON_B:
				press(r, KEY_P)
			JOY_BUTTON_X:
				press(r, KEY_ENTER, true)
			JOY_BUTTON_Y:
				press(r, KEY_SLASH)
			JOY_BUTTON_LEFT_SHOULDER:
				press(r, KEY_R)
			JOY_BUTTON_RIGHT_SHOULDER:
				press(r, KEY_F)
				if r.paused and not r.club.enabled:
					press(r, KEY_P)
			JOY_BUTTON_DPAD_UP:
				press(r, KEY_U)
			JOY_BUTTON_DPAD_DOWN:
				press(r, KEY_M)
			JOY_BUTTON_DPAD_LEFT:
				press(r, KEY_H, true)
			JOY_BUTTON_DPAD_RIGHT:
				press(r, KEY_BRACKETRIGHT)
			JOY_BUTTON_RIGHT_STICK:
				press(r, KEY_COMMA)
		return true
	match key:
		JOY_BUTTON_A:
			press(r, KEY_X if r.sail else KEY_G)
		JOY_BUTTON_B:
			brake = true
		JOY_BUTTON_X:
			press(r, KEY_B)
		JOY_BUTTON_Y:
			press(r, KEY_C)
		JOY_BUTTON_START:
			press(r, KEY_P)
			r.instruments.guide.page = 2
		JOY_BUTTON_LEFT_SHOULDER:
			press(r, KEY_Z if r.sail else KEY_U)
		JOY_BUTTON_RIGHT_SHOULDER:
			if r.sail:
				press(r, KEY_X)
			else:
				press(r, KEY_C, true)
		JOY_BUTTON_DPAD_UP:
			press(r, KEY_T)
		JOY_BUTTON_DPAD_DOWN:
			press(r, KEY_BACKSPACE)
		JOY_BUTTON_DPAD_LEFT:
			press(r, KEY_K)
		JOY_BUTTON_DPAD_RIGHT:
			press(r, KEY_BRACKETLEFT)
	return true
