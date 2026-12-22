extends MeshInstance3D
## A cruise ship lies at the Overseas Passenger Terminal in normal
## play. The harbour tour keeps its own animated fleet (quayfleet), so this
## copy steps aside whenever that fleet or a film tour is on screen.
var fleet: Node3D
var root
var fitted = false


func _process(_dt):
	var want = (
		fleet != null and not fleet.visible and not root.ferry_tour and not root.film_camera and not root.flight
	)
	if visible != want:
		visible = want
	if not fitted and root.liner_material != null and root.marine_traffic.services.paths.size() > 4:
		fitted = true
		livery()
		stand_in()
		clear_lane()


## The shared hull material turns pale (lavender under the plate tint) late
## in the tour. This berth copy keeps the dark navy hull the shader already
## has: it follows scene light and carries no constant glow.
func livery():
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i) == root.liner_material:
			var paint = root.liner_material.duplicate()
			paint.set_shader_parameter("is_naval", true)
			paint.set_shader_parameter("is_berthed", true)
			set_surface_override_material(i, paint)


## The free-traffic river ferry (service 4) was routed for an empty berth:
## one leg ran down the ship's centreline, the other 6 m off the plating.
## Push both legs east into open water, fading out past bow and stern.
func clear_lane():
	var services = root.marine_traffic.services
	if str(services.manifest[4].name) != "OLIVE COTTON":
		return
	var track: PackedVector4Array = services.paths[4]
	var n = track.size()
	var c = cos(1.3908)
	var s = sin(1.3908)
	var o = Vector2(-422.3, 76.5)
	for j in n:
		var d = Vector2(track[j].x, track[j].y) - o
		var along = d.x * c - d.y * s
		var off = d.x * s + d.y * c
		var w = 1. - smoothstep(165., 250., absf(along))
		var push = w * (34. - 12. * smoothstep(5., 25., off)) * smoothstep(-40., -8., off)
		var q = track[j]
		q.x += s * push
		q.y += c * push
		track[j] = q
	# Keep the timetable: every knot keeps its share of the lap, so the detour's
	# extra metres are spread over the whole loop instead of a local sprint.
	var before: PackedFloat32Array = services.lengths[4]
	var pushed = PackedFloat32Array([0.])
	var total = 0.
	for j in n:
		var a0 = track[j]
		var b0 = track[(j + 1) % n]
		total += Vector2(b0.x - a0.x, b0.y - a0.y).length()
		pushed.append(total)
	var even = track.duplicate()
	var k = 0
	var length_ratio = total / maxf(before[n], .001)
	for j in n:
		var want = before[j] * length_ratio
		while k < n - 1 and pushed[k + 1] < want:
			k += 1
		var a1 = track[k]
		var b1 = track[(k + 1) % n]
		var f = clampf((want - pushed[k]) / maxf(pushed[k + 1] - pushed[k], .0001), 0., 1.)
		var q1 = even[j]
		q1.x = lerpf(a1.x, b1.x, f)
		q1.y = lerpf(a1.y, b1.y, f)
		even[j] = q1
	track = even
	var running = PackedFloat32Array([0.])
	var distance = 0.
	for j in n:
		var a = track[j]
		var b = track[(j + 1) % n]
		var seg = Vector2(b.x - a.x, b.y - a.y)
		distance += seg.length()
		running.append(distance)
		if seg.length() > .001:
			var head = atan2(seg.x, seg.y)
			a.z = head + TAU * roundf((a.z - head) / TAU)
			track[j] = a
	services.paths[4] = track
	# Same lap time over a slightly longer lap: the declared service speed follows.
	services.manifest[4].speed = float(services.manifest[4].speed) * length_ratio * 1.002
	services.lengths[4] = running


## The 45k-triangle ship with the long dock shader was drawn three times a
## frame (view, water mirror, sun shadow). A lofted stand-in of about 600
## triangles, built once from the ship's own triangles and set just inside
## the plating, now takes the mirror and the shadow pass; the real ship moves
## to layer 2, which the mirror camera never draws, and casts no shadow.
func stand_in():
	var box = mesh.get_aabb()
	var cols = 40
	var step = 5.
	var rows = int(ceil((box.end.y - .2) / step)) + 1
	var z0 = box.position.z
	var dz = box.size.z / cols
	var half = PackedFloat32Array()
	half.resize((cols + 1) * rows)
	for i in mesh.get_surface_count():
		var a = mesh.surface_get_arrays(i)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, ix.size(), 3):
			var p = vs[ix[t]]
			var q = vs[ix[t + 1]]
			var r = vs[ix[t + 2]]
			var w = minf(minf(absf(p.x), absf(q.x)), absf(r.x))
			var c0 = int(ceil((minf(minf(p.z, q.z), r.z) - z0) / dz))
			var c1 = int(floor((maxf(maxf(p.z, q.z), r.z) - z0) / dz))
			var r0 = maxi(0, int(ceil(minf(minf(p.y, q.y), r.y) / step)))
			var r1 = mini(rows - 1, int(floor(maxf(maxf(p.y, q.y), r.y) / step)))
			for c in range(maxi(0, c0), mini(cols, c1) + 1):
				for k in range(r0, r1 + 1):
					if w > half[c * rows + k]:
						half[c * rows + k] = w
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads = []
	for c in cols:
		for k in rows - 1:
			var lo = minf(half[c * rows + k], half[(c + 1) * rows + k]) * .95 - .5
			var up = minf(half[c * rows + k + 1], half[(c + 1) * rows + k + 1]) * .95 - .5
			if lo <= .2:
				continue
			var za = z0 + c * dz + .4
			var zb = z0 + (c + 1) * dz - .4
			var ya = k * step
			quads.append(
				[Vector3(-lo, ya, za), Vector3(lo, ya, za), Vector3(lo, ya, zb), Vector3(-lo, ya, zb), Vector3.UP]
			)
			if up <= .2:
				continue
			var yb = (k + 1) * step
			var w = minf(lo, up)
			for side in [-1., 1.]:
				quads.append(
					[
						Vector3(side * w, ya, za),
						Vector3(side * w, ya, zb),
						Vector3(side * w, yb, zb),
						Vector3(side * w, yb, za),
						Vector3(side, 0, 0)
					]
				)
			for end in [[c - 1, za, -1.], [c + 1, zb, 1.]]:
				var open = end[0] < 0 or end[0] >= cols
				if not open:
					var j = int(end[0])
					open = (
						(
							(
								minf(
									minf(half[j * rows + k], half[(j + 1) * rows + k]),
									minf(half[j * rows + k + 1], half[(j + 1) * rows + k + 1])
								)
								* .95
							)
							- .5
						)
						< w - .6
					)
				if open:
					quads.append(
						[
							Vector3(-w, ya, end[1]),
							Vector3(w, ya, end[1]),
							Vector3(w, yb, end[1]),
							Vector3(-w, yb, end[1]),
							Vector3(0, 0, end[2])
						]
					)
	for q in quads:
		for v in [0, 1, 2, 0, 2, 3]:
			st.set_normal(q[4])
			st.add_vertex(q[v])
	var proxy = MeshInstance3D.new()
	proxy.name = "Proxy014"
	proxy.mesh = st.commit()
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/liner_reflection.gdshader")
	proxy.material_override = mat
	proxy.layers = 1
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(proxy)
	layers = 2
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
