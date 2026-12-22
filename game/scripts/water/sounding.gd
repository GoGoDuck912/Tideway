extends RefCounted
## Coherent near-water shader on the four inner grid tiles. Never cull a
## boat by its centre. A recorded track can be well over 200 m long.
const RANGE = 14.58
const ALL_TILES = 0b1111
const FULL_SURFACE = -1
var near = ShaderMaterial.new()
var crossing = ShaderMaterial.new()
var channels = []
var coastal = ShaderMaterial.new()
var coastal_active = false
var crossing_mask = 0
var tiles = []
var near_mask = 0
var centres = []
var cache = {}
const DYNAMIC = [
	&"pump_motion",
	&"water_sun",
	&"board_blend",
	&"breeze",
	&"clock",
	&"boat",
	&"heading",
	&"throttle",
	&"ferry",
	&"cruise",
	&"reflection_crop",
	&"reflection_aspect",
	&"wake_transform",
	&"landing",
	&"impact_frame",
	&"lift",
	&"heel",
	&"vessel_count",
	&"vessel_bounds",
	&"vessel_tracks",
	&"vessel_extents",
	&"vessel_shapes",
	&"local_vessel_mask",
	&"passing_launch",
	&"flybridge_power",
	&"flybridge_pose",
	&"traffic",
	&"crossing_mask"
]


func setup(r):
	near.shader = preload("res://shaders/water_inshore.gdshader")
	crossing.shader = preload("res://shaders/water_crossing.gdshader")
	coastal.shader = preload("res://shaders/water_coast.gdshader")
	for piece in r.sea_tiles:
		if piece.name in ["Water2_2", "Water3_2", "Water2_3", "Water3_3"]:
			tiles.append(piece)
			var a = piece.mesh.get_aabb()
			var middle = a.get_center()
			centres.append(Vector2(middle.x, middle.z))
			for k in [a.position, a.end]:
				assert(absf(k.x) < RANGE and absf(k.z) < RANGE)
		else:
			var bounds = piece.mesh.get_aabb()
			if (
				bounds.position.abs().length_squared() <= 375. * 375.
				and bounds.end.abs().length_squared() <= 375. * 375.
			):
				channels.append(piece)
	assert(tiles.size() == 4 and channels.size() == 12)
	bind(r.water)


func bind(material):
	for parameter in material.shader.get_shader_uniform_list():
		if parameter.usage & PROPERTY_USAGE_GROUP:
			continue
		var key = parameter.name
		var v = material.get_shader_parameter(key)
		if v != null:
			cache[key] = v
			near.set_shader_parameter(key, v)
			crossing.set_shader_parameter(key, v)
			coastal.set_shader_parameter(key, v)


# A small rectangle extends only 10.3 metres from its midpoint. If a
# segment can be the closest to any point in that disc, its distance at
# the midpoint is at most 2R above the minimum. Bound its projected
# transverse width and arc *after* that conservative test. An empty
# or degenerate segment always keeps the longer code path.
const TILE_PAD = 10.49


func intersects(mid: Vector2, index: int, shape: Vector4, track: PackedVector4Array):
	var j = index * 12
	if j + 11 >= track.size():
		return true
	var first = Vector2(track[j].x, track[j].y)
	var aft = Vector2(track[j].w, track[j + 1].w)
	if aft.length_squared() < .98:
		return true
	var bow = (mid - first).dot(aft) + shape.x
	var bow_width = 3.68 * shape.y + 3.35 + .392 * shape.x
	if (
		bow > -2.22 - TILE_PAD
		and bow < 3. * shape.x + TILE_PAD
		and absf((mid - first).cross(aft)) < bow_width + TILE_PAD
	):
		return true
	var best = 1.e9
	var possible = 1.e9
	var last = first
	for m in range(j + 1, j + 12):
		var cur = Vector2(track[m].x, track[m].y)
		var line = cur - last
		var dif = mid - last
		var dd = line.length_squared()
		if dd < .024:
			return true
		var t = clampf(dif.dot(line) / dd, 0., 1.)
		var distance = (dif - t * line).length()
		best = minf(best, distance)
		var x = absf(dif.cross(line)) * sqrt(1. / dd)
		var upper = track[m].z
		var width = maxf(9.21 + .408 * upper, 3.492 * shape.y + .494 * maxf(.0, upper - .906 * shape.x) + 8.01)
		if x <= width + TILE_PAD:
			possible = minf(possible, distance)
		last = cur
	return possible <= best + 2. * TILE_PAD


