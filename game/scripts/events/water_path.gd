extends RefCounted
## Optional exploration waypoint routing along static water channels.
## Distinguish a mast from a ski. Moving traffic has to be read by
## the player. The route is a suggestion, never an autopilot command.
var graph = AStar2D.new()
var nodes = PackedVector2Array()
var low = PackedInt32Array()
var enabled_rig = PackedByteArray()
var cells = {}
var ready = false
var board = false
var dest = Vector2.INF
var origin = Vector2.INF
var guide = Vector2.INF
var path = PackedVector2Array()
var length_left = .0
var offset = 0
var survey_time = 0
var refresh_at = -1.
var refits = 0
var mask_state = false
var yielding = false
var page_from = Vector2.INF
var page_dest = Vector2.INF
var page_rig = false
var page = PackedVector2Array()
var page_metres = .0
const CELL = 88.
const BEND = 112.


func read():
	if ready:
		return
	var f = FileAccess.open(preload("res://assets.gd").path("hydrograph.bin"), FileAccess.READ)
	if f == null:
		return
	var n = f.get_32()
	var m = f.get_32()
	if n < 2 or m < 1 or f.get_length() != 8 + 12 * (n + m):
		return
	var pts = f.get_buffer(12 * n).to_float32_array()
	var a = f.get_buffer(12 * m).to_int32_array()
	f.close()
	graph.reserve_space(n)
	enabled_rig.resize(n)
	for k in n:
		var p = Vector2(pts[k * 3], pts[k * 3 + 1])
		graph.add_point(k, p, pts[k * 3 + 2])
		nodes.append(p)
		var q = Vector2i((p / CELL).floor())
		if not cells.has(q):
			cells[q] = []
		cells[q].append(k)
	for k in m:
		var x = a[k * 3]
		var y = a[k * 3 + 1]
		graph.connect_points(x, y)
		if a[k * 3 + 2]:
			low.append(x)
			low.append(y)
		else:
			enabled_rig[x] = 1
			enabled_rig[y] = 1
	ready = true


func rig(flag):
	if mask_state == flag:
		return
	for i in range(0, low.size(), 2):
		if flag:
			graph.disconnect_points(low[i], low[i + 1])
		else:
			graph.connect_points(low[i], low[i + 1])
	mask_state = flag


func clear():
	yielding = false
	path.clear()
	dest = Vector2.INF
	guide = Vector2.INF
	origin = Vector2.INF
	offset = 0
	length_left = .0
	refresh_at = -1.


func passable(r, p, q, room = .0):
	# The broad chart uses 4 m cells. Marina fingers and intertidal
	# pockets use the finer obstacle mask on each side of the bend.
	var step = 1.83
	if (
		p.x < -12150. and p.y > -2292.
		or p.x > -8490. and p.x < -7990. and p.y > -575. and p.y < -86.
		or p.x > -5510. and p.x < -5130. and p.y > -52. and p.y < 310.
	):
		step = .098
	if (
		(p.x > 2800. and p.x < 3160. and p.y > -6060. and p.y < -5620.)
		or p.distance_squared_to(Vector2(1597., -2121.)) < 32400.
		or p.distance_squared_to(Vector2(-6384., -1397.)) < 19600.
	):
		step = .098
	var n = maxi(1, ceili(p.distance_to(q) / step))
	for j in range(1, n):
		var a = p.lerp(q, float(j) / n)
		if not r.safe(a) or (room > 0. and r.shore_depth(a) < room):
			return false
	return true


func nearest(r, p):
	var cell = Vector2i((p / CELL).floor())
	var d = 148. * 148.
	var id = -1
	# Visit the cell of the point first. Predefined destinations are nodes.
	for shift in [
		Vector2i.ZERO,
		Vector2i.LEFT,
		Vector2i.RIGHT,
		Vector2i.UP,
		Vector2i.DOWN,
		Vector2i(-1, 1),
		Vector2i(1, 1),
		Vector2i(-1, -1),
		Vector2i(1, -1)
	]:
		if not cells.has(cell + shift):
			continue
		for i in cells[cell + shift]:
			if r.sail and not enabled_rig[i]:
				continue
			var v = p.distance_squared_to(nodes[i])
			if v < .0001:
				return i
			if v >= d or not passable(r, p, nodes[i]):
				continue
			d = v
			id = i
	return id


func solve(r, p, q):
	if not ready:
		read()
	if not ready:
		return PackedVector2Array()
	if p.distance_to(q) < 278. and passable(r, p, q):
		return PackedVector2Array([p, q])
	rig(r.sail)
	var i = nearest(r, p)
	var j = nearest(r, q)
	if i < 0 or j < 0:
		return PackedVector2Array()
	var section = graph.get_point_path(i, j)
	if section.is_empty():
		return PackedVector2Array()
	if section[0].distance_to(p) > .02:
		section.insert(0, p)
	if section[-1].distance_to(q) > .02:
		section.append(q)
	return section


