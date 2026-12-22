extends RefCounted
## Player for the harbour tour. All chapter marks, the camera path and the
## soundtrack share one clock in seconds. No recorded video is played.

const DECK = 7584.0
const CHAPTERS = [
	[0.0, "Harbour highlights", "海港掠影"],
	[94.127367, "Circular Quay", "环形码头"],
	[344.0, "Opera House", "悉尼歌剧院"],
	[948.0, "Rose Bay", "玫瑰湾"],
	[1466.0, "Watsons Bay", "沃森湾"],
	[2518.0, "Sydney Cove", "悉尼湾"],
	[2960.0, "Harbour Bridge", "海港大桥"],
	[3052.0, "Luna Park", "月神公园"],
	[3658.0, "Darling Harbour", "达令港"],
	[3886.0, "Barangaroo", "巴兰加鲁"],
	[4419.0, "Walsh Bay", "沃尔什湾"],
	[4880.0, "Manly ferry", "前往曼利"],
	[5720.0, "Sydney Heads", "悉尼港口"],
	[6214.0, "Manly Wharf", "曼利码头"],
	[6760.0, "Middle Head", "中岬"],
	[7120.0, "Return to Sydney", "返回悉尼"],
	[7354.0, "Bennelong Point", "贝尼朗角"],
	[7535.0, "Fairlight", "费尔莱特号"],
	[DECK, "On deck", "走上甲板"],
]
const PAD_KEYS = {
	JOY_BUTTON_A: KEY_ENTER,
	JOY_BUTTON_B: KEY_ESCAPE,
	JOY_BUTTON_BACK: KEY_ESCAPE,
	JOY_BUTTON_START: KEY_SPACE,
	JOY_BUTTON_Y: KEY_H,
	JOY_BUTTON_X: KEY_M,
	JOY_BUTTON_LEFT_SHOULDER: KEY_UP,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_DOWN,
	JOY_BUTTON_DPAD_UP: KEY_UP,
	JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
	JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
	JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
}
const TRACK_WIDTH = 924.0
const HIDE_AFTER_MS = 5500

var show_until := 0
var pointer := Vector2(-1, -1)
var controls: Array[Rect2] = []
var track := Rect2()
var keys: Array[Key] = [KEY_SPACE, KEY_UP, KEY_DOWN, KEY_ENTER, KEY_ESCAPE]


func chapter(t: float) -> int:
	for i in range(CHAPTERS.size() - 1, 0, -1):
		if t >= CHAPTERS[i][0]:
			return i
	return 0


func open(r) -> void:
	# Only start on the title screen. A paused race keeps its own water,
	# weather, checkpoint and opponent state.
	if r.club.screen != "home" or not r.club.attract or r.flight or r.film_active:
		return
	r.club.unlock(r)
	r.start_ferry_tour()
	pointer = Vector2(-1, -1)
	controls.clear()
	track = Rect2()
	reveal(r)
	r.update_ferry_tour(0.0)


func close(r) -> void:
	r.stop_flight(false)
	r.club.showroom(r)


func take_over(r) -> void:
	var from := Vector2(r.cam.position.x, r.cam.position.z)
	if r.ui.visible:
		# The introductory route map has no corresponding view on the water.
		from = Vector2(-292, 40)
	r.sail = false
	r.leave_ferry_tour()
	if not r.safe(r.pos) or r.near_hull(r.pos) or r.pos.distance_to(from) > 950.0:
		# Deck, wharf and aerial shots may be above buildings or a busy berth.
		r.club.choice = r.club.FREE
		r.club.district = r.club.nearest_base(from)
		r.club.settings[r.club.FREE] = 0
		r.club.start(r)
	else:
		r.vessel_contacts.read(r)
		r.club.ride_from_film(r)


