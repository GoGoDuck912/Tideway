extends RefCounted
## Entry, event transitions and timing. No extra scene load on route changes.
const RACE = 0
const TRIAL = 1
const FREE = 2
const STYLE = 3
const CRUISE = 4
const SERIES = 5
const MODE = [
	["Race", "对手竞速"],
	["Time trial", "个人计时"],
	["Explore", "自由探索"],
	["Freestyle", "花式挑战"],
	["Cruise", "观景巡航"],
	["Cup series", "港湾杯赛"]
]
const COURSES = [
	"east",
	"olympic",
	"blitz",
	"quay",
	"sprint",
	"loop",
	"sound",
	"iron",
	"classic",
	"bayrun",
	"riverbend",
	"canada",
	"wrecks",
	"majors",
	"flypast"
]
const WEATHER = ["drift", "cotton", "cloud", "sunrise", "slant", "bay", "pale"]
var book = preload("res://scripts/events/logbook.gd").new()
var road = preload("res://scripts/events/fairway.gd").new()
var pack = preload("res://scripts/events/pack.gd").new()
var series = preload("res://scripts/events/series.gd").new()
var guide = preload("res://scripts/events/cruise.gd").new()
var style = preload("res://scripts/events/style_heat.gd").new()
var chime = preload("res://scripts/audio/score_audio.gd").new()
var navigator = preload("res://scripts/events/water_path.gd").new()
var lookout = preload("res://scripts/scene/lookout.gd").new()
var inlets = preload("res://scripts/ui/inlets.gd").new()
var ink = preload("res://scripts/ui/open_water.gd").new()
var credits = preload("res://scripts/ui/credits.gd").new()
var locker = preload("res://scripts/ui/locker.gd").new()
var boats = preload("res://scripts/events/gridboats.gd").new()
var routes = {}
var sites = []
var lookup = {}
var bases = []
var arenas = []
var enabled = false
var live = false
var attract = true
var screen = "home"
var previous_screen = ""
var top = false
var tour_again = false
var home_time = .0
var intro = .0
var current = -1
var choice = RACE
var course = 0
var settings = [1, 1, 0, 0, 1, 1]
var arena = 0
var district = 0
var route_key = "east"
var route_data = {}
var record_key = ""
var initial = {}
var ghost = PackedFloat32Array()
var holder = []
var index = 0
var track = PackedFloat32Array()
var sample_at = .0
var events = []
var compare = .0
var offset = .0
var countdown = .0
var launch = -5.
var announced = 0
var penalty = .0
var valid = true
var elapsed = .0
var last_pass = -20.
var combo = 0
var restart_count = 0
var perfect = 0
var margin = .0
var pb = false
var medal = 0
var value = .0
var course_best = .0
var medal_times = []
var anchor = Vector2.ZERO
var aim = Vector2.ZERO
var aim_name = ""
var focus = -1
var stamp = -1
var stamped_at = -111.
var last = Vector2.ZERO
var hint_at = -7.
var goal = false
var star = false
var actual_trip = .0
var refresh = 0
var next_visit = 0.
var old_age = .0
var old_gate = -1
var old_pos = Vector2.ZERO
var show_ghost = true
var ghost_lead = .0
var level = 1
var restore_screen = ""
var prompt = .0
var restart_focus = -1
var default_sky = -1
var note = ["", ""]
var note_end = .0
var warning = false
var air_gap = -1.
var next_gap = .0
var snap = []
var paused_menu = []
var local_names = preload("res://scripts/ui/water_names.gd").new()


func install(r):
	var c = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("events.json")))
	local_names.read()
	inlets.read()
	navigator.read()
	routes = c.courses
	sites = c.sites
	for item in sites:
		lookup[item.id] = item
	bases = c.bases
	arenas = c.arenas
	book.install(r, routes)
	var options = book.data.options
	for i in settings.size():
		var q = options.get("set" + str(i), settings[i])
		if book.valid_num(q):
			settings[i] = clampi(int(q), 0, limits(i) - 1)
	if options.has("course") and COURSES.has(options.course):
		course = COURSES.find(options.course)
	var mode = options.get("mode", 0)
	if book.valid_num(mode):
		choice = clampi(int(mode), RACE, SERIES)
	if book.valid_num(options.get("cup")):
		series.cup = clampi(int(options.cup), 0, series.LEGS.size() - 1)
	for key in ["district", "arena"]:
		var q = options.get(key, 0)
		if book.valid_num(q):
			set(key, clampi(int(q), 0, (bases if key == "district" else arenas).size() - 1))
	enabled = true
	keep_water_clear(r)
	chime.install(r)
	ink.install(r)
	boats.install(r)
	locker.install(r, self)
	showroom(r)


func keep_water_clear(r):
	# Move decorative moorings lying across a gate line to a free berth.
	var lanes = []
	for key in routes:
		var leg = routes[key].points
		for j in range(1, leg.size()):
			lanes.append([point2(leg[j - 1]), point2(leg[j])])
	var count = 0
	for row in r.moored:
		if not in_lane(row[1], lanes, 34.):
			continue
		var found = false
		for ring in range(1, 12):
			if found:
				break
			for side in 28:
				var at = row[1] + Vector2(21. * ring, 0.).rotated(TAU * side / 28. + .173 * ring)
				if in_lane(at, lanes, 43.):
					continue
				var clear = true
				for other in r.moored:
					if row[0] != other[0] and at.distance_squared_to(other[1]) < 45. * 45.:
						clear = false
						break
				if not clear or r.near_hull(at) or not r.safe(at):
					continue
				for corner in 8:
					var q = at + Vector2(16.5, .0).rotated(corner * PI * .25)
					if not r.safe(q) or r.near_hull(q):
						clear = false
						break
				if not clear:
					continue
				row[1] = at
				row[0].position = r.point(at, .0)
				found = true
				count += 1
				break


func in_lane(p, lanes, width):
	for group in lanes:
		if Geometry2D.get_closest_point_to_segment(p, group[0], group[1]).distance_squared_to(p) < width * width:
			return true
	return false


func save_menu():
	var pref = book.data.options
	pref.mode = choice
	pref.course = COURSES[course]
	pref.cup = series.cup
	pref.district = district
	pref.arena = arena
	for i in settings.size():
		pref["set" + str(i)] = settings[i]
	book.save()


func limits(i):
	return [3, 2, 2, 2, 3, 3][i]


func text(h, pair):
	return pair[int(h.cn)]


func selected():
	if choice == SERIES:
		return series.next_key(self)
	return COURSES[course]


