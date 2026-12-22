extends RefCounted
const BEARING = .11434
const P0 = Vector2(-394.942, 402.19)
var cars = []
var quay
var ships = []
var obstacles = []
var road = preload("res://scripts/harbour/waratah.gd").new()
var vehicles = []


func site(x, y, z):
	var p = P0 + Vector2(x, z).rotated(BEARING)
	return Vector3(p.x, y, p.y)


func install(r):
	if quay != null:
		return
	quay = Node3D.new()
	quay.name = "SydneyCove"
	r.add_child(quay)
	cars = r.waratah_train.carriages(quay, 8, true)
	road.load_cars(r.asset_path, r.harbour_sky, "traffic405.bin")
	var roll = RandomNumberGenerator.new()
	roll.seed = 23074
	for lane in range(4):
		var east = lane < 2
		var laneSpeed = [13.7, 15.37, 14.634, 12.65][lane]
		var count = [13, 9, 11, 16][lane]
		for i in range(count):
			var car = MeshInstance3D.new()
			car.mesh = road.types[roll.randi_range(0, 5)]
			car.layers = 1
			car.visibility_range_end = 1280.
			car.visibility_range_end_margin = 148.
			car.rotation.y = -BEARING + (0. if east else PI)
			var stretch = roll.randf_range(.933, 1.078)
			car.scale = Vector3(stretch, 1., stretch)
			quay.add_child(car)
			vehicles.append(
				[
					car,
					455. * (i + roll.randf_range(-.24, .24)) / count,
					laneSpeed * (1. if east else -1.),
					[99.86, 103.34, 110.926, 114.321][lane]
				]
			)
	var ship = r.film_traffic.loader
	# At the wharf, leave at least one clear berth for an approaching player.
	for row in [
		["River", -60.232, 19.421, 4.22, 13.246, .029, "B A R A N G A R O O"],
		["Friend100", -15.362, 22.13, 5.07, 12.928, .023, "BORROWDALE"],
		["Heads", 27.93, 36.68, 6.82, 35.23, .007, "FRESHWATER"],
		["Fair101", 73.991, 31.11, 5.581, 19.441, -.021, "FAIRLIGHT"]
	]:
		var item
		if row[0] == "Heads":
			item = r.film_traffic.visual(
				r, {"name": row[6], "scale": 1., "model": "heads426.bin", "type": "landing", "heel": .0}
			)
			item.reparent(quay, false)
		elif row[0] == "River":
			item = Node3D.new()
			quay.add_child(item)
			ship.install(item, r.asset_path, r.load_texture, ["river347.bin", "river429.bin"])
			r.city_berths.paint_name(r, item, Vector3(0., 1.974, -13.088), PI, row[6], .00528, Color("1a2228"))
		else:
			item = r.gear_piece(quay, row[0], "Quay" + row[0])
			item.layers = 1
			item.visibility_range_end = 1590.
			if row[0] == "Friend100":
				for hull_side in [-1., 1.]:
					r.attach_sign(
						item, row[6], Vector3(hull_side * 4.923, 2.027, 9.11), .00973, hull_side * PI * .5
					)
				r.city_berths.paint_name(r, item, Vector3(0., 1.944, -12.828), PI, row[6], .0068, Color("eee9d8"))
				r.city_berths.paint_name(
					r, item, Vector3(0., 1.58, -12.828), PI, "S Y D N E Y", .0044, Color("eee9d8")
				)
			if row[0] == "Fair101":
				r.city_berths.paint_name(r, item, Vector3(0., 8.509, 9.539), 0., row[6], .0058, Color("243d67"))
		item.position = site(row[1], 0., row[2])
		item.rotation.y = -BEARING - row[5] + (PI if row[0] == "Fair101" else 0.)
		ships.append(item)
		obstacles.append([Vector2(item.position.x, item.position.z), item.rotation.y, Vector2(row[3], row[4])])
	# The short-berth day boat lies west of the rock ledge at Wharf 1.
	var jetty = Vector3(-249.32, 0., 364.14)
	var waterbus = Node3D.new()
	quay.add_child(waterbus)
	waterbus.position = jetty + Vector3(-10.64, 0., -.817)
	waterbus.rotation.y = -.074
	waterbus.scale = Vector3(.963, .98, .954)
	ship.install(waterbus, r.asset_path, r.load_texture, ["river347.bin", "river429.bin"])
	r.city_berths.paint_name(
		r, waterbus, Vector3(0., 1.974, -13.088), PI, "B E N N E L O N G", .00536, Color("18232a")
	)
	ships.append(waterbus)
	obstacles.append([Vector2(waterbus.position.x, waterbus.position.z), -.074, Vector2(4.38, 12.84)])
	obstacles.append([Vector2(jetty.x, jetty.z), -.074, Vector2(6.17, 14.938)])


# Sub-metre berth geometry from the actual five pier axes. The coarse 4m
# land mask is retained everywhere else, including beyond the viaduct.
const PIERS = [
	[-90.965, -94.032, 17.892],
	[-45.381, -47.328, 17.67],
	[.141, -1.296, 17.206],
	[47.501, 47.103, 19.068],
	[95.854, 99.884, 18.431]
]


func water(p):
	var local = (p - P0).rotated(-BEARING)
	if local.x < -100. or local.x > 100. or local.y < -6.1 or local.y > 80.:
		return -1
	if local.y > 77.35:
		return 0
	for m in PIERS:
		var delta = (local - Vector2(m[0], 0.)).rotated(-atan2(m[0] - m[1], 79.4))
		if absf(delta.x) < .5 * m[2] + 1.76 and delta.y > -4.49:
			return 0
	return 1


func blocked(p):
	if quay == null or not quay.visible or p.y < 341. or p.y > 500. or p.x < -490. or p.x > -233.:
		return false
	for j in obstacles.size():
		if j < ships.size() and not ships[j].visible:
			continue
		var b = obstacles[j]
		var d = (p - b[0]).rotated(b[1]).abs()
		if d.x < b[2].x + .799 and d.y < b[2].y + .834:
			return true
	return false


func advance(r, t):
	if quay == null:
		return
	# The archival tour has its own fixed passenger camera and ferry itinerary.
	quay.visible = not r.quayfleet.visible and not r.quay_traffic
	if not quay.visible:
		return
	road.advance(t, r.dusk)
	for car in vehicles:
		var xpos = fposmod(t * car[2] + car[1], 455.) - 296.6
		car[0].position = site(xpos, 21.444, car[3])
	var time = fposmod(t + 3.6, 68.)
	var d = absf(time - 34.) - 7.73
	var offset = (
		signf(34. - time)
		* (.5 * minf(maxf(d, 0.), 11.) * minf(maxf(d, 0.), 11.) * 1.318 + 14.498 * maxf(d - 11., 0.))
	)
	for j in cars.size():
		var u = -26.51 + (j - 3.5) * 20.37 + offset
		var car = cars[j]
		car.visible = u > -171.31 and u < 151.
		car.position = site(u, 10.539, 103.401)
		car.rotation.y = PI * .5 - BEARING
	for j in ships.size():
		var phase = 2.174 * j + 1.438 * t
		ships[j].position.y = .047 * sin(phase) + .019 * cos(.718 * t - 1.71 * j)
		ships[j].rotation.x = .0032 * cos(phase * .727)
		ships[j].rotation.z = .0075 * sin(phase + .59)