func follows(r, q):
	return not path.is_empty() and dest == q and board == r.sail and guide.is_finite()


func plot(r, q, t):
	var start = Time.get_ticks_usec()
	board = r.sail
	path = solve(r, r.pos, q)
	offset = 0
	origin = r.pos
	dest = q
	guide = q
	refresh_at = t + 1.61
	refits += 1
	survey_time = Time.get_ticks_usec() - start


func advance(r, q, t):
	yielding = false
	if not q.is_finite():
		if dest.is_finite():
			clear()
		return
	if not dest.is_finite() or q != dest or board != r.sail or t < refresh_at - 2.:
		plot(r, q, t)
	elif (
		t >= refresh_at
		and (
			not guide.is_finite()
			or (path.is_empty() and origin.distance_to(r.pos) > 26.)
			or (not path.is_empty() and r.pos.distance_to(path[offset]) > 157.)
		)
	):
		plot(r, q, t)
	if path.is_empty():
		return
	var k = offset
	var dmin = r.pos.distance_squared_to(path[k])
	for n in range(k + 1, mini(path.size(), k + 12)):
		var d = r.pos.distance_squared_to(path[n])
		if d < dmin and passable(r, r.pos, path[n]):
			k = n
			dmin = d
	offset = k
	# Pick a visible point ahead, without cutting behind a pier or a point.
	var tail = offset
	var end = mini(path.size(), offset + 18)
	for j in range(offset + 1, end):
		if r.pos.distance_squared_to(path[j]) > BEND * BEND and j > offset + 1:
			break
		tail = j
	guide = Vector2.INF
	for j in range(tail, offset - 1, -1):
		if j < path.size() - 1 and r.pos.distance_squared_to(path[j]) < 9.:
			continue
		var room = 4.1 if j > offset + 1 else .0
		if not passable(r, r.pos, path[j], room):
			continue
		if j == offset and offset + 1 < path.size() and r.pos.distance_squared_to(path[j]) < 64.:
			continue
		guide = path[j]
		tail = j
		break
	if not guide.is_finite():
		# Tight bends sometimes require a sub-three-metre cue. Do not skip
		# one when there is no longer a visible shortcut to the next leg.
		for j in range(mini(path.size() - 1, offset + 3), offset - 1, -1):
			if r.pos.distance_squared_to(path[j]) < .004:
				continue
			if not passable(r, r.pos, path[j]):
				continue
			guide = path[j]
			tail = j
			break
	if not guide.is_finite():
		length_left = r.pos.distance_to(q)
		return
	length_left = r.pos.distance_to(guide)
	for j in range(tail, path.size() - 1):
		length_left += path[j].distance_to(path[j + 1])
	# Use the same predictive contact list as the tour for nearby traffic.
	# This changes only the HUD, never throttle, yaw or the actual boat.
	if absf(r.speed) > 1.1 and guide.distance_to(r.pos) > 5.:
		var desired = guide - r.pos
		var detour = r.club.road.harbour_line(r, desired, true)
		if detour.distance_squared_to(desired) > 4.:
			yielding = true
			if r.safe(r.pos + detour) and passable(r, r.pos, r.pos + detour, 1.7):
				guide = r.pos + detour


func trace(h, r, c, ink, q):
	if page_dest != q or page_rig != r.sail or r.pos != page_from:
		page = solve(r, r.pos, q)
		page_dest = q
		page_rig = r.sail
		page_from = r.pos
		page_metres = .0
		for j in range(1, page.size()):
			page_metres += page[j - 1].distance_to(page[j])
	if page.size() < 2:
		return
	var box = ink.chart.grow(-2.)
	var edges = PackedVector2Array(
		[box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	)
	var trail = PackedVector2Array()
	for v in page:
		trail.append(ink.charted(v))
	for section in Geometry2D.intersect_polyline_with_polygon(trail, edges):
		if section.size() < 2:
			continue
		h.path(section, Color("041823ef"), 6.34)
		h.path(section, Color("70f4d5f3"), 2.95)


func mini(h, r, origin_, scale_, rad):
	if not follows(r, dest):
		return
	var line = PackedVector2Array([origin_])
	var first = guide
	if yielding:
		line.append(origin_ + ((guide - r.pos) * scale_).limit_length(rad - 7.))
	for i in range(offset, path.size()):
		if first != path[i]:
			continue
		var delta = (path[i] - r.pos) * scale_
		line.append(origin_ + delta.limit_length(rad - 7.))
		if delta.length() >= rad - 7. or i >= path.size() - 1:
			break
		first = path[i + 1]
	if line.size() < 2:
		return
	h.path(line, Color("031624de"), 5.)
	h.path(line, Color("ffcd80eb") if yielding else Color("72fed2eb"), 2.45)