func setting(h, i = -1):
	if i < 0:
		i = choice
	var n = settings[i]
	match i:
		RACE, SERIES:
			return ["轻松", "运动", "职业"][n] if h.cn else ["Rookie", "Sport", "Pro"][n]
		TRIAL:
			return h.l("PB ghost", "最佳回放") if n == 1 else h.l("Solo", "单独计时")
		CRUISE:
			return ["悠闲", "观景", "快速"][n] if h.cn else ["Leisure", "Scenic", "Express"][n]
		_:
			return h.l("Jet ski", "水上摩托") if n == 0 else h.l("Windsurf", "帆板")


func selected_route():
	return routes[selected()]


func row():
	return bases[district] if choice == FREE else arenas[arena]


func key_for(kind, key, setting_id):
	if kind in [RACE, SERIES]:
		return "r-" + key + "-" + str(setting_id)
	if kind == STYLE:
		return "s-" + key + "-" + str(setting_id)
	return "t-" + key


func selected_key():
	return key_for(choice, arenas[arena][0] if choice == STYLE else selected(), settings[choice])


func plans(t):
	var top = t.metres / 26.59 + maxf(1.7, t.places.size() * .15)
	return [top * 1.394, top * 1.175, top * 1.038]


func point2(p):
	return Vector2(p[0], p[1])


func go_position(loc):
	return Vector2(loc[1], loc[2])


func yaw_toward(p):
	return atan2(p.x, -p.y)


func unlock(r):
	reset_toolbar()
	r.pointer_input.cancel()
	r.gamepad.interlock()
	r.rest_eyes()
	r.photo = false
	r.ui.visible = true
	r.instruments.guide.buttons.clear()
	ink.clear()


func showroom(r):
	unlock(r)
	series.stop()
	paused_menu = []
	live = false
	attract = true
	current = -1
	screen = "home"
	top = true
	home_time = .0
	r.reset_trial(true, false, false)
	r.paused = false
	r.free = true
	r.course_ok = false
	r.autopilot = false
	r.speed = .0
	r.clock = 37.7
	r.pos = Vector2(246., -361.)
	r.yaw = -2.204
	r.racing = false
	r.animate_passage(r.clock)
	r.maritime(.0)
	r.view()
	r.ui.queue_redraw()


func suspend(r, which):
	unlock(r)
	# Browsing a different arena must not move the current run to it.
	if live and which == "home" and paused_menu.is_empty():
		paused_menu = [
			SERIES if series.live else current, course, arena, district, settings.duplicate(), series.cup
		]
	previous_screen = screen
	screen = which
	if not attract:
		r.paused = true
	if which == "map":
		ink.open_map(r, self)
	r.soundscape.silence(true)
	r.ui.queue_redraw()


func resume(r):
	inlets.active = false
	unlock(r)
	restore_menu()
	screen = "ride" if live else "home"
	if r.finished:
		screen = "end"
	r.paused = false
	r.soundscape.silence(r.audio.stream_paused)
	r.ui.queue_redraw()


func restore_menu():
	if paused_menu.size() != 6:
		return
	choice = paused_menu[0]
	course = paused_menu[1]
	arena = paused_menu[2]
	district = paused_menu[3]
	settings = paused_menu[4]
	series.cup = paused_menu[5]
	paused_menu = []


func set_card(r, kind):
	choice = posmod(kind, MODE.size())
	intro = .0
	ink.clear()
	chime.hit("tap", .48, .943 + choice * .036)
	r.ui.queue_redraw()


func cycle_route(r, step):
	if choice == FREE:
		district = posmod(district + step, bases.size())
	elif choice == SERIES:
		series.cup = posmod(series.cup + step, series.LEGS.size())
	elif choice == STYLE:
		arena = posmod(arena + step, arenas.size())
	else:
		course = posmod(course + step, COURSES.size())
	chime.hit("tap", .42, .86)
	r.ui.queue_redraw()


func cycle_setting(r, step):
	settings[choice] = posmod(settings[choice] + step, limits(choice))
	chime.hit("tap", .38, 1.14)
	r.ui.queue_redraw()


func two_routes(r, idx):
	if choice == FREE or choice == STYLE:
		set_card(r, CRUISE)
	elif choice == SERIES:
		set_card(r, RACE)
	course = idx
	intro = .0
	ink.clear()
	r.ui.queue_redraw()


func prepare(r):
	lookout.cancel()
	aim_name = ""
	navigator.clear()
	inlets.riding = -1
	inlets.active = false
	unlock(r)
	paused_menu = []
	live = false
	top = false
	attract = false
	screen = "ride"
	pack.clear()
	boats.clear()
	if choice == SERIES:
		series.begin(self)
	else:
		series.stop()
	current = RACE if choice == SERIES else choice
	route_key = selected()
	if current in [STYLE, FREE]:
		var launch_site = row()
		route_key = "east" if launch_site[1] > -2000 else "olympic"
	route_data = routes[route_key]
	r.select_itinerary(false)
	r.reset_trial(false, false, false)
	r.quay_route = route_key == "quay"
	r.route.clear()
	for a in route_data.points:
		r.route.append(point2(a))
	r.places = route_data.places.duplicate()
	r.spawn(1)
	r.film_speed_limit = 27.77
	r.clock = .0
	r.elapsed = .0
	r.gate = 1
	r.racing = false
	r.autopilot = false
	r.finished = false
	r.free = current in [FREE, CRUISE, STYLE]
	r.course_ok = false
	r.sail = current in [FREE, STYLE] and settings[current] == 1
	r.soundscape.silence(r.audio.stream_paused)
	r.delay = .0
	r.notice = ""
	r.wind = 1.
	if current in [RACE, TRIAL, STYLE]:
		r.weather = 0
		r.storm = .0
	var sky = default_sky if default_sky >= 0 else WEATHER.find(route_data.theme)
	if current in [STYLE, FREE] and default_sky < 0:
		sky = 0
	if sky >= 0 and sky < WEATHER.size():
		r.sky_index = sky
		if r.sky_lighting.choice != WEATHER[sky]:
			r.set_sky(WEATHER[sky])
	r.animate_passage(.0)
	r.maritime(.0)
	r.trim = .601
	r.tack_clock = -1.
	r.sailor.active = false
	r.jet_dynamics.clear()
	r.spray_system.clear_trail()
	r.records.clear()
	r.gamepad.release()
	guide.free_helm()
	guide.camera = true
	guide.pace = settings[CRUISE]
	guide.adjustments = 0
	road.build(r.route, route_key)
	restart_count = 0
	old_gate = -1
	level = settings[SERIES] if series.live else settings[RACE]
	focus = -1
	goal = false
	star = false
	stamp = -1
	stamped_at = -111.
	hint_at = -7.
	air_gap = -1.
	next_gap = .0
	valid = true
	prompt = .0
	note_end = .0
	events = []
	offset = .0
	penalty = .0
	combo = 0
	compare = .0
	perfect = 0
	pb = false
	medal = 0
	value = .0
	record_key = selected_key()
	var key = arenas[arena][0] if current == STYLE else route_key
	initial = book.read(record_key, key) if current in [RACE, TRIAL, STYLE] else {}
	course_best = float(initial.get("value", 0.))
	medal_times = plans(route_data)
	countdown = 3.24 if current in [RACE, STYLE] else .0
	announced = 0
	last_pass = -100.
	launch = -4.
	elapsed = .0
	actual_trip = .0
	next_visit = .0
	warning = false
	ghost = PackedFloat32Array()
	ghost_lead = .0
	track = PackedFloat32Array()
	holder = []
	index = 0
	sample_at = .0
	if current == FREE or current == STYLE:
		var loc = row()
		r.pos = go_position(loc)
		r.yaw = yaw_toward(Vector2(loc[3], loc[4]) - r.pos)
		if r.sail:
			if absf(angle_difference(r.sailor.axis(r), r.yaw)) < .98:
				r.yaw = r.sailor.axis(r) + 1.467
			r.trim = r.sheet_angle(absf(angle_difference(r.sailor.axis(r), r.yaw)))
			r.sailor.reset(r)
		if current == STYLE:
			style.setup(r)
			r.wind = 1.18 if r.sail else 1.06
		else:
			focus = sites.find(lookup[loc[0]])
	elif current == RACE:
		pack.launch(r, road, level)
	elif current == TRIAL:
		show_ghost = settings[TRIAL] == 1
		if show_ghost:
			ghost = book.load_track(route_key, course_best)
		record(r, true)
	elif current == CRUISE:
		r.racing = true
		r.autopilot = true
	last = r.pos
	anchor = r.pos
	live = true
	r.vessel_contacts.read(r)
	r.view()
	r.motor()
	r.ui.queue_redraw()


