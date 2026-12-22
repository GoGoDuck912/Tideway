extends RefCounted
## Screen-space navigation for normal play. All route points and ships use the
## same east/south coordinate system as the hulls. A waypoint can move offscreen.
var ui: Control
var f: Font
var regular: Font
var digits: Font
var chart: Texture2D
var fog: GradientTexture2D
var simple = false
var guide = preload("res://scripts/ui/guide.gd").new()
var cn = false
var chinese: Font


func l(en, zh):
	return zh if cn else en


var corners = Color("01121b")
var white = Color("fbfdfb")
var chalk = Color("dce7e8")
var green = Color("7ff9d8")
var sunrise = Color("ff8652")
var glass = Color("051928db")
var border = Color("94c7d04f")
var h = .0
var w = .0


func face(names, weight):
	var letter = SystemFont.new()
	letter.font_names = PackedStringArray(names)
	letter.font_weight = weight
	letter.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_HALF
	letter.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return letter


func install(r):
	ui = r.ui
	f = face(["Avenir Next", "Helvetica Neue", "Arial"], 680)
	regular = face(["Avenir Next", "Helvetica Neue", "Arial"], 510)
	digits = face(["DIN Alternate", "Avenir Next Condensed", "Helvetica Neue", "Arial"], 710)
	chinese = face(["PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans CJK SC"], 610)
	f.fallbacks = [chinese]
	regular.fallbacks = [chinese]
	cn = false
	guide.init(self, r)
	chart = r.maptex
	fog = GradientTexture2D.new()
	var gradients = Gradient.new()
	gradients.colors = PackedColorArray(
		[Color(corners, .78), Color(corners, .516), Color(corners, .222), Color(corners, .049), Color(corners, .0)]
	)
	gradients.offsets = PackedFloat32Array([.0, .29, .56, .83, 1.])
	fog.gradient = gradients
	fog.width = 384
	fog.height = 192
	fog.fill = GradientTexture2D.FILL_RADIAL
	fog.fill_from = Vector2(.5, .5)
	fog.fill_to = Vector2(.5, 1.)