func step(r, dt: float) -> void:
	if r.passenger_walk:
		var direction := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
		if direction == 0.0:
			return
		r.flight_t = clampf(r.flight_t + direction * dt * 1.28, DECK, r.tour_duration - 0.01)
	elif r.filmhold:
		return
	else:
		r.flight_t += dt * r.tour_rate
	if r.flight_t >= r.tour_duration:
		close(r)
	else:
		r.update_ferry_tour(r.flight_t)


func showing(r) -> bool:
	return show_until > Time.get_ticks_msec() or (r.filmhold and show_until > 0)


func reveal(r) -> void:
	show_until = Time.get_ticks_msec() + HIDE_AFTER_MS
	r.tour_overlay.queue_redraw()


func seek(r, seconds: float) -> void:
	if r.passenger_walk:
		r.passenger_walk = false
		r.filmhold = false
	r.centre_view()
	r.flight_t = clampf(seconds, 0.0, r.tour_duration - 0.02)


func command(r, key: Key) -> void:
	match key:
		KEY_ESCAPE, KEY_F3:
			close(r)
			return
		KEY_Q:
			r.finish_app()
			return
		KEY_ENTER, KEY_KP_ENTER:
			take_over(r)
			return
		KEY_H:
			if showing(r):
				show_until = 0
				r.tour_overlay.queue_redraw()
			else:
				reveal(r)
			return
		KEY_SPACE:
			r.passenger_walk = false
			r.filmhold = not r.filmhold
		KEY_TAB:
			if r.flight_t >= DECK:
				r.passenger_walk = not r.passenger_walk
				r.filmhold = r.passenger_walk
		KEY_M:
			r.muted_tour = not r.muted_tour
		KEY_BRACKETRIGHT, KEY_BRACKETLEFT:
			r.tour_rate = clampf(r.tour_rate * (2.0 if key == KEY_BRACKETRIGHT else 0.5), 0.25, 2.0)
		KEY_UP, KEY_DOWN:
			var index := chapter(r.flight_t) + (1 if key == KEY_DOWN else -1)
			seek(r, CHAPTERS[clampi(index, 0, CHAPTERS.size() - 1)][0])
		KEY_LEFT, KEY_RIGHT:
			seek(r, r.flight_t + (5.0 if key == KEY_RIGHT else -5.0))
		KEY_HOME:
			seek(r, 0.0)
		_:
			return
	reveal(r)
	r.update_ferry_tour(r.flight_t)