func start(r):
	save_menu()
	prepare(r)
	chime.hit("open", .845)


func restart(r):
	restore_menu()
	if current == FREE and inlets.riding >= 0:
		inlets.launch(r, self, inlets.riding)
		return
	choice = SERIES if series.live else current
	if series.live:
		series.cup = series.entered
		settings[SERIES] = level
		prepare(r)
		chime.hit("open", .763)
		return
	if current == FREE:
		var tgt = bases[district]
		if restart_focus >= 0:
			district = restart_focus
	if current not in [FREE, STYLE]:
		course = COURSES.find(route_key)
	if current == RACE:
		settings[RACE] = level
	prepare(r)
	chime.hit("open", .71)


func tell(r, en, zh, seconds = 3.24):
	note = [en, zh]
	note_end = elapsed + seconds
	r.delay = .0


func hold_safely(r):
	if r.safe(r.pos) and not r.near_hull(r.pos):
		return
	var a = r.pos
	for i in range(1, 10):
		for j in 12:
			var p = a + Vector2.UP.rotated(j * PI / 6.) * i * 5.5
			if r.safe(p) and not r.near_hull(p):
				r.pos = p
				return


func reset_gate(r):
	if current == FREE:
		district = nearest_base(r.pos)
		jump_to(r, district)
		return
	if current == STYLE:
		var time = r.elapsed
		r.spawn(1)
		var a = arenas[arena]
		r.pos = go_position(a)
		r.yaw = yaw_toward(Vector2(a[3], a[4]) - r.pos)
		r.elapsed = time
		style.reset(r)
	else:
		r.spawn(r.gate)
		r.drift = Vector2.ZERO
		if current == TRIAL:
			valid = false
		if current == RACE:
			penalty += 3.
			combo = 0
			pack.tow = .0
		if current == CRUISE:
			guide.free_helm()
			guide.last_gate = -1
	hold_safely(r)
	last = r.pos
	old_gate = -1
	restart_count += 1
	r.records.clear()
	r.spray_system.clear_trail()
	r.jet_dynamics.clear()
	r.view()
	if current == TRIAL:
		tell(r, "Practice • Time will not be saved", "练习中，本趟不计最佳成绩")
	elif current == RACE:
		tell(r, "Recovered    +3.00 s", "重回赛道　+3.00 秒")
	else:
		tell(r, "Back on the water", "已返回水面")


func resolve(r):
	if r.finished and screen == "end":
		return
	screen = "end"
	r.autopilot = false
	r.finished = true
	r.film_speed_limit = 27.77
	r.photo = false
	r.ui.visible = true
	unlock(r)
	value = r.elapsed + penalty
	valid = valid and not r.flight and not r.ferry_tour
	var challenge = current == STYLE
	if challenge:
		value = style.points
		for limit in style.medal:
			if value >= limit:
				medal += 1
	elif current == RACE:
		if penalty > .0:
			# CPU finishes during the recovery surcharge count against the result.
			for q in ceili(penalty * 30.):
				r.elapsed += 1. / 30.
				pack.update(r, road, 1. / 30.)
			r.elapsed = value - penalty
		pack.rank = pack.podium.size() + 1
		medal = 4 - pack.rank
	elif current == TRIAL and valid:
		for cutoff in medal_times:
			if value < cutoff:
				medal += 1
	if current == CRUISE:
		book.save()
	elif value > .0 and valid:
		if not challenge and events.size() == r.route.size() - 1:
			events[-1] = value
		var code = arenas[arena][0] if challenge else route_key
		if current == RACE and series.live:
			series.close(self)
		pb = book.submit(record_key, code, value, medal, challenge, events)
		if pb and current == TRIAL:
			record(r, true)
			book.write_track(route_key, track, value)
	chime.hit("win" if medal == 3 or (pb and course_best > .0) else "finish", .978)
	r.gamepad.pulse(.719)
	ink.clear()
	r.ui.queue_redraw()


func record(r, force):
	if track.size() > 810000:
		return
	var t = r.elapsed
	if t < sample_at and not force:
		return
	if force and not track.is_empty() and absf(t - track[track.size() - book.STRIDE]) < .00032:
		track.resize(track.size() - book.STRIDE)
	for v in [t, r.pos.x, r.pos.y, r.yaw, r.speed, r.bank, r.hull_pitch, r.fly, r.hull_roll]:
		track.append(v)
	sample_at = (floorf(t / book.STEP) + 1.) * book.STEP