func words(s, x, y, sz: int, col = Color.WHITE, align = 0, font: Font = null, shade = .53):
	if font == null:
		font = f
	var p = Vector2(x, y)
	if align != 0:
		p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * align * .5
	p = p.round()
	if shade > .01:
		ui.draw_string(
			font, p + Vector2(0, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(.002, .023, .042, col.a * shade)
		)
	ui.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func line(a: Vector2, b: Vector2, c: Color, size = 1.):
	ui.draw_line(a, b, c, size, true)


func path(p, c, width = 2.):
	ui.draw_polyline(PackedVector2Array(p), c, width, true)


func shade(x, y, sx, sy, opacity = 1.):
	ui.draw_texture_rect(fog, Rect2(x - sx, y - sy, sx * 2., sy * 2.), false, Color(1., 1., 1., opacity))


func tag_box(box, color, radius = 6, broad = 0):
	var style = StyleBoxFlat.new()
	style.set_corner_radius_all(radius)
	style.bg_color = color
	style.anti_aliasing = true
	if broad:
		style.border_color = border
		style.set_border_width_all(broad)
	ui.draw_style_box(style, box)


func grade(p, bar_width, v, ink, dim = Color("c9e2eb58"), thick = 2.):
	ui.draw_rect(Rect2(p, Vector2(bar_width, thick)), dim)
	ui.draw_rect(Rect2(p, Vector2(bar_width * clampf(v, 0., 1.), thick)), ink)


func mark(p, s, col):
	for i in 3:
		var j = p + Vector2(.0, i * 4.7 * s)
		path(
			[j + Vector2(0, 4) * s, j + Vector2(8, 0) * s, j + Vector2(16, 4) * s, j + Vector2(24, 0) * s],
			col,
			2.4 * s
		)


func gate_pointer(r):
	if r.free and not r.autopilot:
		return
	if r.orbit or r.mode == 2:
		return
	var target = r.route[r.gate]
	var q = r.point(target, .0)
	var view = r.cam.to_local(q)
	var bearing = atan2(view.x, -view.z)
	var s = clampf(bearing * 2., -1., 1.)
	var range_m = r.pos.distance_to(target)
	var x = clampf(w * .5 + s * w * .375, 47., w - 47.)
	var y = clampf(h * .329, 111., h - 200.)
	var show = 1. - smoothstep(.23, .75, absf(bearing))
	if view.z < -.1:
		# A discreet hollow pip just above the horizon. It never sits on the rider.
		var projected = r.cam.unproject_position(q)
		show *= smoothstep(24., 81., minf(projected.x, w - projected.x))
		x = lerpf(47. if bearing < 0. else w - 47., projected.x, show)
		y = lerpf(h * .385, clampf(projected.y - 24., 124., h * .445), show)
	else:
		x = 47. if bearing < 0. else w - 47.
	var p = Vector2(x, y)
	var a = (1. - show) * (-1. if bearing >= 0. else 1.) * PI * .5
	var size = lerpf(11.5, 8., show)
	var alpha = lerpf(.96, .74, show) + .04 * sin(r.clock * 3.55)
	var c0 = Color(corners, alpha * .64)
	var c1 = Color(green, alpha)
	var p1 = p + Vector2(-size, -size * .67).rotated(a)
	var p2 = p + Vector2(size, -size * .67).rotated(a)
	for t in [[c0, 5.1], [c1, 2.6]]:
		path([p1, p, p2], t[0], t[1])
	if show < .02:
		words("%d m" % int(range_m), x, y + 33, 14, white, 1)


func distance_fmt(m: float) -> String:
	return ("%.2f km" % (m * .001)) if m >= 1000. else ("%d m" % floori(m))


func route_info(r):
	var g = r.gate
	var open = r.free and not r.autopilot
	if open:
		for k in range(1, r.route.size()):
			if r.pos.distance_squared_to(r.route[k]) < r.pos.distance_squared_to(r.route[g]):
				g = k
	var metres = r.pos.distance_to(r.route[g])
	var district = "QUAY" if r.quay_route else "HARBOUR"
	var event = "GUIDED" if r.autopilot else ("FREE RIDE" if open else ("WINDSURF" if r.sail else "TIME TRIAL"))
	if cn:
		district = "环形码头" if r.quay_route else "悉尼港"
		event = "自动领航" if r.autopilot else ("自由驾驶" if open else ("风帆" if r.sail else "计时赛"))
	var th = f.get_string_size(r.places[g - 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x
	shade(84., 54., maxf(405., th * 1.34), 202., .882)
	mark(Vector2(39, 34), .935, green)
	words(district + "    /    " + event, 74., 47., 14, white)
	words(r.places[g - 1], 37., 85., 29, white)
	if open:
		words(l("NEARBY", "附近地标"), 39., 109., 13, green)
	else:
		var distance = distance_fmt(metres)
		var px = 38.
		words(distance, px, 113., 21, green, 0, digits)
		var dx = digits.get_string_size(distance, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		var delta = r.route[g] - r.pos
		var bearing = angle_difference(r.yaw, atan2(delta.x, -delta.y))
		var next = Vector2(px + dx + 19., 106.)
		var dir = Vector2.UP.rotated(bearing)
		var side = dir.rotated(PI * .5)
		line(next - dir * 6., next + dir * 6., green, 1.95)
		path([next + side * 4., next + dir * 6., next - side * 4.], green, 1.93)
	if open:
		return
	var count = r.route.size() - 1
	shade(w - 71, 51, 326, 178, .9)
	var desc = "%02d    /    %02d" % [r.gate, count]
	words(l("GATE", "航标"), w - 187., 47., 13, green)
	words(desc, w - 38., 47., 15, white, 2)
	var x = w - 38.
	var tm = r.stamp(r.elapsed)
	words(tm, x, 88., 42, white, 2, digits)
	for i in count:
		var px = 150. / count
		var a = x - 150. + px * i
		var colour = green if i + 1 < r.gate else (white if i + 1 == r.gate else Color("cde3f26f"))
		ui.draw_rect(Rect2(a, 101, px - 2., 3.), colour)
	r.split_times.draw(self, r, x)


func boat(p, d, beam, threat):
	if d.length_squared() < .5:
		return
	var side = d.rotated(PI * .5)
	var ink = Color("ff9269") if threat else Color("f7d899" if beam > 8. else "ffd699")
	var b = clampf(beam * .189, 2., 3.41)
	var a = clampf(beam * .537, 4.8, 7.49)
	if threat:
		ui.draw_circle(p, 9.5, Color("ff845f"), false, 1.32, true)
	var icon = PackedVector2Array(
		[
			p + d * a,
			p + d + side * b,
			p - d * a * .65 + side * b,
			p - d * a * .65 - side * b,
			p + d - side * b,
			p + d * a
		]
	)
	ui.draw_polyline(icon, Color("0a1c2ada"), 2.21, true)
	ui.draw_colored_polygon(icon, ink)


func traffic(r, p, scale, R):
	var charted = r.vessel_contacts
	var alarm = charted.closing if charted.danger > .131 and not r.autopilot else -1
	for j in charted.COUNT:
		if not (charted.used & (1 << j)):
			continue
		var q = charted.map[j]
		var delta = Vector2(q.x, q.y) - r.pos
		var at = delta * scale
		var dist = at.length()
		if dist > R - 7.:
			continue
		var focus = alarm == j
		var course = Vector2(q.z, q.w).normalized()
		var pt = p + at
		if dist < 24.:
			pt = p + at.normalized() * 24.
		if dist < R - 19. and charted.rate[j] > 1.7:
			var lead = clampf(charted.rate[j] * .95, 3., 13.) + 5.
			line(pt, pt + course * lead, Color("ffcf8988"), 1.5)
		boat(pt, course, charted.size[j], focus)
	if alarm < 0:
		return
	# Relative motion, not straight-line distance, selects this one contact.
	var angle = charted.bearing.angle()
	var amber = Color("ff9456")
	ui.draw_arc(p, R + 4., angle - .255, angle + .255, 18, corners, 6., true)
	ui.draw_arc(p, R + 4., angle - .255, angle + .255, 18, amber, 3.65, true)
	var code = l("CROSSING", "交会") + "    " + distance_fmt(charted.distance)
	var center = p - Vector2(0, R + 47.)
	tag_box(Rect2(center - Vector2(75., 14.), Vector2(150., 28.)), Color("071924df"), 8)
	words(code, center.x, center.y + 5., 14, amber, 1)


func radar(r):
	var R = 77.
	var p = Vector2(w - 124., h - 135.)
	var span = clampf(293. + 2.97 * absf(r.speed), 280., 403.) if r.quay_route else 504.
	var scale = R / span
	var pUV = (r.pos + Vector2(15714., 9500.)) * .25
	var wh = chart.get_size()
	var edge = PackedVector2Array()
	var tex = PackedVector2Array()
	var clip = PackedVector2Array()
	for i in 88:
		var d = Vector2.from_angle(TAU * float(i) / 88.)
		edge.append(p + d * R)
		if i % 4 == 0:
			clip.append(p + d * (R - 2.1))
		tex.append((pUV + d * span * .25) / wh)
	ui.draw_circle(p, R + 4., Color("00121f7f"), true, -1., true)
	ui.draw_polygon(edge, PackedColorArray([Color(1., 1., 1., .87)]), tex, chart)
	ui.draw_arc(p, R, .0, TAU, 96, Color("e9fffbab"), 1.3, true)
	for i in 36:
		var d = Vector2.UP.rotated(TAU * i / 36.)
		line(
			p + d * (R - 1.),
			p + d * (R - (7. if i % 9 == 0 else 3.)),
			Color("f3fffdad" if i % 9 == 0 else "e9fff78a"),
			1.25
		)
	var bearing = Vector2.UP.rotated(r.yaw)
	var side = bearing.rotated(PI * .5)
	var target = p + bearing * (R - 1.)
	ui.draw_colored_polygon(
		PackedVector2Array(
			[target + bearing * 5., target + side * 4. - bearing * 2., target - side * 4. - bearing * 2.]
		),
		white
	)
	var course = not r.free or r.autopilot
	if course:
		for i in range(1, r.route.size()):
			var a = p + (r.route[i - 1] - r.pos) * scale
			var b = p + (r.route[i] - r.pos) * scale
			if minf(a.distance_to(p), b.distance_to(p)) > R + a.distance_to(b):
				continue
			var col = green if i >= r.gate else Color("acc1cd8b")
			for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), clip):
				ui.draw_polyline(piece, Color(corners, .7), 4., true)
				ui.draw_polyline(piece, col, 2.05, true)
			if b.distance_to(p) < R - 5.:
				if i == r.gate:
					ui.draw_circle(b, 5., corners, true, -1., true)
					ui.draw_circle(b, 4.5, green, false, 1.8, true)
				else:
					ui.draw_circle(b, 2.5, col, true, -1., true)
	traffic(r, p, scale, R)
	if r.club.enabled:
		r.club.ink.radar(self, r, r.club, p, scale, R)
	if r.sail:
		var wind = r.winddir.normalized()
		var star = wind.orthogonal()
		var tail = p - wind * (R - 15.)
		var angle = (-wind).angle()
		var warning = absf(r.sailor.heading) < .59
		ui.draw_arc(
			p, R - 10., angle - .57, angle + .57, 30, Color("ff916d" if warning else "ee9b7298"), 2.37, true
		)
		line(tail, tail + wind * 19., white, 2.)
		path([tail + wind * 12. + star * 4., tail + wind * 19., tail + wind * 12. - star * 4.], white, 2.)
	ui.draw_circle(p, 14., Color("041927b0"), true, -1., true)
	var kite = PackedVector2Array(
		[
			p + bearing * 11.,
			p - bearing * 8. + side * 7.,
			p - bearing * 4.,
			p - bearing * 8. - side * 7.,
			p + bearing * 11.
		]
	)
	ui.draw_colored_polygon(kite, sunrise)
	ui.draw_polyline(kite, white, 1.4, true)
	ui.draw_circle(Vector2(p.x, p.y - R - 12.), 9., Color("072131bf"), true, -1., true)
	words("N", p.x, p.y - R - 7., 12, white, 1)


func meters(r):
	var v = roundi(absf(r.speed) * 3.6)
	var sailing = r.sail
	var m = absf(r.speed)
	var helm = r.mode == 1 and not r.orbit
	var bottom = h - 54.
	var x = 40.
	var k = clampf(m / (21. if sailing else 27.77), 0., 1.)
	if simple:
		shade(30., h - 28., 179., 88., .9)
		words(str(v), x, h - 37., 44, white, 0, digits)
		var dx = digits.get_string_size(str(v), HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
		words("KM/H", x + dx + 9., h - 38., 13, green)
		return
	shade(88., h - (110. if sailing else 78.), 349. if sailing else 283., 257. if sailing else 160., .946)
	var mode = (
		("AERIAL" if r.aerial_view else ("RIDER" if r.close_camera else "ORBIT"))
		if r.orbit
		else ["CHASE", "HELM", "AERIAL", "LOW", "SPORT"][r.mode]
	)
	if cn:
		mode = {
			"AERIAL": "航拍", "RIDER": "骑手", "ORBIT": "环绕", "CHASE": "跟拍", "HELM": "第一人称", "LOW": "低机位", "SPORT": "运动"
		}[mode]
	var speed = str(v)
	var tag = "KM/H" if r.speed >= 0. else "REV"
	var size = 68 if helm and not sailing else 79
	var width = digits.get_string_size(speed, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	words(speed, x - 2, bottom - 15., size, white, 0, digits)
	words(tag, x + width + 10., bottom - 17., 15, green)
	words(mode, x + width + 10., bottom - 39., 12, white)
	var throttle = clampf(r.trim, .0, 1.) if sailing else clampf((r.jet_dynamics.rpm - 1250.) / 7070., .0, 1.)
	for i in 24:
		var col = green if i / 24. < throttle else Color("ddf6f278")
		if not sailing and r.jet_dynamics.brake > .16 and i < k * 24:
			col = sunrise
		var pd = Vector2(x + i * 7.59, bottom)
		line(pd, pd + Vector2(2.6, -7.), col, 5.)
	if not sailing:
		return
	var y = bottom - 116.
	var rig = r.sailor
	var angle = absf(rig.heading)
	var ideal = r.sheet_angle(angle)
	var calm = angle < .57
	var close = absf(r.trim - ideal) < .055
	var caption = rig.label()
	if cn:
		caption = {"STBD": "右舷", "PORT": "左舷", "TACK": "迎风换舷", "GYBE": "顺风换舷"}[caption]
	words(caption, x, y, 20, green)
	words("%03d°" % roundi(rad_to_deg(angle)), x + 108., y, 18, white, 0, digits)
	words(l("TRIM", "帆角") + "   %02d%%" % roundi(r.trim * 100), x, y + 24., 14, white)
	words("%.1f m/s" % (r.gust * 11.5), x + 106., y + 24., 14, white)
	if rig.kind:
		grade(Vector2(x, y - 25), 180., rig.phase, green)
	elif r.racing and not simple:
		if calm:
			words(
				(l("Stick", "摇杆") if r.gamepad.active else "A   D") + l("    Bear away", "    转离迎风区"),
				x,
				y - 27.,
				14,
				sunrise
			)
		elif not close:
			var advise = l("W    Sheet in", "W    收帆") if r.trim < ideal else l("S    Ease out", "S    放帆")
			if r.gamepad.active:
				advise = l("RT    Sheet in", "RT    收帆") if r.trim < ideal else l("LT    Ease out", "LT    放帆")
			if r.gamepad.active:
				advise = r.gamepad.layout.prompts(advise)
				if r.gamepad.layout.solo:
					advise = advise.replace("ZR", "SR").replace("ZL", "SL")
			words(advise, x, y - 27., 14, white)
	var marker = Vector2(x + ideal * 180., bottom + 3.)
	var tint = green if close and not calm else Color("ffd086")
	if not rig.kind and not calm:
		path([marker + Vector2(-4., 6.), marker, marker + Vector2(4., 6.)], tint, 2.2)


func ride_notice(r):
	var text = guide.message(self, r.notice)
	if r.gamepad.active:
		match r.notice:
			"Hold Tab to look down      •      Drag to look around":
				text = l("Right stick    Look around", "右摇杆　环顾四周")
			"Tack    /    A or D for manual steering":
				text = l("Tack    /    Left stick to steer", "迎风换舷　左摇杆接管转向")
			"Gybe    /    A or D for manual steering":
				text = l("Gybe    /    Left stick to steer", "顺风换舷　左摇杆接管转向")
			"Obstacle   /   Turn or press Backspace":
				text = l("Obstacle    /    Turn or press ↓", "前方有障碍　转向或按 ↓ 返回航标")
			"Windsurf    W / S   Trim sail   •   A / D   Turn":
				text = l("Windsurf    RT / LT    Trim    •    Left stick    Turn", "帆板　RT / LT 调帆　左摇杆转向")
		if r.notice.begins_with("Windsurf    W / S"):
			text = r.gamepad.layout.prompts(text)
	return text


func hint(r):
	if r.delay <= .0 and (r.racing or r.free):
		return
	var text = ride_notice(r)
	var stand = not r.racing and not r.free
	if stand and (r.delay <= .0 or text.contains("km")):
		if r.gamepad.active:
			text = (
				l(
					"RT LT    Trim       LB    Tack       RB    Gybe       Start    Help",
					"RT LT    调帆       LB    迎风换舷       RB    顺风换舷       Start    帮助"
				)
				if r.sail
				else l(
					"RT    Ride       ↑    Tour       X    Board       Back    Film       Start    Help",
					"RT    驾驶       ↑    自动领航       X    帆板       Back    短片       Start    帮助"
				)
			)
			text = r.gamepad.layout.prompts(text)
		elif r.sail:
			text = l(
				"W S    Trim       Z    Tack       X    Gybe       P    Help",
				"W S    调帆       Z    迎风换舷       X    顺风换舷       P    帮助"
			)
		else:
			text = l(
				"W A S D  /  Drag    Ride       T    Tour       B    Board       Shift P    Film       P    Help",
				"W A S D 或拖动驾驶       T    自动领航       B    帆板       Shift P    短片       P    帮助"
			)
	var opacity = 1. if stand else smoothstep(.0, .24, r.delay)
	var size = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	var above = h - 38.
	if size.x + 42. > w - 472.:
		above = h - 214.
	var box = Rect2((w - size.x) * .5 - 19., above - 24., size.x + 38., 36.)
	tag_box(box, Color(glass, .817 * opacity), 18)
	words(text, w * .5, above, 16, Color(white, opacity), 1)


func draw(r):
	guide.buttons.clear()
	w = ui.size.x
	h = ui.size.y
	if r.club.overlay(self, r):
		return
	if r.paused or r.finished:
		guide.paint(self, r)
		return
	guide.page = 0
	if r.photo:
		return
	if r.close_camera:
		if r.delay > .0:
			hint(r)
		return
	if not simple:
		route_info(r)
		radar(r)
	if not simple or (not r.free and not r.autopilot):
		gate_pointer(r)
	meters(r)
	if not simple or not r.notice.contains("km"):
		hint(r)
	r.pointer_input.draw(self, r)
	shade(w - 142., h + 5., 230., 63., .81)
	words(
		"© OpenStreetMap contributors  ·  ODbL 1.0     /     © Department Customer Service     /     USGS",
		w - 33.,
		h - 15.,
		12,
		Color("ffffffdc"),
		2,
		regular,
		.9
	)
