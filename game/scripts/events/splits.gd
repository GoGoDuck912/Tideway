extends RefCounted
## Compare against the same gate in a single, complete personal-best run.
## Never combine the quickest sections from different laps. Course, route
## revision, all gates and finish time must agree before showing deltas.
const ProfileStore = preload("res://scripts/events/profile_store.gd")
const TYPES = ["manly", "quay"]
const REV = "harbour-11-572"
var root = ""
var cache = [[], []]
var current = []
var last = .0
var delta = .0
var index = 0
var compare = false
var achieved = false
var invalid = false


func clear():
	current = []
	last = .0
	delta = .0
	index = 0
	compare = false
	achieved = false
	invalid = false


func setup(r):
	root = r.save_root
	for course in 2:
		var file = root.path_join(TYPES[course] + "-splits.json")
		var n = r.harbour_course.size() - 1 if course == 0 else r.quay_course.size() - 1
		if not FileAccess.file_exists(file):
			continue
		var f = FileAccess.open(file, FileAccess.READ)
		if f == null or f.get_length() > 8192:
			continue
		var profile = JSON.parse_string(f.get_as_text())
		f.close()
		var best = r.best if course == 0 else r.quay_best
		if accept(profile, course, n, best):
			cache[course] = profile.gates.duplicate()


func accept(profile, course, n, best):
	if (
		not (profile is Dictionary)
		or profile.get("revision", "") != REV
		or profile.get("route", "") != TYPES[course]
	):
		return false
	var gates = profile.get("gates", [])
	if not gates is Array or gates.size() != n or n < 1:
		return false
	var previous = .0
	for t in gates:
		if not (t is float or t is int) or not is_finite(t) or t <= previous:
			return false
		previous = t
	return absf(previous - best) < .001


func save(course):
	if root.is_empty():
		return
	var name = root.path_join(TYPES[course] + "-splits.json")
	var result = {"route": TYPES[course], "revision": REV, "gates": current}
	if not ProfileStore.write(name, JSON.stringify(result, "", false, true).to_utf8_buffer()):
		push_warning("Unable to write gate times")


func eligible(r):
	return not (
		r.free or r.autopilot or r.sail or not r.course_ok or r.film_camera or r.flight or r.ferry_tour or invalid
	)


func reached(r):
	if not eligible(r):
		return
	if not r.racing or r.elapsed <= last or r.gate != current.size() + 1:
		invalid = true
		return
	var route = int(r.quay_route)
	var times = cache[route]
	var n = r.route.size() - 1
	var best = r.quay_best if route else r.best
	index = r.gate
	last = r.elapsed
	current.append(last)
	compare = times.size() == n and absf(times[-1] - best) < .001
	delta = last - times[index - 1] if compare else .0
	if index == n and (best <= .0 or last < best):
		achieved = true
		cache[route] = current.duplicate()
		save(route)


func label():
	var diff = roundi(100. * delta)
	return "%+.2f s" % (diff * .01) if diff != 0 else "±0.00 s"


func draw(h, r, x):
	if index == 0 or not eligible(r) or r.elapsed - last > 4.9 or r.elapsed + 1.e-4 < last:
		return
	var t = r.elapsed - last
	var opacity = (1. - smoothstep(3.84, 4.89, t)) * smoothstep(.0, .147, t)
	if opacity <= .005:
		return
	var colour = h.green if not compare or delta <= .005 else Color("ffac73")
	var score = label() if compare else r.stamp(last)
	var text = (h.l("PB ", "最佳 ") if compare else h.l("Gate ", "航标 ")) + "%02d" % index
	var box = Rect2(x - 174., 117., 174., 32.)
	h.tag_box(box, Color(h.glass, opacity * .766), 7)
	h.words(text, x - 164., 139., 14, Color(h.chalk, opacity), 0, h.f, .0)
	h.words(score, x - 10., 140., 21, Color(colour, opacity), 2, h.digits, .0)