func playback(r):
	var t = r.elapsed
	if ghost.is_empty() or t > course_best or not show_ghost:
		holder = []
		return
	var stride = book.STRIDE
	while index + 2 * stride < ghost.size() and ghost[index + stride] <= t:
		index += stride
	var q = clampf((t - ghost[index]) / maxf(.0001, ghost[index + stride] - ghost[index]), .0, 1.)
	if holder.is_empty():
		holder.resize(stride)
	for k in stride:
		holder[k] = (
			lerp_angle(ghost[index + k], ghost[index + stride + k], q)
			if k == 3
			else lerpf(ghost[index + k], ghost[index + stride + k], q)
		)
	# Use the recorded gate index as well as position. At a figure-eight or
	# on lap two a nearest-point query can put the ghost on the wrong lap.
	var marks = initial.get("times", [])
	if marks.size() == r.route.size() - 1:
		var which = clampi(marks.bsearch(t, false) + 1, 1, marks.size())
		var delta = road.score(r.pos, r.gate) - road.score(Vector2(holder[1], holder[2]), which)
		ghost_lead = delta if absf(delta - ghost_lead) > 58. else lerpf(ghost_lead, delta, .24)


func free_here(r, show_note = true):
	navigator.clear()
	restore_menu()
	series.stop()
	tour_again = false
	restart_focus = -1
	if r.close_camera:
		r.toggle_close_camera()
	unlock(r)
	pack.clear()
	boats.clear()
	holder = []
	ghost = PackedFloat32Array()
	countdown = .0
	choice = FREE
	current = FREE
	attract = false
	live = true
	valid = false
	r.course_ok = false
	r.finished = false
	r.free = true
	r.paused = false
	r.autopilot = false
	r.film_speed_limit = 27.77
	screen = "ride"
	settings[FREE] = int(r.sail)
	last = r.pos
	old_gate = -1
	anchor = r.pos
	focus = -1
	goal = false
	district = nearest_base(r.pos)
	stamped_at = -111.
	next_visit = .0
	stamp = -1
	r.racing = r.speed > 1.
	r.soundscape.silence(r.audio.stream_paused)
	r.view()
	if show_note:
		var k = r.gamepad.layout.label("Back") if r.gamepad.active else "N"
		tell(r, "Free ride     •     " + k + "   Open chart", "自由探索　　" + k + " 打开地图")


func nearest_base(p):
	var j = 0
	for i in bases.size():
		if go_position(bases[i]).distance_squared_to(p) < go_position(bases[j]).distance_squared_to(p):
			j = i
	return j


func nearest_site(p, only_new = false):
	var d = 1.e15
	var result = -1
	for i in sites.size():
		var it = sites[i]
		if only_new and book.data.seals.has(it.id):
			continue
		var v = point2(it.point).distance_squared_to(p)
		if v < d:
			d = v
			result = i
	return result


func jump_to(r, i):
	district = clampi(i, 0, bases.size() - 1)
	choice = FREE
	current = FREE
	settings[FREE] = int(r.sail)
	start(r)
	tell(r, "Explore   /   " + lookup[bases[district][0]].title[0], "探索　/　" + lookup[bases[district][0]].title[1])


func check_site(r):
	if elapsed < next_visit:
		return
	next_visit = elapsed + .162
	var idx = nearest_site(r.pos)
	if idx < 0:
		return
	var site = sites[idx]
	var gap = point2(site.point).distance_to(r.pos)
	# Travel is an aid to discovery, never a stamp vending machine.
	if inlets.riding >= 0 and not inlets.discover:
		inlets.discover = r.pos.distance_squared_to(anchor) >= 64.
	if gap <= site.radius and elapsed > 1.1 and (inlets.riding < 0 or inlets.discover):
		if stamp != idx or book.data.seals.has(site.id) == false:
			stamp = idx
			stamped_at = elapsed
			star = book.stamp(site.id)
			chime.hit("stamp" if star else "near", .89 if star else .526)
			if star:
				r.gamepad.pulse(.431)
			note_end = .0
		if focus == idx:
			focus = -1
			goal = false
	elif stamp >= 0 and r.pos.distance_to(point2(sites[stamp].point)) > sites[stamp].radius + 90.:
		stamp = -1
	if goal and r.pos.distance_to(aim) < 31.:
		goal = false
		tell(r, "Waypoint reached", "已到达标记点")
		chime.hit("near")


func takeover(r):
	if not is_tour(r):
		return
	free_here(r, false)
	tour_again = true
	if r.gamepad.active:
		tell(r, "Manual steering   /   ↑ to resume cruise", "已接管　　↑ 继续巡航")
	else:
		tell(r, "Manual steering   /   T to resume cruise", "已接管　　T 继续巡航")


func resume_tour(r):
	if tour_again and current == FREE and not r.sail:
		var next = r.route[r.gate]
		if (
			r.pos.distance_to(Geometry2D.get_closest_point_to_segment(r.pos, r.route[r.gate - 1], next)) < 74.
			and r.pos.distance_to(next) < r.route[r.gate - 1].distance_to(next) + 25.
		):
			r.racing = true
			r.autopilot = true
			current = CRUISE
			choice = CRUISE
			guide.free_helm()
			guide.last_gate = 0
			old_gate = -1
			tour_again = false
			tell(r, "Cruise resumed", "已恢复巡航")
			return
	set_card(r, CRUISE)
	suspend(r, "home")


func is_tour(r):
	return live and current == CRUISE and r.autopilot and not r.flight and not r.film_active and not r.ferry_tour


func automatic(r, dest):
	if route_key == "quay":
		return r.marine_traffic.route_target(r.pos, dest, r.speed, r.clock)
	return road.harbour_line(r, dest)


func gate_tick(r, dt, from):
	var g = r.gate
	var target = r.route[g]
	var leg = target - r.route[g - 1]
	var dir = leg.normalized()
	var cross = r.pos - target
	var d = cross.length()
	var tolerance = 20.1 if current in [RACE, TRIAL] else 19.98
	var along = cross.dot(dir)
	var segment = Geometry2D.get_closest_point_to_segment(target, from, r.pos)
	var crossed = segment.distance_squared_to(target) < tolerance * tolerance
	if current == CRUISE:
		if old_gate != g:
			old_gate = g
			old_age = r.clock
			old_pos = r.pos
		elif r.clock - old_age > 4.3:
			var drift = r.pos.distance_to(old_pos)
			if drift < 4.:
				reset_gate(r)
				guide.adjustments += 1
				return
			old_age = r.clock
			old_pos = r.pos
	warning = along > 21. or (along > -11 and absf(cross.cross(dir)) > 21.)
	if not crossed:
		return
	last_pass = elapsed
	margin = absf((segment - target).cross(dir))
	if current != CRUISE:
		events.append(r.elapsed + penalty)
		var previous = initial.get("times", [])
		if previous.size() >= g:
			compare = events[-1] - previous[g - 1]
		if margin < 6.7:
			combo += 1
			perfect += 1
		else:
			combo = 0
		if g < r.route.size() - 1:
			chime.hit("near" if combo < 3 else "combo", .56, 1. + .043 * mini(combo, 6))
			if combo >= 3:
				r.gamepad.pulse(.42)
	if g < r.route.size() - 1:
		r.gate += 1
		warning = false
	else:
		resolve(r)