## One bit per central tile touched by a moving wake. Use the full shader
## when the tour, pier traffic or a missing bound makes the shortcut unsafe.
func wake_mask(r) -> int:
	var hazard := 0
	if r.full_water or r.flight or r.ferry_tour or r.film_camera or not r.sea.visible:
		return FULL_SURFACE
	if r.ferry_local:
		return FULL_SURFACE
	var centre = Vector2(r.sea.global_position.x, r.sea.global_position.z)
	if centre.distance_squared_to(Vector2(6345.81, -6319.22)) < 90000.:
		return FULL_SURFACE
	if r.clock >= 7130.:
		return FULL_SURFACE
	var axis = r.water.get_shader_parameter("passing_launch")
	if axis != null and absf(centre.x - axis.x) < 351. and absf(centre.y - axis.y) < 351.:
		return FULL_SURFACE
	var power = r.water.get_shader_parameter("flybridge_power")
	if power != null and power > .0:
		return FULL_SURFACE
	var mask = r.water.get_shader_parameter("local_vessel_mask")
	if mask == null or mask == 0:
		return hazard
	var boxes = r.water.get_shader_parameter("vessel_bounds")
	var n = r.water.get_shader_parameter("vessel_count")
	if n == null or boxes == null:
		return FULL_SURFACE
	for i in mini(boxes.size(), n):
		var b: Vector4 = boxes[i]
		if (
			centre.x + RANGE >= b.x
			and centre.x - RANGE <= b.z
			and centre.y + RANGE >= b.y
			and centre.y - RANGE <= b.w
		):
			var hulls = r.water.get_shader_parameter("vessel_extents")
			var trail = r.water.get_shader_parameter("vessel_tracks")
			if hulls == null or trail == null or i >= hulls.size():
				return FULL_SURFACE
			for tile in 4:
				if hazard & (1 << tile):
					continue
				var point: Vector2 = centre + centres[tile]
				if point.x + 7.36 < b.x or point.x - 7.36 > b.z or point.y + 7.36 < b.y or point.y - 7.36 > b.w:
					continue
				if intersects(point, i, hulls[i], trail):
					hazard |= 1 << tile
			if hazard == ALL_TILES:
				return ALL_TILES
	return hazard


func sync(r):
	if tiles.is_empty():
		return
	var mask := wake_mask(r)
	var traffic := maxi(0, mask)
	var quiet := (ALL_TILES ^ mask) if mask != FULL_SURFACE else 0
	# Maximum ground radius of the next twelve tiles is under 375 m.
	# Never elide cove-only shading on a shared edge with Manly or its launch.
	var field := mask != FULL_SURFACE
	if field:
		var mid = Vector2(r.sea.global_position.x, r.sea.global_position.z)
		field = mid.distance_squared_to(Vector2(6345.81, -6319.22)) > 652. * 652.
		var axis = r.water.get_shader_parameter("passing_launch")
		if axis != null and absf(mid.x - axis.x) < 714. and absf(mid.y - axis.y) < 714.:
			field = false
	if coastal_active != field:
		coastal_active = field
		for piece in channels:
			piece.material_override = coastal if field else r.water
	if quiet != near_mask or traffic != crossing_mask:
		for k in 4:
			if ((quiet ^ near_mask) | (traffic ^ crossing_mask)) & (1 << k):
				tiles[k].material_override = (
					near if quiet & (1 << k) else (crossing if traffic & (1 << k) else r.water)
				)
		near_mask = quiet
		crossing_mask = traffic
	if not near_mask and not crossing_mask:
		return
	for k in DYNAMIC:
		var x = r.water.get_shader_parameter(k)
		if x == null:
			continue
		if near_mask:
			near.set_shader_parameter(k, x)
		if crossing_mask:
			crossing.set_shader_parameter(k, x)
		if coastal_active:
			coastal.set_shader_parameter(k, x)