func handle(r, event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		r.gamepad.active = false
		command(r, KEY_Q if event.meta_pressed and event.keycode == KEY_W else event.keycode)
	elif event is InputEventJoypadButton and event.pressed and PAD_KEYS.has(event.button_index):
		command(r, PAD_KEYS[event.button_index])
	elif event is InputEventMouseMotion:
		pointer = event.position
		if r.dragging_view:
			r.pan_delta = (r.pan_delta - event.relative * 0.003).clamp(Vector2(-2.53, -1.13), Vector2(2.53, 1.13))
			r.update_ferry_tour(r.flight_t)
		elif pointer.y > r.tour_overlay.size.y * 0.7 or showing(r):
			reveal(r)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			r.centre_view()
			r.dragging_view = event.pressed
			r.update_ferry_tour(r.flight_t)
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			r.gamepad.active = false
			pointer = event.position
			if showing(r):
				for i in controls.size():
					if controls[i].has_point(pointer):
						command(r, keys[i])
						return
				if track.has_point(pointer):
					seek(r, r.tour_duration * (pointer.x - track.position.x) / track.size.x)
					r.update_ferry_tour(r.flight_t)
			reveal(r)


func stamp(seconds: float) -> String:
	return "%d:%02d:%02d" % [floori(seconds / 3600), floori(seconds / 60) % 60, floori(seconds) % 60]


func draw(r) -> void:
	var ui: Control = r.tour_overlay
	if r.flight_t > r.tour_duration - 1.5 and not r.filmhold:
		var fade := smoothstep(r.tour_duration - 1.5, r.tour_duration, r.flight_t)
		ui.draw_rect(Rect2(Vector2.ZERO, ui.size), Color("031521", fade))
	if not showing(r):
		return
	var h = r.instruments
	var width := minf(TRACK_WIDTH, ui.size.x - 100.0)
	var origin := Vector2(floorf((ui.size.x - width) * 0.5), floorf(ui.size.y - 122.0))
	var i := chapter(r.flight_t)
	var name: String = h.l(CHAPTERS[i][1], CHAPTERS[i][2])
	var title: String = h.l("FERRY   /   %02d     ", "渡轮   /   %02d     ") % (i + 1)
	var status: String = h.l("Muted     ", "已静音     ") if r.muted_tour else ""
	if r.passenger_walk:
		status += h.l("W / S   Walk     Tab   Resume     ", "W / S   行走     Tab   继续     ")
	elif r.flight_t >= DECK:
		status += h.l("Tab   Walk on deck     ", "Tab   甲板漫步     ")
	if r.tour_rate != 1.0:
		status += str(r.tour_rate) + "×     "
	status += stamp(r.flight_t) + "    /    " + stamp(r.tour_duration)
	ui.draw_rect(Rect2(origin - Vector2(22, 26), Vector2(width + 44, 123)), Color("041725ed"))
	ui.draw_string(h.f, origin, title + name, HORIZONTAL_ALIGNMENT_LEFT, width * .48, 18, h.white)
	ui.draw_string(h.regular, origin, status, HORIZONTAL_ALIGNMENT_RIGHT, width, 16, h.chalk)
	track = Rect2(origin + Vector2(0, 7), Vector2(width, 29))
	var bar := origin + Vector2(0, 20)
	var filled: float = width * r.flight_t / r.tour_duration
	ui.draw_rect(Rect2(bar, Vector2(width, 3)), Color("536875"))
	ui.draw_rect(Rect2(bar, Vector2(filled, 3)), h.green)
	for item in CHAPTERS:
		ui.draw_rect(Rect2(bar + Vector2(width * item[0] / r.tour_duration, -2), Vector2(2, 7)), h.chalk)
	ui.draw_circle(bar + Vector2(filled, 1.5), 5, h.green, true, -1, true)

	var pad = r.gamepad.layout
	if not r.dragging_view and track.has_point(pointer):
		var to: float = r.tour_duration * (pointer.x - track.position.x) / width
		var stop = CHAPTERS[chapter(to)]
		var hint: String = stamp(to) + "     " + h.l(stop[1], stop[2])
		var length := ceilf(h.f.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 36.0
		var tip := Vector2(clampf(pointer.x - length * .5, origin.x, origin.x + width - length), origin.y - 77)
		ui.draw_rect(Rect2(tip, Vector2(length, 40)), h.green)
		ui.draw_string(h.f, tip + Vector2(0, 26), hint, HORIZONTAL_ALIGNMENT_CENTER, length, 16, h.corners)
	var labels = (
		[pad.label("Start"), pad.label("LB"), pad.label("RB"), "A", "B"]
		if r.gamepad.active
		else ["Space", "↑", "↓", "Return", "Esc"]
	)
	var captions = [
		h.l("Play", "播放") if r.filmhold else h.l("Pause", "暂停"),
		h.l("Previous", "上一站"),
		h.l("Next", "下一站"),
		h.l("Ride nearby", "就近骑行"),
		h.l("Back", "返回"),
	]
	controls.clear()
	for j in labels.size():
		var rect := Rect2(
			origin + Vector2(width * [0.0, .208, .414, .589, .845][j], 40),
			Vector2(width * [.186, .184, .153, .234, .155][j], 38)
		)
		controls.append(rect)
		var hover := rect.has_point(pointer)
		var ink: Color = h.corners if hover else (h.green if j == 3 else h.white)
		ui.draw_rect(rect, h.green if hover else Color("ffffff0e"))
		ui.draw_string(
			h.f,
			rect.position + Vector2(0, 25),
			labels[j] + "    " + captions[j],
			HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x,
			16,
			ink
		)