func tick(r, dt, from):
	if not live or r.film_active or r.flight or r.ferry_tour or r.film_camera:
		return false
	if r.finished:
		return true
	elapsed += dt
	if not r.sail:
		air_gap = -1.
	elif elapsed >= next_gap:
		var facing = Vector2(sin(r.yaw), -cos(r.yaw))
		air_gap = r.mooring_field.mast_ahead(r.pos, facing, maxf(r.speed, .0))
		next_gap = elapsed + .151
	var movement = from.distance_to(r.pos)
	if movement < maxf(2., dt * 44.):
		actual_trip += movement
		book.data.distance += movement
	if current == FREE:
		if elapsed >= next_visit:
			check_site(r)
			var target = aim if goal else (point2(sites[focus].point) if focus >= 0 else Vector2.INF)
			navigator.advance(r, target, elapsed)
		return true
	if not r.racing:
		return true
	if current == STYLE:
		style.update(r, dt)
		if r.elapsed + 1.e-5 >= style.limit:
			r.elapsed = style.limit
			resolve(r)
		return true
	if current == RACE:
		pack.update(r, road, dt)
		r.film_speed_limit = 27.77 + pack.tow * 1.6
	elif current == TRIAL:
		if valid:
			record(r, false)
		playback(r)
	gate_tick(r, dt, from)
	return true


func stage(r, dt):
	if not enabled or r.film_active or r.flight or r.ferry_tour:
		return false
	if r.backgrounded:
		return false
	if credits.visible:
		return true
	var d = clampf(dt, .0, .093)
	intro += d
	if lookout.active and lookout.update(r, self, d):
		return true
	if screen == "locker":
		locker.age += d
	if screen in ["home", "locker"] or (attract and screen == "help"):
		if attract:
			# Only the title scene may change craft. In a paused race the actual
			# vehicle must be untouched even when the user browses other cards.
			var preview = choice in [FREE, STYLE] and settings[choice] == 1
			if preview != r.sail:
				r.sail = preview
				r.tack_clock = -1.
				r.trim = r.sheet_angle(absf(angle_difference(r.sailor.axis(r), r.yaw))) if r.sail else .0
				if r.sail:
					r.sailor.reset(r)
				else:
					r.sailor.active = false
			home_time += d
			r.clock += d
			r.animate_passage(r.clock)
			r.maritime(d)
		return true
	if screen in ["end", "map"]:
		return true
	if r.paused:
		return false
	if countdown > .0 and live:
		var cue = clampi(ceili(countdown), 1, 4)
		if cue != announced:
			if cue < 4:
				chime.hit("tick", .94, 1. + .061 * (3 - cue))
			announced = cue
		countdown = maxf(.0, countdown - d)
		if countdown <= .0:
			r.racing = true
			launch = elapsed
			chime.hit("start", 1.)
			r.gamepad.pulse(.544)
		return true
	return false


func place(r):
	if not enabled or r.flight or r.ferry_tour or r.film_active or r.film_camera:
		return
	if attract:
		# Always use the live harbour; no poster behind the title. Gentle
		# lateral dolly with a small wave-induced rise independent of the boat.
		var t = home_time
		var d = Vector2.UP.rotated(r.yaw)
		var side = d.rotated(PI * .5)
		var pivot = r.pos
		var slide = sin(.149 * t + .18)
		var boom = -d * (6.72 + .34 * cos(t * .103)) + side * (3.26 + slide * .54)
		if r.sail:
			boom = -d * (9.52 + .43 * cos(t * .103)) - side * (7.29 + slide * .72)
		var cam = r.point(pivot + boom, 1.38 + .089 * cos(.39 * t) + .043 * r.wave(pivot))
		r.cam.position = cam
		r.cam.fov = 31.9 + 1.4 * sin(t * .108)
		var front = r.point(pivot, 2.017 if r.sail else .96)
		var f = (front - cam).normalized()
		var right = f.cross(Vector3.UP).normalized()
		r.cam.look_at(front - right * (1.447 if r.sail else .768) + Vector3.UP * .38)
		r.buoys.hide()
	if screen == "locker" and locker.page == 0 and (attract or r.mode != 1 or r.orbit):
		locker.camera(r)
	if live and current == FREE:
		r.buoys.hide()
	if live and current == RACE and countdown > .0 and r.mode == 0 and not r.orbit:
		var boom = smoothstep(.0, 3.22, countdown)
		var axis = Vector2.UP.rotated(r.yaw)
		var left = Vector2(axis.y, -axis.x)
		var target = r.point(r.pos + axis * 1.62, 1.11)
		var opening = r.point(r.pos - axis * 9.1 + left * 2.61, 2.59)
		var basis = Basis.looking_at(target - opening)
		r.cam.transform = r.cam.transform.interpolate_with(Transform3D(basis, opening), boom)
		r.cam.fov = lerpf(r.cam.fov, 41., boom)
	boats.pose(r, self)
	if lookout.active:
		lookout.place(r, self)


func present(r):
	if lookout.active:
		r.lens_effects.hide()
	if enabled:
		chime.live(r, pack.riders if screen == "ride" and live and current == RACE else [])


func overlay(h, r):
	if not enabled or r.film_active or r.flight or r.ferry_tour:
		return false
	if credits.visible:
		credits.draw(h, r, ink)
	elif lookout.active:
		lookout.paint(h, r, self)
	elif screen == "home":
		ink.home(h, r, self)
	elif screen == "locker":
		locker.paint(h, r, self)
	elif screen == "end":
		ink.finish(h, r, self)
	elif screen == "map":
		ink.map_page(h, r, self)
	elif screen == "help" or r.paused:
		return false
	elif not live:
		return false
	elif not r.photo and not r.close_camera:
		ink.ride(h, r, self)
	else:
		return false
	return true


var stick = Vector2.ZERO
var toolbar = ""
var asking_exit = false


func reset_toolbar():
	toolbar = ""
	asking_exit = false


func toolbar_key(r, k):
	var items = (
		["resume", "locker", "controls", "lang", "quit", "credits"]
		if live
		else ["highlights", "shores", "locker", "controls", "lang", "quit", "credits", "ferry"]
	)
	if k == KEY_ESCAPE:
		reset_toolbar()
	elif k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		asking_exit = false
		var step = 1 if k in [KEY_RIGHT, KEY_DOWN] else -1
		toolbar = items[posmod(items.find(toolbar) + step, items.size())]
	elif k == KEY_ENTER:
		var op = toolbar
		if toolbar == "quit" and not asking_exit:
			asking_exit = true
		else:
			reset_toolbar()
			action(r, op, 2 if op == "controls" else 0)
	r.ui.queue_redraw()


var return_from_film = false


func active(r):
	return enabled and live and not (r.film_active or r.flight or r.ferry_tour or r.film_camera)


func play_film(r):
	return_from_film = true
	restore_screen = screen
	snap = [r.route.duplicate(), r.places.duplicate()]
	boats.clear()
	locker.apply(r, 0)
	r.start_film()


func film_restore(r):
	if not enabled or not return_from_film or snap.size() != 2:
		return
	r.route = snap[0].duplicate()
	r.places = snap[1].duplicate()
	screen = restore_screen
	locker.apply(r, locker.id_)
	return_from_film = false
	snap = []
	ink.clear()


func ride_from_film(r):
	if not enabled:
		return
	free_here(r, false)
	tour_again = false
	live = true
	r.ui.visible = true


func guide_page(r, page):
	unlock(r)
	if screen != "help":
		previous_screen = screen
		r.instruments.guide.board_preview = r.sail
	screen = "help"
	r.paused = true
	r.soundscape.silence(true)
	r.instruments.guide.page = page
	r.ui.queue_redraw()


func close_guide(r):
	if previous_screen == "home":
		screen = "home"
		r.paused = live
		r.instruments.guide.page = 0
		unlock(r)
		r.ui.queue_redraw()
	else:
		resume(r)


func select_map(r, i, move = false):
	if move:
		var near = int(sites[i].launch)
		jump_to(r, near)
	else:
		resume(r)
	focus = i
	goal = false
	tell(r, "Destination   /   " + sites[i].title[0], "目的地　/　" + sites[i].title[1])
	chime.hit("near", .73)


func action(r, what, id_ = 0):
	if what.begins_with("bay"):
		inlets.click(r, self, what, id_)
		return
	if what.begins_with("locker"):
		locker.action(r, self, what, id_)
		return
	match what:
		"ferry":
			r.ferry_player.open(r)
		"credits":
			credits.set_open(r, true)
		"shores":
			if attract:
				menu_key(r, KEY_I, false)
		"highlights":
			if attract or screen == "map":
				menu_key(r, KEY_V, false)
		"card":
			set_card(r, id_)
		"route":
			cycle_route(r, id_)
		"pair":
			two_routes(r, id_)
		"toggle":
			cycle_setting(r, id_)
		"start":
			start(r)
		"resume":
			resume(r)
		"home":
			if screen != "home":
				suspend(r, "home")
		"cruise":
			set_card(r, CRUISE)
			start(r)
		"restart":
			restart(r)
		"free":
			free_here(r)
		"map":
			suspend(r, "map")
		"pin":
			select_map(r, id_)
		"jump":
			select_map(r, id_, true)
		"film":
			play_film(r)
		"controls":
			guide_page(r, id_)
		"padcheck":
			r.gamepad.tester.enter(r)
		"lang":
			r.instruments.guide.set_language(r.instruments, r)
			chime.hit("tap", .56)
			ink.clear()
		"quiet":
			r.audio.stream_paused = not r.audio.stream_paused
			r.soundscape.silence(r.audio.stream_paused or r.paused)
			r.instruments.guide.store(r.instruments, r)
			chime.live(r, [])
		"quit":
			r.finish_app()
	r.ui.queue_redraw()


func menu_key(r, key, shift):
	if screen == "home" and key == KEY_F3:
		action(r, "ferry")
		return
	if screen == "home" and key == KEY_F1:
		action(r, "credits")
		return
	if screen == "home" and key == KEY_G:
		r.gamepad.tester.enter(r)
		return
	if key == KEY_SLASH:
		action(r, "lang")
		return
	if key == KEY_Q:
		action(r, "quit")
		return
	if key == KEY_M:
		action(r, "quiet")
		return
	if screen == "locker":
		locker.keypress(r, self, key, shift)
		return
	if screen == "home" and key in [KEY_I, KEY_V, KEY_H] and attract:
		choice = FREE
		prepare(r)
		if key in [KEY_V, KEY_H]:
			inlets.favourites(r, self, key == KEY_H)
		else:
			inlets.open(r, self, true)
		return
	if screen == "map":
		if key in [KEY_V, KEY_H] and not shift:
			inlets.favourites(r, self, key == KEY_H)
			return
		if key in [KEY_I, KEY_Y]:
			inlets.toggle(r, self)
			return
		if inlets.active:
			inlets.command(r, self, key)
			return
		match key:
			KEY_ESCAPE, KEY_N, KEY_P:
				resume(r)
			KEY_UP, KEY_W:
				ink.bump(r, self, -1)
			KEY_DOWN, KEY_S:
				ink.bump(r, self, 1)
			KEY_LEFT, KEY_A:
				ink.bump(r, self, -6)
			KEY_RIGHT, KEY_D:
				ink.bump(r, self, 6)
			KEY_ENTER, KEY_KP_ENTER:
				select_map(r, ink.pin, shift)
			KEY_SPACE:
				select_map(r, ink.pin, true)
			KEY_BACKSPACE:
				goal = false
				focus = -1
				resume(r)
			KEY_TAB:
				var i = nearest_site(r.pos, true)
				if i >= 0:
					ink.locate(r, self, i)
		return
	if screen == "end":
		match key:
			KEY_ENTER, KEY_KP_ENTER, KEY_R, KEY_SPACE:
				restart(r)
			KEY_F:
				free_here(r)
			KEY_ESCAPE, KEY_P, KEY_TAB:
				suspend(r, "home")
		return
	match key:
		KEY_DOWN, KEY_S:
			set_card(r, choice + 1)
		KEY_UP, KEY_W:
			set_card(r, choice - 1)
		KEY_LEFT, KEY_A:
			cycle_route(r, -1)
		KEY_RIGHT, KEY_D:
			cycle_route(r, 1)
		KEY_1, KEY_2:
			two_routes(r, key - KEY_1)
		KEY_E, KEY_TAB:
			cycle_setting(r, -1 if shift else 1)
		KEY_3:
			set_card(r, FREE)
		KEY_N:
			locker.open(r, self)
		KEY_4:
			set_card(r, SERIES)
		KEY_T:
			set_card(r, CRUISE)
		KEY_F:
			set_card(r, FREE)
		KEY_B:
			if choice not in [FREE, STYLE]:
				set_card(r, FREE)
			cycle_setting(r, 1)
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
			start(r)
		KEY_P:
			if shift:
				play_film(r)
			else:
				guide_page(r, 0)
		KEY_PERIOD:
			guide_page(r, 2)
		KEY_BRACKETRIGHT:
			r.render_settings.set_preset(r, (r.render_settings.tier + 1) % 3)
			r.instruments.guide.store(r.instruments, r)
			r.ui.queue_redraw()
		KEY_ESCAPE:
			if live:
				resume(r)
			else:
				set_card(r, RACE)
		KEY_R:
			if live:
				restart(r)


func joy(r, e):
	var k = 0
	if not r.gamepad.focus:
		return
	if e is InputEventJoypadButton and e.pressed:
		if screen == "home":
			if r.gamepad.layout.solo and toolbar == "":
				if e.button_index == JOY_BUTTON_LEFT_SHOULDER:
					locker.open(r, self)
					return
				if e.button_index == JOY_BUTTON_RIGHT_SHOULDER:
					play_film(r)
					return
			if e.button_index == JOY_BUTTON_START and r.gamepad.layout.is_nintendo:
				if toolbar == "":
					toolbar = "controls"
				else:
					reset_toolbar()
				r.ui.queue_redraw()
				return
			if e.button_index in [JOY_BUTTON_BACK, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_Y]:
				reset_toolbar()
			match e.button_index:
				JOY_BUTTON_BACK:
					locker.open(r, self)
					return
				JOY_BUTTON_LEFT_STICK:
					r.gamepad.tester.enter(r)
					return
				JOY_BUTTON_RIGHT_STICK:
					play_film(r)
					return
				JOY_BUTTON_Y:
					guide_page(r, 2)
					return
		elif screen == "map":
			if r.gamepad.layout.solo:
				if e.button_index == JOY_BUTTON_LEFT_SHOULDER:
					menu_key(r, KEY_V, false)
					return
				if e.button_index == JOY_BUTTON_RIGHT_SHOULDER:
					menu_key(r, KEY_H, false)
					return
			if e.button_index == JOY_BUTTON_LEFT_STICK:
				menu_key(r, KEY_TAB, false)
				return
			if e.button_index == JOY_BUTTON_RIGHT_STICK:
				menu_key(r, KEY_BACKSPACE, false)
				return
	if e is InputEventJoypadMotion:
		if e.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return
		var a = e.axis_value
		var i = 0 if e.axis == JOY_AXIS_LEFT_X else 1
		if absf(a) < .365:
			stick[i] = .0
		if absf(a) < .72 or stick[i] != .0:
			return
		stick[i] = signf(a)
		k = (KEY_RIGHT if a > .0 else KEY_LEFT) if i == 0 else (KEY_DOWN if a > .0 else KEY_UP)
	else:
		if not e.pressed:
			return
		k = (
			{
				JOY_BUTTON_DPAD_UP: KEY_UP,
				JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
				JOY_BUTTON_DPAD_LEFT: KEY_LEFT,
				JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT,
				JOY_BUTTON_A: KEY_ENTER,
				JOY_BUTTON_START: KEY_ENTER,
				JOY_BUTTON_B: KEY_ESCAPE,
				JOY_BUTTON_X: KEY_SPACE if screen == "map" else KEY_TAB,
				JOY_BUTTON_Y: KEY_F if screen == "end" else (KEY_Y if screen == "map" else KEY_P),
				JOY_BUTTON_LEFT_SHOULDER: KEY_LEFT,
				JOY_BUTTON_RIGHT_SHOULDER: KEY_RIGHT,
				JOY_BUTTON_BACK: KEY_ESCAPE
			}
			. get(e.button_index, 0)
		)
	if k:
		r.gamepad.device = e.device
		r.gamepad.active = true
		if screen == "home" and toolbar != "":
			toolbar_key(r, k)
		else:
			menu_key(r, k, false)


func handle(r, e):
	if not enabled or r.flight or r.ferry_tour or r.film_active or r.film_camera:
		return false
	var key = e is InputEventKey
	var pad = e is InputEventJoypadButton or e is InputEventJoypadMotion
	var button = e is InputEventMouseButton
	var press = key and e.pressed and not e.echo
	if press and (e.meta_pressed or e.ctrl_pressed or e.alt_pressed):
		if e.keycode in [KEY_Q, KEY_W] and e.meta_pressed:
			r.finish_app()
		return true
	if credits.visible:
		credits.handle(r, e)
		return true
	if lookout.active:
		if lookout.input(r, self, e):
			return true
	if (
		screen == "map"
		and inlets.active
		and e is InputEventJoypadButton
		and e.pressed
		and e.button_index == JOY_BUTTON_RIGHT_STICK
	):
		r.gamepad.active = true
		inlets.observe(r, self)
		return true
	if screen in ["home", "end", "map", "locker"]:
		if (press or (button and e.pressed)) and not r.gamepad.injecting:
			reset_toolbar()
		if pad:
			joy(r, e)
		elif press:
			if not r.gamepad.injecting:
				r.gamepad.active = false
			menu_key(r, e.keycode, e.shift_pressed)
		elif button or e is InputEventMouseMotion:
			ink.pointer(r, self, e)
		return true
	if screen == "help" or r.paused:
		if e is InputEventJoypadMotion and r.gamepad.layout.solo and e.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			var i = 0 if e.axis == JOY_AXIS_LEFT_X else 1
			if absf(e.axis_value) < .365:
				stick[i] = .0
			if absf(e.axis_value) > .72 and stick[i] == 0.:
				stick[i] = signf(e.axis_value)
				if i == 0:
					r.gamepad.press(r, KEY_BRACKETRIGHT if stick[i] > .0 else KEY_H, stick[i] < .0)
				else:
					r.gamepad.press(r, KEY_M if stick[i] > .0 else KEY_U)
			return true
		if (
			pad
			and e is InputEventJoypadButton
			and e.pressed
			and screen == "help"
			and previous_screen == "home"
			and r.instruments.guide.page == 2
			and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
		):
			r.instruments.guide.board_preview = not r.instruments.guide.board_preview
			r.ui.queue_redraw()
			return true
		if (
			(press and e.keycode == KEY_G and r.instruments.guide.page == 2)
			or (pad and e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_LEFT_STICK)
		):
			r.gamepad.tester.enter(r)
			return true
		if pad and e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_BACK, JOY_BUTTON_X]:
			if screen == "help" and previous_screen == "home":
				close_guide(r)
			else:
				suspend(r, "home")
			return true
		if (
			pad
			and e is InputEventJoypadButton
			and e.pressed
			and e.button_index in [JOY_BUTTON_START, JOY_BUTTON_A, JOY_BUTTON_B]
		):
			close_guide(r)
			return true
		if not press:
			return false
		var k = e.keycode
		if k in [KEY_P, KEY_ESCAPE] and not e.shift_pressed:
			close_guide(r)
			return true
		if k in [KEY_ENTER, KEY_KP_ENTER]:
			if screen == "help" and previous_screen == "home":
				close_guide(r)
			else:
				suspend(r, "home")
			return true
		if k == KEY_Q:
			r.finish_app()
			return true
		if k == KEY_P and e.shift_pressed:
			play_film(r)
			return true
		if k == KEY_BACKSPACE and screen == "help" and previous_screen == "home":
			close_guide(r)
			return true
		if k == KEY_N and screen == "help" and previous_screen == "home":
			close_guide(r)
			locker.open(r, self)
			return true
		if attract and k in [KEY_R, KEY_F, KEY_B, KEY_BACKSPACE, KEY_T, KEY_O, KEY_J, KEY_C, KEY_G]:
			if k == KEY_B or k == KEY_F:
				choice = FREE
			if k == KEY_T:
				choice = CRUISE
			if k == KEY_B:
				settings[FREE] = 1
			if k in [KEY_F, KEY_B, KEY_T, KEY_R]:
				start(r)
			return true
		if k not in [KEY_R, KEY_F, KEY_T, KEY_BACKSPACE, KEY_B, KEY_N]:
			return false
		if screen == "help":
			close_guide(r)
	if not live:
		return false
	if pad:
		if e is InputEventJoypadButton and e.pressed:
			if (
				e.button_index == JOY_BUTTON_BACK
				or (e.button_index == JOY_BUTTON_LEFT_STICK and r.gamepad.layout.solo)
			):
				if current == FREE:
					suspend(r, "map")
				else:
					suspend(r, "home")
				return true
			if e.button_index == JOY_BUTTON_LEFT_STICK:
				if current == FREE:
					inlets.open(r, self)
				elif current == TRIAL:
					r.gamepad.press(r, KEY_N)
				elif is_tour(r):
					r.gamepad.press(r, KEY_T, true)
				return true
			if e.button_index == JOY_BUTTON_RIGHT_STICK:
				if current == FREE and inlets.riding >= 0:
					inlets.cycle(r, self, 1, false)
				else:
					r.gamepad.press(r, KEY_H, true)
				return true
			if (
				is_tour(r)
				and (
					e.button_index in [JOY_BUTTON_A, JOY_BUTTON_B]
					or (
						r.gamepad.layout.solo
						and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
					)
				)
			):
				takeover(r)
		if is_tour(r) and e is InputEventJoypadMotion:
			if (
				(
					e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_LEFT_X]
					or (e.axis == JOY_AXIS_LEFT_Y and r.gamepad.layout.is_nintendo)
				)
				and absf(e.axis_value) > .264
			):
				takeover(r)
				# The intentional motion that ended auto-cruise is also the first drive input.
				r.gamepad.blocked.erase(e.axis)
	if button and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if ink.play_pointer(r, self, e.position):
			return true
		if is_tour(r):
			takeover(r)
	if not press:
		return false
	var k = e.keycode
	if e.shift_pressed and k == KEY_P:
		play_film(r)
		return true
	if k in [KEY_ENTER, KEY_KP_ENTER]:
		suspend(r, "home")
		return true
	if k == KEY_ESCAPE or k == KEY_P:
		if r.close_camera and k == KEY_ESCAPE:
			return false
		guide_page(r, 0)
		return true
	if k == KEY_R:
		restart(r)
		return true
	if k == KEY_F:
		if current == FREE:
			suspend(r, "home")
		else:
			free_here(r)
		return true
	if k == KEY_I and current == FREE:
		inlets.open(r, self)
		return true
	if k in [KEY_COMMA, KEY_PERIOD] and current == FREE and inlets.riding >= 0:
		inlets.cycle(r, self, 1 if k == KEY_PERIOD else -1, e.shift_pressed)
		return true
	if k == KEY_N:
		if current == FREE:
			suspend(r, "map")
		elif current == TRIAL:
			show_ghost = not show_ghost
			if show_ghost and ghost.is_empty():
				ghost = book.load_track(route_key, course_best)
			if show_ghost and ghost.is_empty():
				tell(r, "Complete a clean run to set a ghost", "首次完成有效计时后可用个人回放")
			else:
				tell(
					r,
					"Personal ghost   /   " + ("On" if show_ghost else "Off"),
					"个人回放　/　" + ("开" if show_ghost else "关")
				)
		else:
			suspend(r, "home")
		return true
	if k == KEY_T:
		if not is_tour(r):
			resume_tour(r)
		elif e.shift_pressed:
			guide.camera = not guide.camera
			guide.last_gate = 0
			tell(
				r,
				"Tour cameras   /   " + ("On" if guide.camera else "Off"),
				"巡航运镜　/　" + ("开" if guide.camera else "关")
			)
		else:
			takeover(r)
		return true
	if is_tour(r):
		if k in [KEY_C, KEY_J, KEY_O] or (k == KEY_V and e.shift_pressed):
			guide.camera = false
		if k in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_B, KEY_G]:
			takeover(r)
	if k == KEY_BACKSPACE:
		if countdown <= .0:
			reset_gate(r)
		return true
	if k == KEY_B:
		r.gamepad.interlock()
		if current != FREE:
			free_here(r)
		if r.paused:
			resume(r)
		settings[FREE] = int(not r.sail)
		return false
	if k in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]:
		if current == FREE:
			jump_to(r, 9 if k == KEY_0 else k - KEY_1)
		return true
	if (
		(
			k
			in [
				KEY_F1,
				KEY_F2,
				KEY_F3,
				KEY_F4,
				KEY_F5,
				KEY_F6,
				KEY_F7,
				KEY_F8,
				KEY_F9,
				KEY_F10,
				KEY_F11,
				KEY_F12,
				KEY_I,
				KEY_E,
				KEY_Y
			]
		)
		or (k in [KEY_Z, KEY_X] and (not r.sail or e.shift_pressed))
	):
		return true
	if e.shift_pressed and k in [KEY_G, KEY_K, KEY_L, KEY_R, KEY_O]:
		return true
	if k in [KEY_G, KEY_X, KEY_Z] and countdown > .0:
		return true
	return false
