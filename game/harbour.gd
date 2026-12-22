extends Node3D
## World, rider simulation and the main camera. The playable scene inherits
## these systems so a film shot can hand control back without a reload.

#region World resources and wake history

var west_atlas
var harbour_sky
var air_light = ImageTexture.new()
var skins = []
var tree_groves = preload("res://scripts/harbour/groves.gd").new()
var tidal_inlets = preload("res://scripts/harbour/inlet.gd").new()
var skies = []
var wake_path = PackedVector4Array()
var records = []
const TourPath = preload("res://scripts/scene/tour_path.gd")
const ProfileStore = preload("res://scripts/events/profile_store.gd")
const Files = preload("res://assets.gd")
var textures = preload("res://scripts/scene/textures.gd").new()


func asset_path(file: String) -> String:
	return Files.path(file)


func load_texture(file: String) -> Texture2D:
	return textures.load_texture(file)


func load_map_texture(file, w, h, format):
	var bytes: PackedByteArray
	match file:
		"cockle.bin":
			bytes = south_map
		"marina.bin":
			bytes = marina_map
		"depth.bin":
			bytes = depth_map
		_:
			bytes = FileAccess.get_file_as_bytes(asset_path(file))
	var img = Image.create_from_data(w, h, false, format, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


var foam_samples = PackedFloat32Array()
var wake_origins = PackedVector4Array()
var wake_drive = PackedVector2Array()
var wake_response = PackedVector4Array()
const MAX_WAKE_POINTS = 72
const WAKE_LIFETIME = 7.75
var trail_texture
var trail_reset = false
var foam_field = preload("res://scripts/water/foam_trail.gd").new()


# Immutable samples are shared with the saved flight state. The live bow is
# separate. Culling the least informative knot keeps curved and airborne
# sections intact over a much longer interval than a fixed two metre stride.
func trim_wake():
	var cheapest = INF
	var discard = MAX_WAKE_POINTS - 2
	for j in range(5, MAX_WAKE_POINTS - 1):
		var a: Vector4 = records[j - 1][0]
		var b: Vector4 = records[j][0]
		var c: Vector4 = records[j + 1][0]
		if clock - b.w > WAKE_LIFETIME + .16:
			discard = j + 1
			break
		var duration = maxf(.001, a.w - c.w)
		var guess = a.lerp(c, (a.w - b.w) / duration)
		var error = Vector2(b.x - guess.x, b.y - guess.y).length_squared()
		var span = (Vector2(c.x - a.x, c.y - a.y).length() + duration * 2.5) / (1.06 + 1.74 * maxf(0., clock - b.w))
		var cost = (
			span + error * 1.55 + absf(b.z - guess.z) * 5.8 + absf(records[j - 1][1] - records[j + 1][1]) * .53
		)
		var load0: Vector4 = records[j - 1][2]
		var load1: Vector4 = records[j + 1][2]
		var loadmid: Vector4 = records[j][2]
		cost += minf(3.8, absf(load0.y + load1.y - 2. * loadmid.y) * 1.83 + absf(load0.x - load1.x) * .062)
		var m: Vector4 = records[j][4]
		var adjacent: Vector4 = records[j - 1][4] + records[j + 1][4]
		cost += minf(1.49, absf(2. * m.x - adjacent.x) * .46 + absf(2. * m.y - adjacent.y) * .56)
		if cost < cheapest:
			cheapest = cost
			discard = j
	records.remove_at(discard)


func record_wake():
	var wake_power = clampf(speed / (10. if sail else 15.), 0., 1.)
	var strength = wake_power * (.54 if sail else 1.) * (1. - smoothstep(.03, .15, fly))
	var v = Vector4(pos.x, pos.y, strength, clock)
	var steer = clampf(bank * (3.61 if sail else 2.04) + .164 * hull_roll, -1., 1.)
	var source = Vector4(
		absf(speed), clampf(splash / .282, .0, 1.23), spray_system.last_load.y, spray_system.last_load.z
	)
	var jet_state = Vector2.ZERO if sail else jet_dynamics.pump_state()
	var motion = preload("res://scripts/rider/chine.gd").wake_impulse(v, absf(speed), yaw, records, sail)
	trail_reset = records.is_empty()
	if not trail_reset:
		var prev: Vector4 = records[0][0]
		var span = pos.distance_to(Vector2(prev.x, prev.y))
		trail_reset = span > 8. or clock < prev.w - .002 or clock - prev.w > WAKE_LIFETIME + .34
		if (
			not trail_reset
			and (
				(span >= (.61 if sail else 1.03))
				or (
					span > .11
					and (
						absf(strength - prev.z) > .188
						or absf(records[0][2].y - source.y) > .247
						or absf(records[0][3].x - jet_state.x) > .141
						or clock - prev.w > .179
					)
				)
				or (strength < .01 and prev.z > .01)
			)
		):
			records.push_front([v, steer, source, jet_state, motion])
			if records.size() >= MAX_WAKE_POINTS:
				trim_wake()
	if trail_reset:
		motion = Vector4.ZERO
		records = [[v, steer, source, jet_state, motion]]
		wake_path.resize(MAX_WAKE_POINTS)
		foam_samples.resize(MAX_WAKE_POINTS)
		wake_origins.resize(MAX_WAKE_POINTS)
		wake_drive.resize(MAX_WAKE_POINTS)
		wake_response.resize(MAX_WAKE_POINTS)
	# Braking freezes the emission time. Water already disturbed continues
	# to decay in world space even as the rider stops or leaves the surface.
	wake_path[0] = v if speed > .13 else records[0][0]
	foam_samples[0] = steer
	wake_origins[0] = source
	wake_drive[0] = jet_state
	wake_response[0] = motion if speed > .13 else records[0][4]
	var live = false
	for k in MAX_WAKE_POINTS - 1:
		var index = k + 1
		if k < records.size():
			wake_path[index] = records[k][0]
			foam_samples[index] = records[k][1]
			wake_origins[index] = records[k][2]
			wake_drive[index] = records[k][3]
			wake_response[index] = records[k][4]
		else:
			break
		if wake_path[index].z > .002 and clock - wake_path[index].w < WAKE_LIFETIME:
			live = true
	foam_field.update_foam(
		water,
		wake_path,
		foam_samples,
		clock,
		live and not flight and not ferry_tour,
		sail,
		wake_origins,
		wake_drive,
		wake_response,
		records.size() + 1
	)


#endregion

#region Simulation state

var shore: PackedByteArray
var mooring_field = preload("res://scripts/harbour/moorings.gd").new()
var cam = Camera3D.new()
var reflected = Camera3D.new()
var mirror = SubViewport.new()
var reflection_filter = SubViewport.new()
var reflection_rect = ColorRect.new()


func create_reflection_filter():
	# The source is a child. Godot renders it before its filtered parent,
	# which in turn completes before the main view. All buffers stay on GPU.
	reflection_filter.size = Vector2i(280, 174)
	reflection_filter.disable_3d = true
	reflection_filter.use_hdr_2d = true
	reflection_filter.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	reflection_filter.handle_input_locally = false
	add_child(reflection_filter)
	reflection_filter.add_child(mirror)
	var mirror_filter = ShaderMaterial.new()
	mirror_filter.shader = preload("res://shaders/cone.gdshader")
	mirror_filter.set_shader_parameter("reflection", mirror.get_texture())
	reflection_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reflection_rect.material = mirror_filter
	reflection_filter.add_child(reflection_rect)
	reflection_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


var sun = DirectionalLight3D.new()
var env = Environment.new()
var sea = MeshInstance3D.new()
var water = ShaderMaterial.new()
var depth_layers = preload("res://scripts/water/sounding.gd").new()
var full_water = false
const PLAY_WATER = preload("res://shaders/sea_speed.gdshader")
const CINEMA_WATER = preload("res://shaders/sea.gdshader")


func set_water_quality(cinema: bool):
	if cinema == full_water:
		return
	# Both shaders share the same uniform interface. Keep the temporal arrays,
	# foam history, mirror and weather together across live changes of mode.
	var inputs = depth_layers.cache.duplicate()
	for param in water.shader.get_shader_uniform_list():
		if param.usage & PROPERTY_USAGE_GROUP:
			continue
		var value = water.get_shader_parameter(param.name)
		if value != null:
			inputs[param.name] = value
	full_water = cinema
	water.shader = CINEMA_WATER if full_water else PLAY_WATER
	for key in inputs:
		water.set_shader_parameter(key, inputs[key])
	if not cinema:
		depth_layers.bind(water)
	depth_layers.sync(self)


var wave_field = preload("res://scripts/water/ocean.gd").new()
var jet = Node3D.new()
var boat = Node3D.new()
var clock = 0.0
var speed = 0.0
var yaw = 0.0
var bank = 0.0
var pos = Vector2.ZERO
# A single sub-exposure can move the vessel only a few hundredths of
# a millimetre. Return positional round-off to the next integration step.
var position_error = Vector2.ZERO
var compensate_position = false
var ferry = Vector2.ZERO
var fh = Vector2.ZERO
var route: Array[Vector2] = []
var gate = 1
var elapsed = 0.0
var racing = false
var finished = false
var free = false
var paused = false
var mode = 0
var wind = 1.0
var dusk = false
var ui = Control.new()
var maptex: ImageTexture
## The owning scene can supply a different directory before entering the tree.
var save_root: String = "user://"


func read_time(file_name: String) -> float:
	var path = save_root.path_join(file_name)
	if not FileAccess.file_exists(path):
		return 0.0
	var f = FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 48:
		return 0.0
	var text := f.get_as_text().strip_edges()
	if not text.is_valid_float():
		return 0.0
	var seconds := text.to_float()
	return seconds if is_finite(seconds) and seconds > 0.0 else 0.0


func write_time(file_name: String, seconds: float) -> void:
	if save_root.is_empty() or not is_finite(seconds) or seconds <= 0.0:
		return
	if not ProfileStore.write(save_root.path_join(file_name), str(seconds).to_utf8_buffer()):
		push_warning("Tideway could not save your best time.")


var buoys = Node3D.new()
var notice = ""
var delay = 0.
var south_map = FileAccess.get_file_as_bytes(preload("res://assets.gd").path("cockle.bin"))
var marina_map = FileAccess.get_file_as_bytes(preload("res://assets.gd").path("marina.bin"))
var depth_map = FileAccess.get_file_as_bytes(asset_path("depth.bin"))
var spray_fan = preload("res://scripts/water/peel.gd").new()
var spray_system = preload("res://scripts/water/spray.gd").new()
var audio = AudioStreamPlayer.new()
var custom = SystemFont.new()
var photo = false
var best = 0.
var autopilot = false
var count = 0
var sail = false
var board = Node3D.new()
var mast = Node3D.new()
var trim = .72
var gust = 0.
var winddir = Vector2(-.93, .368)
var windforce = 0.
var drift = Vector2.ZERO
var course_ok = true
var split_times = preload("res://scripts/events/splits.gd").new()
var splash = 0.
var tack = 0.
var tack_clock = -1.
var sailor = preload("res://scripts/rider/sailing.gd").new()
var landing = Vector4(0., 0., -10., 0.)
var splash_entry = Vector4(.0, -1., .0, .0)
var altitude = 0.
var compression = 0.
var spring_velocity = 0.
var hull_pitch = 0.
var hull_roll = 0.
var fly = 0.
var vy = 0.
var sky_lighting = preload("res://scripts/scene/baylight.gd").new()
var shore_plants = preload("res://scripts/harbour/botany.gd").new()
var seagulls = preload("res://scripts/scene/silver.gd").new()
var city_berths = preload("res://scripts/harbour/berths.gd").new()
var waterfront = preload("res://scripts/harbour/waterfront.gd").new()
var last_wave = 0.
var exiting = false
var loading_screen = preload("res://scripts/ui/depart.gd").new()

#endregion

#region Load the harbour


func _ready():
	get_tree().auto_accept_quit = false
	textures.begin()
	loading_screen.open(self)
	DisplayServer.window_set_title("Tideway  ·  Sydney Harbour")
	custom.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue", "Arial"])
	custom.font_weight = 650
	shore = FileAccess.get_file_as_bytes(asset_path("shore.bin"))
	mooring_field.load_banks(asset_path("substructure.bin"))
	maptex = load_texture("chart441.png")
	for a in JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("course.json"))):
		route.append(Vector2(a[0], a[1]))
	best = read_time("best.txt")
	load_detail_tables()
	waterfront.open(asset_path)
	west_atlas = load_texture("west156.jpg")
	loading_screen.show(2)
	load_city()
	loading_screen.show(3)
	waterfront.install(self, asset_path, load_texture)
	shore_plants.install(self)
	preload("res://scripts/harbour/distance.gd").new().install(self, asset_path, west_atlas)
	build_rooftops()
	preload("res://scripts/harbour/terraces.gd").new().install(self, asset_path)
	tree_groves.install(self, asset_path)
	harbour_sky = load_texture("witsand_private_harbor_4k.hdr")
	var western_shore = preload("res://scripts/harbour/foreshore.gd").new()
	for k in [23, 24]:
		var shore_surface = ShaderMaterial.new()
		shore_surface.shader = load("res://shaders/pavilion.gdshader")
		shore_surface.set_shader_parameter("pile", k == 24)
		shore_surface.set_shader_parameter("marine", harbour_sky)
		shore_surface.set_shader_parameter("salt", load_texture("sandstone_blocks_04_diff_1k.jpg"))
		western_shore.library[k] = shore_surface
		skins.append(shore_surface)
	western_shore.install(self, asset_path, load_texture)
	preload("res://scripts/harbour/reef.gd").new().install(self, asset_path, load_texture)
	tidal_inlets.install(self)
	loading_screen.show(4)
	atmosphere()
	add_child(cam)
	cam.far = 18100
	cam.near = .09
	cam.current = true
	mirror.size = Vector2i(832, 520)
	mirror.mesh_lod_threshold = 2.0
	mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mirror.use_hdr_2d = true
	create_reflection_filter()
	mirror.add_child(reflected)
	reflected.cull_mask = 1
	reflected.far = 9700
	reflected.near = .2
	reflected.current = true
	var plane = PlaneMesh.new()
	plane.size = Vector2(420, 420)
	plane.subdivide_depth = 317
	plane.subdivide_width = 317
	var arr = plane.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in vs.size():
		var v = vs[i]
		var fac = max(abs(v.x), abs(v.z)) / 210.
		vs[i] = v * (.135 + .64 * fac * fac + 79. * pow(fac, 10))
	arr[Mesh.ARRAY_VERTEX] = vs
	build_water_tile(vs, arr[Mesh.ARRAY_INDEX])
	water.shader = PLAY_WATER
	water.set_shader_parameter("waves", load_map_texture("ripples.bin", 768, 768, Image.FORMAT_RGBA8))
	water.set_shader_parameter("marina_shelter", load_texture("lee359.png"))
	water.set_shader_parameter("south_map", load_map_texture("cockle.bin", 1680, 2720, Image.FORMAT_L8))
	water.set_shader_parameter("pier_map", load_map_texture("marina.bin", 960, 1080, Image.FORMAT_L8))
	water.set_shader_parameter("quay_map", mooring_field.wet_edge(asset_path("ripline.bin")))
	water.set_shader_parameter("distancefield", load_map_texture("depth.bin", 6529, 3138, Image.FORMAT_L8))
	water.set_shader_parameter("mirror", mirror.get_texture())
	water.set_shader_parameter("blurred_mirror", reflection_filter.get_texture())
	wave_field.install(water, asset_path)
	add_child(foam_field)
	foam_field.install(water, water.get_shader_parameter("turbulence_map"))
	water.set_shader_parameter("shoreline_cover", load_texture("lid143.png"))
	water.set_shader_parameter("lagoon_map", load_texture("lagoon140.png"))
	water.set_shader_parameter("seabed_map", load_texture("seabed.png"))
	water.set_shader_parameter("rock_profile", load_texture("tide508.png"))
	water.set_shader_parameter("shallows_map", load_texture("shallows.png"))
	trail_texture = load_map_texture("seafoam135.bin", 2048, 2048, Image.FORMAT_RGBA8)
	water.set_shader_parameter("foam_noise", trail_texture)
	sea.material_override = water
	sea.layers = 2
	sea.cast_shadow = 0
	add_child(sea)
	get_viewport().size_changed.connect(resize_reflections)
	resize_reflections()
	add_child(jet)
	add_child(boat)
	add_child(buoys)
	loading_screen.show(5)
	craft()
	loading_screen.show(6)
	anchorage()
	harbour_bridge.install(self, asset_path, load_texture)
	install_train()
	launch()
	update_commuter_shadows()
	rig()
	mount_reflector(jet)
	mount_reflector(board)
	waterfront.coast.cameras(self)
	loading_screen.show(7)
	var canvas = CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(ui)
	add_child(tour_audio)
	canvas.add_child(tour_overlay)
	tour_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tour_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tour_overlay.draw.connect(draw_tour_overlay)
	tour_overlay.hide()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	depth_layers.setup(self)
	render_settings.install(self)
	lens_effects.install(self)
	instruments.install(self)
	ui.draw.connect(hud)
	reset()
	add_child(audio)
	sound()
	loading_screen.show(8)
	if loading_screen.active:
		var prev = sail
		var old_camera_mode = mode
		mode = 0
		sail = true
		view()
		jet.show()
		for pass_index in 2:
			RenderingServer.force_draw(false, 1. / 60.)
		sail = prev
		mode = old_camera_mode
		view()


func finish_loading():
	textures.finish()
	if loading_screen.active and club.enabled:
		# Submit the actual title view after all piers, moorings and menu
		# materials are installed, keeping the boot image up until it is drawn.
		club.stage(self, .0)
		view()
		for i in 2:
			RenderingServer.force_draw(false, 1. / 60.)
	loading_screen.done()


#endregion

#region City and coastline

var charters = []
var docks = []
var surfaces = {}
var detail_tables = {}
var detail_index = 0


func load_detail_tables():
	var source = FileAccess.open(asset_path("detail102.bin"), FileAccess.READ)
	while source.get_position() < source.get_length():
		var name_length = source.get_32()
		var vertices = source.get_32()
		var faces = source.get_32()
		var levels = source.get_32()
		var key = source.get_buffer(name_length).get_string_from_ascii()
		var detail = {}
		for level in levels:
			var distance = source.get_float()
			var indices = source.get_32()
			detail[distance * .42] = source.get_buffer(indices * 4).to_int32_array()
		detail_tables[key] = [vertices, faces, detail]


func detail_levels(key, arrays):
	if not detail_tables.has(key):
		return {}
	var record = detail_tables[key]
	detail_tables.erase(key)
	if arrays[Mesh.ARRAY_VERTEX].size() != record[0] or arrays[Mesh.ARRAY_INDEX].size() != record[1]:
		push_error("Detail mismatch " + key)
		return {}
	return record[2]


var brick_texture
var roof_texture
var cover_texture
var shaded_materials = []
var last_sunlight = Vector4.ZERO


func set_soft_light(material):
	if material.shader.resource_path != "res://shaders/bank.gdshader":
		material.set_shader_parameter("brick_map", brick_texture)
		material.set_shader_parameter("roof_map", roof_texture)
	material.set_shader_parameter("skyline_texture", cover_texture)
	shaded_materials.append(material)


func update_sunlight():
	if not sun.is_inside_tree():
		return
	var light = sun.global_basis.z
	var v = Vector4(light.x - light.z, -light.x - light.z, light.z - light.x, light.z + light.x)
	v = v.max(Vector4.ZERO)
	v *= smoothstep(.05, .605, light.y) / maxf(.001, v.dot(Vector4.ONE))
	if not last_sunlight.is_equal_approx(v):
		last_sunlight = v
		for m in shaded_materials:
			m.set_shader_parameter("skyline_lighting", v)


func load_city():
	brick_texture = load_texture("red_brick_03_diff_2k.jpg")
	roof_texture = load_texture("roof_tiles_diff_2k.jpg")
	cover_texture = load_texture("screen207.png")
	var porcelain_faces = FileAccess.open(asset_path("porcelain172.bin"), FileAccess.READ)
	var city_envelope = preload("res://scripts/harbour/envelope.gd").new()
	city_envelope.install(asset_path)
	load_corridor_cuts()
	for row in JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("charters.json"))):
		docks.append([Vector2(row[0], row[1]), Vector2(row[3] * .5 + .43, row[2] * .5 + .72), row[4]])
	var f = FileAccess.open(asset_path("city.bin"), FileAccess.READ)
	var day = FileAccess.open(asset_path("daylight.bin"), FileAccess.READ)
	while f.get_position() < f.get_length():
		var title = f.get_buffer(16).get_string_from_ascii()
		if title in ["Headlands87", "Bluffs93", "Bluffs95"]:
			title = "Reef"
		if title in ["ManlyCanopy", "EastGrove92", "Grove93", "Grove95"]:
			title = "Canopy"
		var n = f.get_32()
		var k = f.get_32()
		var number = day.get_32()
		var extent = day.get_32()
		if number != n or extent <= 0 or day.get_position() + extent > day.get_length():
			push_error("Invalid city colour block " + str(detail_index))
			return
		# Skip only the superseded Walsh Bay proxy. Other Museum batches
		# include structures in the northern suburbs and must be retained.
		var museum_shell = title == "Museum" and detail_index == 3042 and n == 13708 and k == 57672
		# Replace only the surveyed crossing. Fort Denison and the tower
		# crown share the old material names and stay in their original groups.
		var old_span = (
			(
				title == "HarbourBridge"
				and ((827 <= detail_index and detail_index < 843) or (847 <= detail_index and detail_index < 855))
			)
			or (title == "LandmarkTrim" and detail_index == 2896 and n == 3168)
		)
		if title == "Canopy" or museum_shell or old_span:
			detail_index += 1
			detail_tables.erase("city" + str(detail_index))
			f.seek(f.get_position() + n * 15 + k * 4)
			day.seek(day.get_position() + extent)
			continue
		# Identical to Color8(...).srgb_to_linear(), including IEEE rounding.
		# The game engine itself supplied the 256-entry offline conversion table.
		var v = f.get_buffer(n * 12).to_vector3_array()
		f.seek(f.get_position() + n * 3)
		var encoded = day.get_buffer(extent)
		var colors = (
			encoded.decompress(n * 16, FileAccess.COMPRESSION_ZSTD).to_color_array()
			if n > 0
			else PackedColorArray()
		)
		if colors.size() != n:
			push_error("Truncated city colour buffer")
			return
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_COLOR] = colors
		a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var m = MeshInstance3D.new()
		m.name = title
		if title == "OperaHouse":
			var smooth_count = porcelain_faces.get_32()
			assert(smooth_count == n)
			a[Mesh.ARRAY_NORMAL] = porcelain_faces.get_buffer(12 * n).to_vector3_array()
		if title == "Buildings":
			city_envelope.apply(a, n)
		if title.begins_with("Charter"):
			charters.append(m)
		m.mesh = ArrayMesh.new()
		detail_index += 1
		var city_levels = detail_levels("city" + str(detail_index), a)
		if not surfaces.has(title):
			var mat = ShaderMaterial.new()
			mat.shader = load("res://shaders/land.gdshader")
			mat.set_shader_parameter("facades", title == "Buildings")
			if title == "Rooflines":
				mat.set_shader_parameter("tiled_surface", true)
				mat.set_shader_parameter("masonry", load_texture("sandstone_blocks_04_diff_1k.jpg"))
			if title == "Buildings":
				mat.set_shader_parameter("facade_layers", city_envelope.maps)
			if title in ["Buildings", "HarbourBridge", "OperaHouse", "LandmarkTrim"]:
				mat.set_shader_parameter("hero", title != "Buildings")
				mat.set_shader_parameter("opera", title == "OperaHouse")
				mat.set_shader_parameter("masonry", load_texture("sandstone_blocks_04_diff_1k.jpg"))
				skins.append(mat)
			if (
				title
				in [
					"IccGlass",
					"HotelGlass",
					"RibbonGlass",
					"Museum",
					"MuseumHull",
					"MuseumDeck",
					"BridgeTrim",
					"SwingBridge"
				]
			):
				mat.set_shader_parameter(
					"maritime",
					(
						5
						if title == "IccGlass"
						else (
							6
							if title == "HotelGlass"
							else (
								4
								if title == "RibbonGlass"
								else 1 if title == "MuseumHull" else (2 if title in ["Museum", "MuseumDeck"] else 3)
							)
						)
					)
				)
				mat.set_shader_parameter("masonry", load_texture("sandstone_blocks_04_diff_1k.jpg"))
				skins.append(mat)
			if title == "TimberPier":
				mat.set_shader_parameter("timber", true)
				skins.append(mat)
			if title.begins_with("Charter"):
				mat.set_shader_parameter("yacht", true)
				skins.append(mat)
			if title == "HarbourBays":
				mat.set_shader_parameter("bayside", true)
				skins.append(mat)
			if title == "LeafSprays":
				mat.shader = load("res://shaders/sprays.gdshader")
				mat.set_shader_parameter("atlas", load_map_texture("leaves.bin", 2048, 2048, Image.FORMAT_RGBA8))
			elif title in ["Reef", "Wharves", "Terrain", "Sand"]:
				var kind = ["Reef", "Wharves", "Terrain", "Sand"].find(title)
				mat.shader = load("res://shaders/bank.gdshader")
				mat.set_shader_parameter("kind", kind)
				(
					mat
					. set_shader_parameter(
						"tex",
						load_texture(
							(
								"rock_face_03_diff_2k.jpg"
								if kind == 0
								else (
									[
										"rock_face_03",
										"sandstone_blocks_04",
										"aerial_grass_rock",
										"coast_sand_rocks_02"
									][kind]
									+ "_diff_1k.jpg"
								)
							)
						)
					)
				)
				if kind == 2:
					mat.set_shader_parameter("beach_map", load_texture("sand183.png"))
					mat.set_shader_parameter("sand_texture", load_texture("coast_sand_rocks_02_diff_1k.jpg"))
					mat.set_shader_parameter("river_atlas", west_atlas)
					mat.set_shader_parameter("grove_texture", load_texture("grovebed506.png"))
					mat.set_shader_parameter("cover_map", load_texture("biome140.png"))
					mat.set_shader_parameter("street_map", load_texture("streets140.png"))
				if kind < 2:
					mat.set_shader_parameter(
						"relief",
						load_texture(
							(
								"rock_face_03_nor_2k.jpg"
								if kind == 0
								else ["rock_face_03", "sandstone_blocks_04"][kind] + "_nor.jpg"
							)
						)
					)
			if title in ["Buildings", "Rooflines", "Terrain"]:
				set_soft_light(mat)
			surfaces[title] = mat
		# Other streams reuse materials even if all the old faces were retired.
		if not waterfront.fix(detail_index - 1, a, city_levels):
			m.free()
			continue
		m.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], city_levels)
		if corridor_cuts.has(detail_index):
			uncut_surfaces.append([m, m.mesh, corridor_cuts[detail_index]])
		m.material_override = surfaces[title]
		if title in ["LeafSprays", "QuayTrim"]:
			m.visibility_range_end = 1280
		if title in ["LeafSprays", "Rooflines", "BridgeTrim", "BowLines", "BerthTrim", "QuayTrim", "Boardwalk"]:
			m.layers = 128
		if title.begins_with("Charter") or title in ["TimberPier", "PierGardens", "HarbourBays", "BerthTrim"]:
			m.visibility_range_end = 1600
		if title in ["Boardwalk", "BowLines"]:
			m.visibility_range_end = 580
		if (
			title
			in [
				"IccGlass",
				"HotelGlass",
				"RibbonGlass",
				"BridgeTrim",
				"SwingBridge",
				"Museum",
				"MuseumHull",
				"MuseumDeck"
			]
		):
			m.visibility_range_end = 1880
		if title == "Clifton89":
			m.visibility_range_end = 3400
		if title == "Reef":
			m.visibility_range_end = 2450
		if title == "Rooflines":
			m.visibility_range_end = 3000
		m.visibility_range_end_margin = 140
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if title in ["Rooflines"]:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	city_envelope.check()
	var suburb_material = ShaderMaterial.new()
	suburb_material.shader = load("res://shaders/estate.gdshader")
	suburb_material.set_shader_parameter("facade_layers", city_envelope.maps)
	set_soft_light(suburb_material)
	skins.append(suburb_material)
	var suburb_shore = preload("res://scripts/harbour/foreshore.gd").new()
	suburb_shore.library[21] = suburb_material
	suburb_shore.install(self, asset_path, load_texture, ["estate206.bin"])


#endregion

#region Water geometry and reflections

# Six by six tiles cut along existing grid edges. Adjacent tiles copy exactly
# the same vertex positions. Water normals are computed from world coordinates.
var sea_tiles = []


func build_water_tile(vs: PackedVector3Array, ids: PackedInt32Array):
	const span = 53
	const size = 319
	assert(vs.size() == size * size and ids.size() == 318 * 318 * 6)
	var indices = PackedInt32Array()
	indices.resize(span * span * 6)
	for i in span:
		for j in span:
			for k in 6:
				var tile_vertex = ids[(i * 318 + j) * 6 + k]
				indices[(i * span + j) * 6 + k] = (tile_vertex / size) * (span + 1) + tile_vertex % size
	for y in 6:
		for x in 6:
			var vertices = PackedVector3Array()
			for r in range(span + 1):
				var start = (y * span + r) * size + x * span
				vertices.append_array(vs.slice(start, start + span + 1))
			var tile = MeshInstance3D.new()
			tile.name = "Water%d_%d" % [x, y]
			var data = []
			data.resize(Mesh.ARRAY_MAX)
			data[Mesh.ARRAY_VERTEX] = vertices
			data[Mesh.ARRAY_INDEX] = indices
			tile.mesh = ArrayMesh.new()
			tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
			# Allow room for swell, wakes and landing rings across the shared edges.
			var bounds = tile.mesh.get_aabb().grow(.94)
			bounds.position.y = -6.
			bounds.size.y = 12.
			tile.custom_aabb = bounds
			tile.material_override = water
			tile.layers = 2
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sea.add_child(tile)
			sea_tiles.append(tile)


var lens_effects = preload("res://scripts/scene/lens_plate.gd").new()
var render_settings = preload("res://scripts/scene/picture.gd").new()
var mirror_size = Vector2i(832, 520)


func crop_mirror():
	# Keep distance haze in the extreme background. Reduce sky in-scatter
	# into nearby, downward-looking water and protect the white sails.
	if not ferry_tour and (not flight or flight_reel) and not dusk and lighting_override.is_empty():
		var aerial_blend = smoothstep(39., 272., cam.position.y) * (1. - smoothstep(.04, .56, storm))
		env.adjustment_contrast = 1.144 + .055 * aerial_blend
		env.fog_density = .000035 - .000009 * aerial_blend + storm * storm * .0011
	sky_lighting.adjust(self)
	waterfront.coast.sync(self)
	render_settings.sync(self)
	update_sunlight()
	if not skies.is_empty():
		waterfront.light(sun, skies[int(dusk)], dusk, clock)
	var half = tan(deg_to_rad(cam.fov) * .5)
	var b = reflected.global_basis
	# Highest V required for the horizontal water plane, including roll and displacement.
	var edge = .5 + (-b.z.y + absf(b.x.y) * half * mirror_size.aspect()) / (2. * half * maxf(.001, b.y.y))
	var cropped = mirror.size.y < mirror_size.y
	var cut = (
		not film_camera
		and cam.position.y > (2.5 if cropped else 2.8)
		and b.y.y > .6
		and edge <= (.60 if cropped else .56)
	)
	var rows = ceili(mirror_size.y * .80) if cut else mirror_size.y
	var ratio = float(rows) / mirror_size.y
	var target = Vector2i(mirror_size.x, rows)
	if mirror.size != target:
		mirror.size = target
	var blur_size = Vector2i(ceili(target.x / 3.), ceili(target.y / 3.))
	if reflection_filter.size != blur_size:
		reflection_filter.size = blur_size
	if cut:
		reflected.set_frustum(2. * half * .2 * ratio, Vector2(0., half * .2 * (1. - ratio)), .2, reflected.far)
	else:
		reflected.set_perspective(cam.fov, .2, reflected.far)
	water.set_shader_parameter("reflection_crop", ratio)
	depth_layers.sync(self)


func resize_reflections():
	var window_extent = get_viewport().get_visible_rect().size
	if window_extent.x <= 0 or window_extent.y <= 0:
		return
	var viewport_aspect = window_extent.aspect()
	# Preserve the 832 x 520 sampling density on both axes for standard screens.
	var reflection_height = clampf(maxf(520., 832. / viewport_aspect), 256., 1200.)
	var reflection_width = clampf(reflection_height * viewport_aspect, 256., 1920.)
	if reflection_width >= 1920.:
		reflection_height = maxf(64., reflection_width / viewport_aspect)
	if render_settings.ready:
		render_settings.actual_size(self)
	mirror_size = render_settings.dimensions(reflection_width, reflection_height)
	mirror.size = mirror_size
	water.set_shader_parameter("reflection_aspect", viewport_aspect / mirror.size.aspect())
	crop_mirror()


func atmosphere():
	var w = WorldEnvironment.new()
	w.environment = env
	add_child(w)
	env.background_mode = Environment.BG_SKY
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	env.ssao_enabled = true
	env.ssao_radius = 1.85
	env.ssao_intensity = 1.45
	env.ssao_power = 1.36
	env.ssao_detail = .61
	env.sky = Sky.new()
	air_light = load_texture("air.hdr")
	skies = [load_texture("day.hdr"), load_texture("dusk.hdr")]
	sky_lighting.use(self)
	var sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("harbour_sky", harbour_sky)
	env.sky.sky_material = sky_mat
	env.tonemap_exposure = .69
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.fog_enabled = true
	env.fog_density = .00016
	env.fog_sky_affect = .15
	env.fog_light_color = Color("bfd8e5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = .73
	add_child(sun)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 630
	sun.directional_shadow_blend_splits = true
	lighting(false)


func lighting(evening):
	sky_lighting.active = false if not evening else sky_lighting.active
	dusk = evening
	if not fabric.is_empty():
		fabric[0].set_shader_parameter("daylight", skies[int(dusk)])
		fabric[0].set_shader_parameter("dusk", float(dusk))
	var sky = env.sky.sky_material
	sky.set_shader_parameter("air", false)
	sky.set_shader_parameter("skytex", skies[int(dusk)])
	sky.set_shader_parameter("late", float(dusk))
	for surface in skins:
		surface.set_shader_parameter("skyline", skies[int(dusk)])
		surface.set_shader_parameter("late", float(dusk))
	sun.rotation_degrees = Vector3(-8, -70, 0) if dusk else Vector3(-47, 135, 0)
	update_west_light()
	sun.light_color = Color("ffaf6a") if dusk else Color("fff2db")
	sun.light_energy = 2.35 if dusk else 2.18
	env.ambient_light_energy = .68 if dusk else .60
	env.tonemap_exposure = .83 if dusk else 1.062
	env.fog_density = .00019 if dusk else .000035
	env.fog_light_color = Color("efaf88") if dusk else Color("94b1ce")
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.075 if dusk else 1.144
	env.adjustment_saturation = .98 if not evening else 1.02


func part(parent, loc, sz, col, kind = 0):
	var m = MeshInstance3D.new()
	if kind == 1:
		m.mesh = SphereMesh.new()
		m.mesh.radial_segments = 20
		m.mesh.rings = 9
	elif kind == 2:
		m.mesh = CylinderMesh.new()
		m.mesh.height = 1.
		m.mesh.radial_segments = 20
	else:
		m.mesh = BoxMesh.new()
	if kind == 1:
		sz.y *= 2.
	m.scale = sz
	m.position = loc
	var a = StandardMaterial3D.new()
	a.albedo_color = Color(col)
	a.roughness = .29
	m.material_override = a
	parent.add_child(m)
	if parent == jet:
		m.layers = 2
	return m


#endregion

#region Craft, sound and spawn points

var rider_cockpit = preload("res://scripts/rider/cockpit.gd").new()
var jet_dynamics = preload("res://scripts/rider/jet_load.gd").new()
var gamepad = preload("res://scripts/input/helm_pad.gd").new()
var pointer_input = preload("res://scripts/input/touch_helm.gd").new()
var rider_joints = preload("res://scripts/rider/joints.gd").new()
var jet_hull: MeshInstance3D
var handlebars = Node3D.new()
var throttle_levers = []


func mount_handlebars():
	jet.add_child(handlebars)
	handlebars.position = Vector3(0., .969, -.439)
	tailoring.equipment(handlebars, "Console", "bar233")
	for side in [-1., 1.]:
		var suffix = "L" if side < 0. else "R"
		var m = tailoring.equipment(handlebars, "Trigger" + suffix, "lever233" + suffix)
		m.position = (
			Vector3(.322 * side, .036, .058) + Basis(Vector3.UP, -.09 * side) * Vector3(-.091 * side, -.004, -.035)
		)
		throttle_levers.append(m)


func craft():
	var dark = "132030"
	var red = "ff4a1b"
	var white = "edf1e9"
	tour_surface = load_texture("sandstone_blocks_04_diff_1k.jpg")
	preload("res://scripts/harbour/dock_library.gd").new().install(self)
	film_traffic.mount(self)
	preload("res://scripts/traffic/first_fleet.gd").load_ferry(self)
	tailoring.setup(asset_path, load_texture("portrait236.png"))
	jet_hull = tailoring.equipment(jet, "Hydro", "hydro247")
	mount_handlebars()
	rider_joints.mount(self)
	athlete(jet, "Rider")
	rider_cockpit.setup(self)
	for side in [-1, 1]:
		for k in [-1, 1]:
			part(
				buoys,
				Vector3(side * (21 if k == 1 else 20), .51, 0),
				Vector3(1.7, 1.3, 1.7),
				red if side < 0 else "02deac",
				2
			)
		part(buoys, Vector3(side * 20, 2.8, 0), Vector3(.25, 5.6, .25), white, 2)
		part(buoys, Vector3(side * 20, 4, 0), Vector3(.92, 4, .71), red if side < 0 else "04c49f", 2)
		part(buoys, Vector3(side * 20, 5, 0), Vector3(.94, .26, .73), white, 2)
	tour_boat = gear_piece(self, "Barque", "Barque")
	build_tour()
	build_quay()
	build_fairlight()
	ferry_deck = gear_piece(cam, "Foredeck", "Bow")
	ferry_deck.hide()
	tour_boat.layers = 1
	tour_boat.position = Vector3(-1512, 0, 827)
	tour_boat.hide()
	# The moving vessel and the mooring share the detailed hull.
	# The service model points along positive local Z.
	tour_friendship = gear_piece(boat, "Friend100", "Friendship")
	tour_friendship.rotation.y = PI
	tour_victor = gear_piece(boat, "Victor", "VictorChang")
	tour_friendship.layers = 1
	tour_victor.layers = 1
	attach_sign(tour_victor, "VICTOR CHANG", Vector3(0, 1.15, 15.55), .009, 0.)
	attach_sign(tour_victor, "SYDNEY", Vector3(0, .74, 15.55), .004, 0.)
	for side in [-1, 1]:
		attach_sign(tour_victor, "VICTOR CHANG", Vector3(side * 5.88, 1.27, -10.), .006, side * PI * .5)
		attach_sign(tour_friendship, "FRIENDSHIP", Vector3(side * 4.923, 2.027, 9.11), .00973, side * PI * .5)
	attach_sign(tour_friendship, "FRIENDSHIP", Vector3(0., 1.944, -12.834), .00761, PI)
	attach_sign(tour_friendship, "S Y D N E Y", Vector3(0., 1.57, -12.834), .00417, PI)
	tour_victor.hide()
	add_child(spray_system)
	spray_system.install(trail_texture, false)
	spray_system.engine.set_shader_parameter(
		"foam_atlas", load_map_texture("aerosol455.bin", 1024, 1024, Image.FORMAT_RG8)
	)
	jet.add_child(spray_fan)
	spray_fan.install(false)
	spray_fan.mat.set_shader_parameter("mist_map", spray_system.engine.get_shader_parameter("foam_atlas"))


var motors = []
var vessel_contacts = preload("res://scripts/traffic/contact_list.gd").new()
var soundscape = preload("res://scripts/audio/acoustics.gd").new()


func sound():
	if soundscape.ready:
		return
	soundscape.install(self)
	motors = soundscape.srcs
	vessel_contacts.read(self)
	motor()


func motor():
	soundscape.update(self)


var pursuit = preload("res://scripts/scene/pursuit.gd").new()


func spawn(i):
	position_error = Vector2.ZERO
	pointer_input.cancel()
	jet_dynamics.release()
	pursuit.cut()
	lens_effects.clean()
	reset_motion()
	clear_local_ferry()
	tack_clock = -1.
	landing = Vector4(0., 0., -10., 0.)
	hull_pitch = 0.
	hull_roll = 0.
	spring_velocity = 0.
	compression = 0.
	splash = 0.
	records.clear()
	gate = i
	pos = route[i - 1]
	fly = 0.
	vy = 0.
	var d = route[i] - pos
	yaw = atan2(d.x, -d.y)
	bank = 0.
	speed = 0.


# The film clock also drives waves and marine traffic. Keep it continuous
# on transfer, but leave ferry-only spray and the camera rig behind.
var lighting_override = {}
var saved_lighting = {}


func snapshot_lighting():
	var state = {
		"rotation": sun.rotation,
		"energy": sun.light_energy,
		"color": sun.light_color,
		"sky": {},
		"env": {},
		"water": {}
	}
	for param in [
		"ambient_light_source",
		"ambient_light_energy",
		"ambient_light_color",
		"tonemap_exposure",
		"fog_density",
		"fog_light_color",
		"adjustment_saturation",
		"adjustment_contrast"
	]:
		state.env[param] = env.get(param)
	for param in [
		"air",
		"ferry_view",
		"ferry_passage",
		"cloud",
		"late",
		"departure_amount",
		"wharf_light",
		"inlet_light",
		"northern_light",
		"clearing",
		"tour_haze",
		"manly_approach",
		"skytex"
	]:
		state.sky[param] = env.sky.sky_material.get_shader_parameter(param)
	for param in ["breeze", "manly_approach", "stern_view"]:
		state.water[param] = water.get_shader_parameter(param)
	return state


func apply_lighting(state):
	lighting_override = state
	sun.rotation = state.rotation
	update_west_light()
	sun.light_energy = state.energy
	sun.light_color = state.color
	for param in state.env:
		env.set(param, state.env[param])
	for param in state.sky:
		env.sky.sky_material.set_shader_parameter(param, state.sky[param])
	for param in state.water:
		water.set_shader_parameter(param, state.water[param])
	water.set_shader_parameter("passing", Vector4(10000., 10000., 0., 1.))
	water.set_shader_parameter("active_passage", true)


func reset_lighting():
	if lighting_override.is_empty():
		return
	lighting_override = {}
	water.set_shader_parameter("active_passage", false)
	for param in ["stern_view", "manly_approach"]:
		water.set_shader_parameter(param, 0.)
	env.sky.sky_material.set_shader_parameter("ferry_view", false)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	lighting(dusk)
	maritime(0.)


func reset():
	split_times.clear()
	count = 0
	if close_camera:
		toggle_close_camera()
	jet_dynamics.clear()
	exit_overhead()
	reset_lighting()
	spawn(1)
	finished = false
	racing = false
	elapsed = 0.
	paused = false
	free = false
	clock = 0.
	passage_offset = 0.
	marine_traffic.preferred.fill(0)
	animate_passage(0.)
	autopilot = false
	course_ok = true
	drift = Vector2.ZERO
	fly = 0.
	vy = 0.
	delay = 0.


func say(s):
	notice = s
	delay = 2.


#endregion

#region Cameras and look controls

const AERIAL_REEL = preload("res://scripts/scene/waterflight.gd")
var flight_reel = false
var aerial_view = 0
var stored_orbit = []
var aerial_heading = 0.


func exit_overhead():
	if aerial_view == 0:
		return
	orbit = stored_orbit[0]
	mode = stored_orbit[1]
	azimuth = stored_orbit[2]
	elevation = stored_orbit[3]
	radius = stored_orbit[4]
	aerial_view = 0
	stored_orbit.clear()


func cycle_overhead():
	if close_camera:
		toggle_close_camera()
	if aerial_view == 2:
		exit_overhead()
		say("Ride camera")
		return
	if aerial_view == 0:
		stored_orbit = [orbit, mode, azimuth, elevation, radius]
		aerial_heading = yaw
		mode = 0
		orbit = true
	aerial_view += 1
	# Keep the world level through a sharp turn. The player is always in view.
	azimuth = .367 if aerial_view == 1 else 0.
	elevation = .754 if aerial_view == 1 else 1.551
	radius = 392. if aerial_view == 1 else 534.
	say("Aerial    /    Shift V for overhead" if aerial_view == 1 else "Overhead    /    Shift V to return")


func set_flyover_time(t: float):
	var p = AERIAL_REEL.pose(t)
	clock = p[7]
	animate_passage(clock)
	pos = Vector2(p[0], p[1])
	yaw = p[3]
	bank = 0.
	weather = 0
	storm = 0.
	speed = 0.
	free = true
	var theta = clock * .037 - .6
	ferry = Vector2(45. + 211. * sin(theta), -369. + 42. * cos(theta))
	fh = Vector2(211. * cos(theta), -42. * sin(theta)).normalized()
	maritime(0.)
	view()
	jet.hide()
	board.hide()
	water.set_shader_parameter("boat", Vector2(10000., 10000.))
	var eye = point(pos, p[2])
	var dir = Vector3(sin(yaw), -tan(deg_to_rad(p[4])), -cos(yaw))
	cam.position = eye
	cam.near = .16
	cam.fov = p[5]
	cam.look_at(eye + dir)
	if absf(p[6]) > .00001:
		cam.rotate_object_local(Vector3.BACK, p[6])
	reflected.fov = cam.fov
	reflected.position = eye * Vector3(1, -1, 1)
	reflected.look_at((eye + dir) * Vector3(1, -1, 1))
	if absf(p[6]) > .00001:
		reflected.rotate_object_local(Vector3.BACK, -p[6])
	crop_mirror()


func start_flyover():
	if flight:
		stop_flight()
	start_flight()
	flight_reel = true
	lighting(false)
	wind = 1.
	set_flyover_time(0.)


var rider_outfit = 0
var follow_motion = true


func reset_motion():
	for athlete in sports:
		if athlete != null:
			athlete.compliance.reset()


var close_camera = false
var tracking_camera = false


func athlete_angle():
	if not sail:
		return .846 + .135 * jet_dynamics.roll_in
	# Follow the athlete around the bow on a tack and behind the clew on
	# a gybe. Side flips when the move ends. Both joins have zero slope.
	var s = sailor.side
	var u = smoothstep(.019, .981, sailor.phase)
	if sailor.kind == 1:
		return s * lerpf(1.685, TAU - 1.685, u)
	if sailor.kind == 2:
		return s * lerpf(1.685, -1.685, u)
	return s * 1.685


func athlete_camera():
	var athlete = sports[int(sail)]
	var craft = board if sail else jet
	var hip: Vector3 = athlete.balance_point
	var head: Vector3 = athlete.parts.Head.position
	# Follow the bones, leaving small clothing movements visible. The
	# horizon only receives a fraction of the heel, and stays above water.
	var anchor = hip.lerp(head, .28 if sail else .337)
	if sail:
		anchor.y = lerpf(anchor.y, .874, .61)
	else:
		anchor.z -= .033
	var target = craft.to_global(anchor)
	var level = Basis(Vector3.UP, -yaw)
	var bearing = azimuth + athlete_angle()
	var u = sin(PI * sailor.phase) if sail and sailor.kind else .0
	var dist = radius * (1.142 + .145 * u if sail else 1.)
	var frame = level.slerp(craft.global_basis, .519 if sail else .672)
	var local = Vector3(sin(bearing) * cos(elevation), sin(elevation), cos(bearing) * cos(elevation))
	var eye = target + frame * local * dist
	# Maintain the viewing distance when a deep carve puts the lens low.
	if eye.y < .422:
		var y = .422 - target.y
		var track = Vector2(eye.x - target.x, eye.z - target.z).normalized() * sqrt(maxf(.02, dist * dist - y * y))
		eye = target + Vector3(track.x, y, track.y)
	cam.position = eye
	cam.look_at(target, Vector3.UP.lerp(frame.y, .718).normalized())
	cam.fov = 36.6 if sail else 36.


var focus_lens = CameraAttributesPractical.new()
# Board-relative camera headings in tenths of the transition. Blending
# the camera path in this frame keeps the horizon smooth as the rider
# turns her head around the rig. End tangents are zero on both tacks.
const CAMERA_TACK = [
	-.087, .041, .288, 1.136, 2.195, PI, TAU - 2.195, TAU - 1.136, TAU - .288, TAU - .041, TAU + .087
]
const CAMERA_GYBE = [-.087, -.088, -.165, -.338, -.521, -.346, .405, .471, .219, .105, .087]


func portrait_angle():
	if not sail:
		return 2.803
	var side = sailor.side
	if sailor.kind == 0:
		return PI - .466 * side
	var path = CAMERA_TACK if sailor.kind == 1 else CAMERA_GYBE
	var point = clampf(sailor.phase, .0, 1.) * 10.
	var step = mini(floori(point), 9)
	var heading = cubic_interpolate(
		path[step], path[step + 1], path[absi(step - 1)], path[10 - absi(8 - step)], point - step
	)
	return PI + side * heading - (sailor.gaze.y - .161 * sailor.lean)


func portrait_anchor(skull: Transform3D) -> Transform3D:
	# Use the resolved head pose for both the focus pull and the eye lines.
	var wide = smoothstep(.846, 2.81, radius)
	var target = skull * Vector3(0., .023 - .33 * wide, -.012)
	var bearing = azimuth + portrait_angle() + atan2(skull.basis.z.x, skull.basis.z.z)
	var rise = .0
	if sail and sailor.kind:
		var u = sailor.phase
		if sailor.kind == 1:
			rise = .351 * smoothstep(.148, .479, u) * (1. - smoothstep(.728, .995, u))
		else:
			rise = .238 * smoothstep(.138, .384, u) * (1. - smoothstep(.53, .883, u))
		rise *= 1. - smoothstep(.291, .978, absf(elevation))
	return Transform3D(Basis(Vector3.UP, bearing) * Basis(Vector3.RIGHT, -elevation - rise), target)


func portrait_fixation(skull: Transform3D) -> Vector3:
	var a = portrait_anchor(skull)
	var p = a.origin + radius * a.basis.z
	return skull.affine_inverse() * p - Vector3(0., .03624, -.076081)


func configure_lens():
	# Keep the instrument LCD, the mirror and the normal chase cameras sharp.
	if not close_camera:
		if cam.attributes == focus_lens:
			cam.attributes = null
		return
	if tracking_camera:
		focus_lens.dof_blur_far_enabled = radius < 3.41
		focus_lens.dof_blur_far_distance = radius * (1.31 if sail else 1.) + .527
		focus_lens.dof_blur_far_transition = 8.85
		focus_lens.dof_blur_amount = .052 * (1. - smoothstep(2.42, 3.41, radius))
		if cam.attributes != focus_lens:
			cam.attributes = focus_lens
		return
	focus_lens.dof_blur_far_enabled = radius < 2.85
	focus_lens.dof_blur_far_distance = radius + .126
	focus_lens.dof_blur_far_transition = 2.93 + radius * 1.37
	focus_lens.dof_blur_amount = .123 * (1. - smoothstep(.71, 2.85, radius))
	if cam.attributes != focus_lens:
		cam.attributes = focus_lens


var orbit = false
var azimuth = .86
var elevation = .25
var radius = 5.8
# Independent from the air tour and orbit. Releasing the key/mouse
# returns to the course heading without changing the rudder or heel.
var glance = Vector2.ZERO
var glance_goal = Vector2.ZERO
var scanning = 0
var looking_down = false


func rest_eyes():
	glance_goal = Vector2.ZERO
	scanning = 0
	looking_down = false


func scan_eyes(dt: float):
	if mode != 1 or orbit or flight:
		rest_eyes()
		glance = Vector2.ZERO
		return
	var goal = glance_goal if scanning != 0 else Vector2.ZERO
	if scanning == 0 and gamepad.active and not film_camera:
		goal = gamepad.look()
	if looking_down:
		goal = Vector2(
			clampf(angle_difference(sailor.sight().x, sailor.lumbar.y), -.997, .997) if sail else .0,
			-1.005 if sail else -1.058
		)
	glance = glance.lerp(goal, 1. - exp(-dt * (14. if scanning != 0 else 8.75)))
	if glance.length_squared() < .0000001:
		glance = Vector2.ZERO


var dragging_view = false
var pan_delta = Vector2.ZERO


func toggle_close_camera():
	exit_overhead()
	if close_camera:
		close_camera = false
		tracking_camera = false
		orbit = false
		delay = .0
		radius = 5.8
		elevation = .25
		azimuth = .86
		return
	orbit = true
	close_camera = true
	azimuth = .0
	elevation = .069
	radius = .843
	say("Drag to turn    •    Scroll to zoom    •    U for style    •    J to exit")


func toggle_tracking_camera():
	var active = tracking_camera
	if close_camera:
		toggle_close_camera()
	if active:
		return
	toggle_close_camera()
	tracking_camera = true
	elevation = .112 if sail else .138
	radius = 2.37
	rest_eyes()
	say("Rider    •    Drag or zoom    •    Shift M to compare    •    Esc to return")


func centre_view():
	dragging_view = false
	pan_delta = Vector2.ZERO


#endregion

#region Keyboard and pointer events


func _input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.shift_pressed and e.keycode == KEY_F2:
		if flight_reel:
			stop_flight()
		else:
			start_flyover()
		return
	if flight_reel and e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_UP, KEY_DOWN:
				flight_t = AERIAL_REEL.cut(flight_t, 1 if e.keycode == KEY_DOWN else -1)
				set_flyover_time(flight_t)
				return
			KEY_RIGHT, KEY_LEFT:
				flight_t = clampf(flight_t + (5. if e.keycode == KEY_RIGHT else -5.), 0., AERIAL_REEL.LENGTH - .01)
				set_flyover_time(flight_t)
				return
			KEY_ENTER, KEY_ESCAPE:
				stop_flight()
				return
	if not flight and e is InputEventKey and e.pressed and not e.echo and e.shift_pressed and e.keycode == KEY_V:
		cycle_overhead()
		view()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_BACKSLASH:
		if e.shift_pressed and not flight and not ferry_tour:
			render_settings.coast_filter(not render_settings.calm)
			say("Shoreline filter    /    " + ("On" if render_settings.calm else "Off"))
			return
		var crisp = get_viewport().msaa_3d == Viewport.MSAA_DISABLED
		get_viewport().msaa_3d = Viewport.MSAA_2X if crisp else Viewport.MSAA_DISABLED
		say("Quality   /   2x MSAA + SMAA" if crisp else "Performance   /   SMAA")
		return
	if e is InputEventKey and e.pressed and not e.echo and e.alt_pressed and e.keycode == KEY_B:
		start_ride(e.shift_pressed)
		return
	if not flight and not ferry_tour and not finished and e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_J and e.shift_pressed and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed):
			toggle_tracking_camera()
			return
	if (
		not flight
		and not ferry_tour
		and e is InputEventKey
		and e.pressed
		and not e.echo
		and not (e.alt_pressed or e.shift_pressed or e.ctrl_pressed or e.meta_pressed)
	):
		if sail and e.keycode in [KEY_Z, KEY_X]:
			if not paused and not finished:
				sailor.order(self, 1 if e.keycode == KEY_Z else 2)
			return
		if e.keycode == KEY_U:
			rider_outfit = [3, 2, 0, 1][rider_outfit]
			say(
				[
					"Rider   /   Golden waves",
					"Rider   /   Surf helmet",
					"Rider   /   Helmet and shield",
					"Rider   /   Ponytail"
				][rider_outfit]
			)
			return
		if e.keycode == KEY_J and not finished:
			if tracking_camera:
				toggle_close_camera()
			toggle_close_camera()
			return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F2:
		if flight:
			stop_flight()
		else:
			start_flight()
		return
	if flight:
		if e is InputEventKey and e.pressed and not e.echo:
			match e.keycode:
				KEY_SPACE:
					filmhold = not filmhold
				KEY_RIGHT:
					flight_t = minf(320.95, flight_t + 5.)
				KEY_LEFT:
					flight_t = maxf(0., flight_t - 5.)
				KEY_DOWN:
					flight_t = TourPath.FLIGHT[mini(flight_section(flight_t) + 1, TourPath.FLIGHT.size() - 1)][0]
				KEY_UP:
					flight_t = TourPath.FLIGHT[maxi(0, flight_section(flight_t) - 1)][0]
				KEY_HOME:
					flight_t = 0.
				KEY_ESCAPE:
					stop_flight()
				KEY_ENTER:
					stop_flight(true)
				KEY_Q:
					finish_app()
		return
	if mode == 1 and not orbit:
		if e is InputEventKey and not e.echo and e.keycode == KEY_TAB and not e.alt_pressed:
			looking_down = e.pressed
			return
		if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if e.pressed:
				scanning = e.button_index
				glance_goal = glance
			elif scanning == e.button_index:
				rest_eyes()
			return
		if scanning != 0 and e is InputEventMouseMotion:
			glance_goal = (glance_goal - e.relative * .0043).clamp(Vector2(-1.475, -1.19), Vector2(1.475, .891))
			return
	if orbit and e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		azimuth += e.relative.x * .009
		elevation = clamp(elevation + e.relative.y * .006, .105 if aerial_view else -.07, 1.559)
	if orbit and e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			radius = max(1.31 if tracking_camera else (.472 if close_camera else 2.6), radius * .91)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			radius = min(1250. if aerial_view else (6. if close_camera else 72.), radius * 1.1)

	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_6:
				reset()
				free = true
				course_ok = false
				pos = Vector2(-1350., 1390.)
				yaw = -1.36
				say("Museum   /   Free ride")
			KEY_7:
				reset()
				free = true
				course_ok = false
				pos = bridge_point(152., -60.)
				yaw = -PI + .2016
				say("Pyrmont Bridge   /   Free ride")
			KEY_8, KEY_9:
				reset()
				free = true
				course_ok = false
				var hotel = e.keycode == KEY_8
				pos = Vector2(-1387, 1573) if hotel else Vector2(-1393, 1364)
				yaw = 2.69 if hotel else 1.83
				say("Cockle Bay   /   Free ride" if hotel else "Aquarium   /   Free ride")
			KEY_0:
				reset()
				free = true
				course_ok = false
				pos = Vector2(-1315, 1603)
				yaw = -2.25
				mode = 3
				say("Convention Centre   /   Free ride")
			KEY_R:
				reset()
			KEY_B:
				rest_eyes()
				glance = Vector2.ZERO
				reset_motion()
				sail = not sail
				if free or ferry_local:
					tack_clock = -1.
					hull_pitch = 0.
					hull_roll = 0.
					spring_velocity = 0.
					compression = 0.
					splash = 0.
					landing = Vector4(0., 0., -10., 0.)
					speed = 0.
					fly = 0.
					vy = 0.
					racing = false
					drift = Vector2.ZERO
					bank = 0.
					records.clear()
				else:
					reset()
				say("Windsurf    W / S   Trim sail   •   A / D   Turn" if sail else "Jet ski")
			KEY_G:
				if not paused and fly == 0 and speed > 7:
					vy = 2.4 + speed * .065
			KEY_BACKSPACE:
				spawn(gate)
				course_ok = false
				finished = false
			KEY_C:
				if close_camera:
					toggle_close_camera()
				exit_overhead()
				orbit = false
				if e.shift_pressed:
					mode = 0 if mode == 4 else 4
				else:
					mode = [1, 2, 4, 0, 0][mode]
				if mode == 1:
					say("Hold Tab to look down      •      Drag to look around")
			KEY_O:
				if close_camera:
					toggle_close_camera()
				exit_overhead()
				orbit = not orbit
				mode = 0
				if orbit:
					say("Orbit    /    Drag to turn    •    Scroll to zoom")
			KEY_P, KEY_ESCAPE:
				if e.keycode == KEY_ESCAPE and close_camera and not paused:
					toggle_close_camera()
				else:
					paused = not paused
					if paused:
						rest_eyes()
			KEY_K:
				reset_lighting()
				weather = (weather + 1) % 3
				say(["Clear", "Overcast", "Rain squall"][weather])
			KEY_L:
				reset_lighting()
				lighting(not dusk)
			KEY_BRACKETRIGHT:
				if e.shift_pressed:
					lens_effects.optics = not lens_effects.optics
					say("Lens    /    " + ("On" if lens_effects.optics else "Off"))
				else:
					render_settings.set_preset(self, (render_settings.tier + 1) % 3)
					say("Picture    /    " + render_settings.label())
			KEY_V:
				wind = 1.75 if wind == 1. else (.42 if wind > 1. else 1.)
				say("Wind   %d%%" % int(wind * 100))
			KEY_H:
				if e.shift_pressed:
					photo = false
					instruments.simple = not instruments.simple
				else:
					photo = not photo
			KEY_M:
				if e.shift_pressed:
					follow_motion = not follow_motion
					for athlete in sports:
						athlete.motion(follow_motion)
					say("Rider motion   /   " + ("Natural" if follow_motion else "Rigid"))
				else:
					audio.stream_paused = not audio.stream_paused
					say("Audio    /    " + ("Muted" if audio.stream_paused else "Live"))
					soundscape.silence(audio.stream_paused or paused)
			KEY_F:
				free = not free
				if not free:
					reset()
				else:
					finished = false
					autopilot = false
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				reset()
				free = true
				spawn([1, 6, 12, 17, 25][e.keycode - KEY_1])
			KEY_T:
				if autopilot:
					autopilot = false
					return
				if finished or free:
					reset()
				sail = false
				autopilot = not autopilot
				free = true
			KEY_Q:
				finish_app()


#endregion

#region Land clearance and wave sampling


func basin_distance(x):
	if x.x <= -1720. or x.x >= -1480. or x.y <= 900. or x.y >= 1170.:
		return 0
	return marina_map[int((x.y - 900.) * 4.) * 960 + int((x.x + 1720.) * 4.)]


func shelter(q):
	var d = q - Vector2(-1578, 1055)
	var uv = Vector2(d.dot(Vector2(.95938, .28212)), d.dot(Vector2(-.28212, .95938)))
	return (1. - smoothstep(42., 86., abs(uv.x + 26.))) * (1. - smoothstep(86., 115., abs(uv.y)))


func bridge_point(u, v):
	return Vector2(-1540.2, 1491.6) + Vector2(u, v).rotated(.2016)


func bridge_local(q):
	return (q - Vector2(-1540.2, 1491.6)).rotated(-.2016)


func safe(x):
	if mooring_field.blocked(x, sail):
		return false
	if x.x > -510. and x.x < -280. and x.y > 377. and x.y < 493.:
		var berth = train_service.water(x)
		if berth >= 0:
			return berth > 0
	if x.x > -1580. and x.x < -1160. and x.y > 1210. and x.y < 1890.:
		return south_map[int((x.y - 1210.) * 4.) * 1680 + int((x.x + 1580.) * 4.)] >= 4
	var fine = basin_distance(x)
	if fine > 0:
		return fine >= 5
	var a = int((x.x + 15714) / 4)
	var b = int((x.y + 9500) / 4)
	return a >= 0 and a < 6529 and b >= 0 and b < 3138 and shore[b * 6529 + a] == 0


func breaker_height(q: Vector2, d: float, t: float) -> float:
	if d >= 19. or d < .04:
		return 0.
	var a = q + Vector2(.36, -.09) * t
	var strand = sin(a.x * .217 - a.y * .068 + .26 * t) + .62 * sin(a.x * .09 + a.y * .36 - .39 * t)
	var crossing = cos(a.x * .108 + a.y * .128 + .51 * t) + .54 * sin(a.x * .292 - a.y * .315 + .68 * t)
	var phase = d * .946 + 2.547 * t + strand * 1.31 + q.dot(Vector2(.054, .097))
	var second = d * 1.517 + 3.718 * t + 1.44 * crossing + q.dot(Vector2(-.197, .052))
	var energy = .24 + .85 * smoothstep(-1.02, 1.36, crossing * .76 - strand * .47)
	var reach = 1. - smoothstep(1.8, 13.1 + 5.46 * energy, d)
	var crest = maxf(0., .74 * cos(phase) + .41 * cos(second))
	return reach * smoothstep(.04, 1.42, d) * energy * crest * crest


func shore_depth(q: Vector2) -> float:
	var u = (q + Vector2(15714., 9500.)) / Vector2(26116., 12552.)
	var dx = clampf(u.x * 6529. - .5, 0., 6527.9999)
	var dy = clampf(u.y * 3138. - .5, 0., 3136.9999)
	var i = floori(dy) * 6529 + floori(dx)
	var near = lerpf(depth_map[i], depth_map[i + 1], dx - floorf(dx))
	var far = lerpf(depth_map[i + 6529], depth_map[i + 6530], dx - floorf(dx))
	return maxf(0., (lerpf(near, far, dy - floorf(dy)) - 32.) * .8)


var breaker_depth = FileAccess.get_file_as_bytes(asset_path("running_depth.bin"))


func breaker_strength(q: Vector2) -> float:
	var u = (q + Vector2(15714., 9500.)) * .25 - Vector2(.5, .5)
	var x = clampf(u.x, 0., 6527.9999)
	var y = clampf(u.y, 0., 3136.9999)
	var i = floori(y) * 6529 + floori(x)
	var a = lerpf(breaker_depth[i], breaker_depth[i + 1], x - floorf(x))
	var b = lerpf(breaker_depth[i + 6529], breaker_depth[i + 6530], x - floorf(x))
	return .276 + .867 * lerpf(a, b, y - floorf(y)) / 255.


func wave(q):
	var a = wave_field.height(q, clock)
	var depth = shore_depth(q)
	if depth < 19.:
		var wall = (
			1.
			- smoothstep(320., 525., ((q - Vector2(-1515, clampf(q.y, 1100., 1830.))) * Vector2(1.1, .78)).length())
		)
		a += .23 * (1. - max(shelter(q), wall)) * breaker_height(q, depth, clock) * breaker_strength(q)
	var traffic_wave = marine_traffic.wave_height(q)
	if marine_traffic.live_count == 0:
		var b = q - ferry
		var u = -b.dot(fh) / 6.
		var v = abs(b.dot(Vector2(-fh.y, fh.x))) / 6.
		var w = (
			smoothstep(.3, 2., u)
			* (1. - smoothstep(4., 35., u))
			* exp(-pow((v - .34 * u - .35) / (.33 + .055 * u), 2))
		)
		for ship in positions:
			var delta = q - Vector2(ship.x, ship.y)
			if delta.length_squared() > 9000.:
				continue
			var dir = Vector2(ship.z, ship.w)
			var along = -delta.dot(dir) / 2.45
			var across = abs(delta.cross(dir)) / 2.45
			w += (
				.48
				* smoothstep(.3, 2., along)
				* (1. - smoothstep(4., 35., along))
				* exp(-pow((across - .34 * along - .35) / (.33 + .055 * along), 2))
			)
		traffic_wave = w * .53
	if ferry_local and ferry_speed > .05:
		var ferry_local_pos = (q - ferry_centre).rotated(-ferry_heading)
		var ferry_distance = -ferry_local_pos.y - 26.
		var lateral_wake = absf(ferry_local_pos.x) - 4.8 - .22 * ferry_distance
		a += (
			.16
			* minf(1., ferry_speed / 5.)
			* smoothstep(-2., 6., ferry_distance)
			* (1. - smoothstep(17., 66., ferry_distance))
			* exp(-.25 * lateral_wake * lateral_wake)
			* sin(lateral_wake * 2.2 - clock * 2.4)
		)
	return a * (1. - .52 * shelter(q)) * sea_state() + traffic_wave + .164 * passage_wave(q) + .098 * vessel_wake(q)


func point(q, h):
	return Vector3(q.x, h, q.y)


#endregion

#region Steering and hull physics

# Deterministic controller tape for the west-to-east short film.
# A null input always selects normal keyboard controls.
var quay_route = false
var quay_distance = 4.222
var quay_best = .0
var pilot_shot = false
var recorded_controls = null
var film_speed_limit = 27.77
var film_camera = false


func sheet_angle(angle: float):
	return clampf(1. - angle / PI, .14, .92)


func update_ferry():
	var t = clock * .037 - .6
	ferry = Vector2(45 + 211 * sin(t), -369 + 42 * cos(t))
	fh = Vector2(211 * cos(t), -42 * sin(t)).normalized()


func advance(dt):
	var previous_position = pos
	var previous_speed = speed
	var last_centre = passage_centre
	animate_passage(clock + dt + passage_offset)
	resolve_vessel_contact()
	resolve_lane_contact()
	if quay_traffic and absf(pos.x - quay_crossing.x) < 17.7 and absf(pos.y - quay_crossing.y) < 5.1:
		pos.y = quay_crossing.y + (5.32 if pos.y >= quay_crossing.y else -5.32)
		speed *= .36
		count += 1
	# A drifting player in the path of a moving ferry is carried clear of its bow.
	var passage_delta = pos - passage_centre
	if absf(passage_delta.dot(passage_axis)) < 19.25 and absf(passage_delta.cross(passage_axis)) < 6.35:
		var displaced_position = pos + passage_centre - last_centre
		var passage_side = Vector2(-passage_axis.y, passage_axis.x)
		var along_passage = (displaced_position - passage_centre).dot(passage_axis)
		var across_passage = (displaced_position - passage_centre).dot(passage_side)
		if along_passage > 15.:
			along_passage = 19.43
			across_passage += .18 if across_passage > 0. else -.18
		else:
			across_passage = 6.51 if across_passage >= 0. else -6.51
		var contact_exit = passage_centre + passage_axis * along_passage + passage_side * across_passage
		if safe(contact_exit) and not near_hull(contact_exit):
			pos = contact_exit
			speed *= .45
			if last_centre.distance_to(passage_centre) < 3. and delay <= 0.:
				count += 1
				say("Ferry contact")

	if ferry_local:
		pass_ferry(dt)
	clock += dt
	delay -= dt
	update_ferry()
	maritime(dt)
	marine_traffic.services.clear_drifter()
	var accel = (
		float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		- float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	)
	var turn = (
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))
		- float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	)
	var braking = Input.is_key_pressed(KEY_SPACE)
	if not film_camera and not autopilot and gamepad.active:
		if accel == .0:
			accel = gamepad.lever()
		if turn == .0:
			turn = gamepad.helm
		braking = braking or gamepad.brake
	if pointer_input.held and pointer_input.valid(self):
		if accel == .0:
			accel = pointer_input.amount.y
		if turn == .0:
			turn = pointer_input.amount.x
		braking = braking or pointer_input.down
	if recorded_controls != null:
		accel = recorded_controls.x
		turn = recorded_controls.y
		braking = recorded_controls.z > .5
	if autopilot:
		var dest = route[gate] - pos
		# Line up with the gap between the two eastern mooring rows, then turn to the finish.
		if (
			not quay_route
			and gate == route.size() - 1
			and pos.y < -5450.
			and pos.x > 6060.
			and route[gate].y < -6100.
			and route[gate].y > -6141.
		):
			if pos.y > -5940.:
				dest = Vector2(6332., -5958.) - pos
			elif pos.y > -6060.:
				dest = Vector2(6334., -6081.) - pos
		dest = (
			club.automatic(self, dest)
			if club.is_tour(self)
			else marine_traffic.route_target(pos, dest, speed, clock)
		)
		var diff = angle_difference(yaw, atan2(dest.x, -dest.y))
		turn = clamp(diff * 3, -1., 1.)
		accel = 1 if abs(diff) < .29 or speed < 8 else -1
		if club.is_tour(self):
			accel = club.guide.plan(self, dt, diff)
	if accel != 0 and not finished:
		racing = true
	if racing and not finished:
		elapsed += dt
	if finished:
		accel = 0
	# The recorded film and route pilot keep their authored timing. Live
	# input takes over immediately when the film or guide is released.
	var manual_jet = not (sail or autopilot or film_camera or flight or ferry_tour)
	var manual_sail = sail and not (autopilot or film_camera or flight or ferry_tour)
	if manual_sail and (tack_clock < .0 or not sailor.active):
		if not sailor.active:
			sailor.reset(self)
		tack_clock = clock - dt
	# The route clock and moving traffic advance once. Only the player's
	# local boat dynamics sample the moving surface in shorter intervals.
	# Keep the elapsed time exact when presentation or a controller stalls.
	var physics_frequency = 360. if manual_sail else 120.
	var substep_count = clampi(ceili(dt * physics_frequency - .00001), 1, 36) if manual_jet or manual_sail else 1
	var frame_end = clock
	var substep_time = dt / float(substep_count)
	var initial_hits = count
	for substep_index in substep_count:
		clock = frame_end - substep_time * (substep_count - substep_index - 1)
		simulate_craft(substep_time, manual_jet, accel, turn, braking, previous_speed, manual_sail)
		if manual_sail:
			sailor.advance(self, false)
		# Do not charge a second contact in a single input sample.
		if count != initial_hits:
			break
		previous_speed = speed
	clock = frame_end
	if club.live and club.tick(self, dt, previous_position):
		return
	if (not free or autopilot) and pos.distance_to(route[gate]) < 20 and not finished:
		split_times.reached(self)
		if gate < route.size() - 1:
			gate += 1
		else:
			finished = true
			if quay_route and split_times.achieved:
				quay_best = elapsed
				write_time("quay.txt", quay_best)
			if not quay_route and split_times.achieved:
				best = elapsed
				write_time("best.txt", best)
			autopilot = false


func simulate_craft(
	dt: float, manual_jet: bool, accel: float, turn: float, braking: bool, previous_speed: float, manual_sail: bool
):
	var jet_displacement = Vector2.ZERO
	if manual_jet:
		jet_displacement = jet_dynamics.move_jet(self, dt, accel, turn, braking)
	else:
		jet_dynamics.release()
		if not compensate_position and not manual_sail:
			position_error = Vector2.ZERO
	if sail and not finished:
		trim = clamp(trim + accel * dt * .8, 0., 1.)
		var d0 = Vector2(sin(yaw), -cos(yaw))
		gust = sea_state() * (1. + .18 * sin(.45 * clock + pos.x * .005) + .10 * cos(.87 * clock + pos.y * .008))
		var apparent = winddir * 11.5 * gust - d0 * speed
		var a = acos(clamp(-winddir.dot(d0), -1., 1.))
		var optimal = sheet_angle(a)
		var power = smoothstep(.57, 1.19, a) * (.58 + .42 * sin(a)) * (1. - .88 * abs(optimal - trim))
		windforce = power * gust
		var target = clamp((9. + apparent.length() * .32) * windforce * sailor.drag(), 0., 21.)
		if braking or not racing:
			target = 0.
		var resistance = 4.2
		if not braking and racing:
			resistance = 2.79 if sailor.kind == 2 else 3.31
		if manual_sail and not braking and racing:
			resistance = sailor.planing_drag(resistance, self)
		speed = move_toward(speed, target, dt * (2.3 if target > speed else resistance))
		drift = drift.lerp(winddir * gust * .58 if racing and not braking else Vector2.ZERO, dt)
	elif manual_jet:
		pass
	elif club.is_tour(self):
		speed = club.guide.value
	elif braking or finished:
		speed = move_toward(speed, 0, dt * 19.)
	elif accel != 0:
		speed = move_toward(speed, film_speed_limit if accel > 0 else -5., dt * (10. if accel > 0 else 13.))
	else:
		speed = move_toward(speed, 0, dt * 3.5)
	if sail:
		var steering_velocity = sailor.steering(self, turn, braking or finished, dt)
		yaw += steering_velocity * dt
		bank = lerpf(bank, -steering_velocity * speed * .0151, 1. - exp(-dt * 6.83))
	elif not manual_jet:
		yaw += turn * dt * (1.72 - .73 * abs(speed) / 28.)
		bank = lerp(bank, -turn * speed * .019, min(1., dt * 5.))
	var d = Vector2(sin(yaw), -cos(yaw))
	var step_displacement = (jet_displacement + drift * dt) if manual_jet else (d * speed + drift) * dt
	if manual_jet or manual_sail or compensate_position:
		step_displacement += position_error
	var next = pos + step_displacement
	if manual_jet or manual_sail or compensate_position:
		position_error = step_displacement - (next - pos)
	var wh = wave(pos)
	if fly == 0 and wh > .256 and wh < last_wave and speed > 12 and not sail:
		# A low swell rolls under the hull. Launch only when the moving hull
		# clears a crest, with the take-off speed set by the previous trim.
		var takeoff_speed = clampf((wh - .235) * .5 + .066 + maxf(0., hull_pitch) * .38, .063, .166)
		if takeoff_speed > .095:
			vy = maxf(vy, speed * takeoff_speed)
	last_wave = wh
	var contact = wave(next)
	var beam_axis = Vector2(-d.y, d.x) * .55
	var fore = wave(next + d * 1.12)
	var stern = wave(next - d * 1.12)
	var slope = atan2(fore - stern, 2.24)
	var roll = atan2(wave(next + beam_axis) - wave(next - beam_axis), 1.1)
	var trim_angle = clampf(slope * .81 + jet_dynamics.bow_lift, -.18, .18)
	if vy > 0 or fly > 0:
		if fly == 0.:
			altitude = wh
		altitude += vy * dt - 4.905 * dt * dt
		vy -= 9.81 * dt
		fly = maxf(.001, altitude - contact)
		trim_angle = clampf(vy * .046, -.18, .22)
		var solved = manual_jet and jet_dynamics.grounded_at >= .0
		if solved or (vy <= 0. and altitude <= contact):
			var shock = clampf(-(jet_dynamics.strike_vy if solved else vy) * .23, .18, 1.2)
			fly = 0.
			vy = 0.
			splash = .32 * shock
			landing = Vector4(next.x, next.y, clock, shock)
			splash_entry = Vector4(d.x, d.y, maxf(.0, speed), bank + hull_roll)
			if solved:
				landing = Vector4(
					jet_dynamics.strike_position.x,
					jet_dynamics.strike_position.y,
					clock - dt + jet_dynamics.grounded_at,
					shock
				)
				splash_entry.z = maxf(.0, jet_dynamics.strike_speed)
				splash += jet_dynamics.grounded_at
			spring_velocity = 1.93 * shock
			if manual_jet:
				gamepad.pulse(shock)
	var response = 1. - exp(-dt * 10.4)
	hull_pitch = lerpf(hull_pitch, trim_angle, response)
	hull_roll = lerpf(hull_roll, clampf(roll * .63, -.17, .17) if fly == 0. else 0., response)
	spring_velocity += (-122. * compression - 13. * spring_velocity) * dt
	compression = clampf(compression + spring_velocity * dt, -.03, .105)
	splash = max(0., splash - dt)
	var f = next - ferry
	if safe(next) and not near_hull(next) and (abs(f.dot(fh)) > 13.89 or abs(f.cross(fh)) > 6.036):
		pos = next
	else:
		position_error = Vector2.ZERO
		speed = -speed * .18
		say("Obstacle   /   Turn or press Backspace")
		count += 1
	jet_dynamics.integrate(self, dt, accel, turn, braking, previous_speed)


#endregion

#region Camera and rider presentation


func view():
	if (mode != 1 or orbit or flight) and (glance != Vector2.ZERO or scanning != 0 or looking_down):
		rest_eyes()
		glance = Vector2.ZERO
	if close_camera and (not orbit or aerial_view or flight or ferry_tour):
		close_camera = false
		tracking_camera = false
	set_water_quality(ferry_tour or quay_traffic or not lighting_override.is_empty())
	if ferry_local and not flight and not local_ferry.visible:
		local_ferry.show()
		pass_ferry(0.)
	update_train(clock)
	rock_boats()
	var d = Vector2(sin(yaw), -cos(yaw))
	var dir = point(d, 0)
	var h = wave(pos)
	var pitch = hull_pitch
	jet.position = point(pos, h - .078 + fly - compression * .49)
	jet.rotation = Vector3(pitch + speed * .002, -yaw, bank + hull_roll)
	jet.visible = not sail

	board.visible = sail
	board.position = point(pos, h - .033 + .048 * smoothstep(1., 11., speed) + fly)
	board.rotation = Vector3(pitch + .026 * smoothstep(3., 14., speed), -yaw, bank * .45 + hull_roll)
	# A tour borrows the world transform and time. The hidden rider must
	# remain at the original instant, including the straps, hair and springs.
	if not flight:
		if sail:
			sailor.advance(self)
			board.rotation.z += sailor.heel
			# A hard chine rises as it rolls onto the narrow planing patch.
			board.position.y += smoothstep(4., 13., speed) * .089 * absf(board.rotation.z)
		else:
			sailor.active = false
		jet_dynamics.pose(self)
	rider_cockpit.update(self)
	tailoring.portrait_light(self)
	if not flight:
		animate_pilot()
	boat.position = point(ferry, wave(ferry))
	boat.rotation.y = -atan2(fh.x, -fh.y)
	buoys.visible = not free and not finished
	buoys.position = point(route[gate], .2)
	var toward = route[gate] - route[gate - 1]
	buoys.rotation.y = -atan2(toward.x, -toward.y)
	tour_daylight()
	water.set_shader_parameter("board_blend", 1. if sail else 0.)
	record_wake()
	spray_system.feed(
		clock,
		point(pos, h),
		d,
		speed,
		bank,
		fly,
		splash,
		sail,
		(.45 if dusk else 1.) * (1. - .37 * storm),
		flight or ferry_tour,
		trail_reset,
		hull_pitch,
		winddir * sea_state(),
		board.rotation.z,
		hull_roll,
		wake_drive[0].x
	)
	spray_fan.emit_rail(self, h)
	sea.position = point(pos, 0)
	water.set_shader_parameter("clock", clock)
	water.set_shader_parameter("breeze", sea_state())
	water.set_shader_parameter("boat", pos)
	water.set_shader_parameter("heading", d)
	water.set_shader_parameter("landing", landing)
	water.set_shader_parameter("impact_frame", splash_entry)
	water.set_shader_parameter("lift", fly)
	if not full_water:
		water.set_shader_parameter("pump_motion", wake_drive[0])
	water.set_shader_parameter("heel", board.rotation.z if sail else bank + hull_roll)
	water.set_shader_parameter(
		"throttle", clamp(speed / 18., 0., 1.) * (1. - smoothstep(.018, .16, fly)) * (.39 if sail else 1.)
	)
	water.set_shader_parameter("ferry", Vector4(ferry.x, ferry.y, fh.x, fh.y))
	if not flight and not ferry_tour:
		cam.near = .016 if (mode == 1 and not orbit) or close_camera else .09
	cam.fov = 58. + speed * .28
	if mode == 4:
		# A low, close camera with a steady horizon. The sail-side change
		# spans the entire turn, independent of the much faster rig flip.
		var across = Vector3(cos(yaw), 0., sin(yaw))
		var focus = point(pos, h * .81 + fly * .918)
		if sail:
			var arc = smoothstep(.061, .939, sailor.phase)
			var side = sailor.side * (1. - 2. * arc)
			var mid = sin(arc * PI)
			# During a tack, hold the old rail until both hands reach the
			# mast. This clears the sightline during the forward crossover.
			var bow = .0
			if sailor.kind == 1:
				bow = pow(maxf(.0, sin(PI * sailor.phase)), 1.914)
			var rail = side * 1.071 + 1.176 * sailor.side * bow
			cam.position = (
				focus
				+ across * rail
				- dir * (3.087 + speed * .014 + .28 * mid - .417 * bow)
				+ Vector3.UP * (1.46 + .329 * mid + .317 * bow)
			)
			cam.fov = 48.2 + speed * .217 + 2.14 * mid
			cam.look_at(
				focus + across * (rail * .154) + dir * (.116 + .21 * bow) + Vector3.UP * (.933 - .052 * bow)
			)
		else:
			var arm = 1.046 + .294 * jet_dynamics.roll_in
			cam.position = (
				focus
				+ across * arm
				- dir * (2.285 + speed * .013)
				+ Vector3.UP * (1.518 + .129 * jet_dynamics.stand)
			)
			cam.fov = 48.4 + absf(speed) * .204
			cam.look_at(focus + dir * .149 + across * .048 + Vector3.UP * .84)
	elif mode == 3:
		cam.fov = 53.
		cam.position = point(pos, 3.45) - dir * 16.
		cam.look_at(cam.position + dir * 42. + Vector3.UP * 5.6)
	elif mode == 1:
		cam.fov = 80. if sail else 80.
		if sail:
			# Ease the horizon separately from the head and follow the hands
			# around the mast. Stay on one continuous arc even through ±pi.
			var work = sailor.sight()
			var across = Basis(Vector3.UP, work.x)
			var yawed = Basis(Vector3.UP, -yaw) * across
			var dip = smoothstep(.0, .842, -glance.y)
			var relief = across * Vector3(.014 * tack, .011, .024)
			var rig_eye = mast.transform.affine_inverse() * (sports[1].eyes + relief)
			var rig_space = Vector2(rig_eye.x, minf(.0, rig_eye.z)).length()
			var forward = smoothstep(.138, .409, rig_space)
			relief += Basis(Vector3.UP, sailor.lumbar.y) * Vector3(.0, .051 - .03 * forward, -.178 * forward) * dip
			cam.position = board.to_global(sports[1].eyes + relief)
			cam.look_at(cam.position - yawed.z - Vector3.UP * (work.y - .31 * pitch))
		else:
			var rider_eye = sports[0].eyes
			# The eye relief follows the upper torso with damped pitch and roll.
			var dip = smoothstep(.022, .835, -glance.y)
			var lean = maxf(dip, smoothstep(.29, 1.28, absf(glance.x)))
			var corner = smoothstep(.026, .224, absf(rider_eye.x))
			var stand = maxf(jet_dynamics.stand, smoothstep(.02, .334, fly))
			# Helmet camera with separate suspension for bank and heave. Aft relief keeps
			# the nearer wrist in frame on loaded turns. Forward relief allows a manual
			# look down at the moving controls and out towards the rails.
			var stabilised = Vector3(
				rider_eye.x * .429,
				1.398 + .413 * (rider_eye.y - 1.384) - .008 * corner + .011 * stand,
				.052 + .318 * (rider_eye.z + .13) + .016 * corner - .007 * stand
			)
			var helmet = Vector3(
				rider_eye.x * .897, 1.439 + .729 * (rider_eye.y - 1.384), rider_eye.z * .861 - .117
			)
			var camera_mount = stabilised.lerp(helmet, lean)
			cam.fov = lerpf(75.8 + 1.84 * corner, 83., lean)
			cam.position = jet.to_global(camera_mount)
			cam.look_at(
				cam.position + dir * 12 - Vector3.UP * (lerpf(3.99, 4.63, lean) - pitch * 5.41 + .126 * corner)
			)
			var cockpit = cam.to_local(jet.to_global(Vector3(.0, 1.082, -.612)))
			var steady = clampf(atan2(-cockpit.x, -cockpit.z) * .621, -.297, .297)
			cam.basis = Basis(Vector3.UP, steady) * cam.basis
		if glance != Vector2.ZERO:
			var aft = cam.basis.z
			var look_pitch = clampf(asin(clampf(aft.y, -1., 1.)) - glance.y, -1.242, 1.528)
			var look_yaw = atan2(aft.x, aft.z) + glance.x
			cam.basis = Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, -look_pitch)
	elif mode == 2:
		cam.position = point(pos, 29.) - dir * 48
		cam.look_at(point(pos, 0) + dir * 32)
	else:
		cam.position = (
			point(pos, (2.99 if sail else 1.94) + h * .49 + fly * .8)
			- dir * ((6.47 if sail else 4.12) + speed * .018)
		)
		cam.fov = 57.6 + absf(speed) * .23
		cam.look_at(point(pos, (2.264 if sail else .68) + h * .46 + fly * .65) + dir * (2.67 if sail else 3.85))
	if not sail and not flight:
		var visor_offset = Vector3.ZERO
		if mode == 1 and not orbit:
			var eye_frame: Vector3 = jet.to_local(cam.global_position) - sports[0].eyes
			var eye_depth = maxf(.0, eye_frame.z + .021)
			var eye_blend = smoothstep(.0, .141, eye_depth)
			visor_offset = Vector3(.73 * eye_frame.x, eye_frame.y * .77, eye_depth) * eye_blend
		sports[0].eye_relief(visor_offset)
	var camera_bank = bank * (.203 if mode == 1 and not sail else .12)
	var sport_chase = (
		mode == 0 and not orbit and not flight and not ferry_tour and pursuit.toggle and not film_camera
	)
	if not sport_chase:
		pursuit.cut()
	if tracking_camera:
		athlete_camera()
	elif orbit:
		var target = point(pos, (1.92 if sail else .82) + h * .52 + fly * .65)
		var bearing = azimuth - (aerial_heading if aerial_view else yaw)
		if aerial_view:
			target = point(pos, .65)
		if close_camera:
			var aim = portrait_anchor(sports[int(sail)].parts.Head.global_transform)
			target = aim.origin
			cam.position = target + radius * aim.basis.z
		else:
			cam.position = (
				target
				+ radius * Vector3(sin(bearing) * cos(elevation), sin(elevation), cos(bearing) * cos(elevation))
			)
		cam.position.y = max(.55, cam.position.y)
		cam.look_at(target)
		cam.fov = (58. if aerial_view == 1 else 64.) if aerial_view else (34. if close_camera else 46.)
	elif sport_chase:
		pursuit.apply(self, h)
	else:
		cam.rotate_object_local(Vector3.BACK, camera_bank)
	if club.enabled:
		club.place(self)
	tidal_inlets.refresh(pos)
	configure_lens()
	rain.adjust(self)
	# The first-person mask avoids a headless reflection.
	reflected.cull_mask = 5 if (mode == 1 and not orbit) or ferry_tour or flight else 13
	reflected.fov = cam.fov
	reflected.position = cam.position * Vector3(1, -1, 1)
	reflected.look_at(reflected.position - cam.global_basis.z * Vector3(1, -1, 1))
	if not orbit and not club.lookout.active:
		reflected.rotate_object_local(Vector3.BACK, -pursuit.roll_out if sport_chase else -camera_bank)
	if not flight and not ferry_tour:
		crop_mirror()
	lens_effects.tick(self)


func start_ride(on_board: bool):
	if flight:
		stop_flight()
	reset()
	spawn(25 if on_board else 6)
	sail = on_board
	free = true
	racing = true
	course_ok = false
	mode = 0
	photo = false
	orbit = false
	ui.visible = true
	audio.stream_paused = false
	wind = 1.
	weather = 0
	storm = 0.
	clock = 1.6
	lighting(false)
	yaw = .29 if sail else 1.45
	speed = 7. if sail else 18.
	trim = .71
	count = 0
	spray_system.clear_trail()
	maritime(0.)
	view()
	say("MANLY  /  WINDSURF" if sail else "HARBOUR BRIDGE  /  JET")


#endregion

#region Frame loop and interface


func _process(dt):
	if exiting:
		return
	var waking = backgrounded
	set_backgrounded(window_minimized())
	if backgrounded or waking:
		return
	if ferry_tour:
		ferry_player.step(self, dt)
		return
	if flight:
		if not filmhold:
			flight_t += dt
		if flight_t >= (AERIAL_REEL.LENGTH if flight_reel else 321.):
			stop_flight()
		elif flight_reel:
			set_flyover_time(flight_t)
		else:
			update_flight(flight_t)
		return
	var event_paused = club.stage(self, dt) if club.enabled else false
	if not paused and not event_paused:
		advance_frame(dt)
	scan_eyes(minf(dt, .05))
	view()
	motor()
	ui.queue_redraw()


var ink = Color("081b2eea")
var mint = Color("68f8d4")
var pale = Color("bcd6e6")
var orange = Color("ff7644")
var places = [
	"Darling Harbour",
	"King Street Wharf",
	"Barangaroo",
	"Barangaroo Reserve",
	"Walsh Bay",
	"Dawes Point",
	"Harbour Bridge",
	"Sydney Cove",
	"The Rocks",
	"Circular Quay",
	"Bennelong Point",
	"Opera House",
	"Farm Cove",
	"Fort Denison",
	"Garden Island",
	"Athol Bay",
	"Bradleys Head",
	"Chowder Bay",
	"Middle Head",
	"Sydney Heads",
	"North Harbour",
	"North Head",
	"Little Manly",
	"Manly Cove",
	"Manly Wharf"
]


func label(txt, x, y, sz = 18, col = Color.WHITE, center = false):
	var v = Vector2(x, y)
	if center:
		v.x -= custom.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * .5
	ui.draw_string(custom, v, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func panel(rect, col = Color("081b2eea"), r = 12):
	var st = StyleBoxFlat.new()
	st.bg_color = col
	st.set_corner_radius_all(r)
	st.anti_aliasing = true
	ui.draw_style_box(st, rect)


func advance_frame(dt):
	# A 15 Hz GPU should not make every second of the race cost 1.33 s.
	# Subdivide longer presentation frames when someone is driving, retaining
	# a bounded catch-up for breakpoints, shader stalls, sleep and focus loss.
	var t = clampf(dt, .0, .1)
	if t <= .044:
		advance(t)
		return
	var count_steps = ceili(t * 28.)
	for i in count_steps:
		advance(t / count_steps)


func stamp(t):
	var ticks = roundi(maxf(.0, t) * 100.)
	return "%02d:%02d.%02d" % [ticks / 6000, (ticks / 100) % 60, ticks % 100]


var instruments = preload("res://scripts/ui/helm.gd").new()
var club = preload("res://scripts/events/club.gd").new()


func hud():
	if ferry_tour:
		draw_tour_chart()
		return
	instruments.draw(self)


var fabric = []


func rig():
	add_child(board)
	board.add_child(mast)
	mast.position = sailor.FOOT
	board_mesh = tailoring.equipment(board, "Carve", "deck262")
	foot_straps = tailoring.equipment(board, "Footstraps", "loops262")
	tailoring.equipment(mast, "Spar", "spar263")
	for piece in ["sail263", "battens263"]:
		var material = ShaderMaterial.new()
		material.shader = (
			preload("res://shaders/fabric.gdshader")
			if piece == "sail263"
			else preload("res://shaders/battens.gdshader")
		)
		if piece == "sail263":
			for key in tailoring.fabrics:
				material.set_shader_parameter(key, tailoring.fabrics[key])
			var sail_paint = Image.create_from_data(
				1024,
				2048,
				false,
				Image.FORMAT_RGB8,
				FileAccess.get_file_as_bytes(tailoring.path.call("dye481.bin"))
			)
			sail_paint.generate_mipmaps()
			material.set_shader_parameter("sail_graphics", ImageTexture.create_from_image(sail_paint))
			material.set_shader_parameter("daylight", skies[int(dusk)])
			material.set_shader_parameter("dusk", float(dusk))
		fabric.append(material)
		var surface = tailoring.part(mast, "Laminate" if piece == "sail263" else "Battens", piece, material)
		surface.extra_cull_margin = .3
	athlete(board, "Surfer")


#endregion

#region Window lifecycle and audio shutdown


func _exit_tree():
	if menu_frame_limit >= 0:
		Engine.max_fps = menu_frame_limit
	soundscape.remove()
	if is_instance_valid(tour_audio):
		tour_audio.stop()
		tour_audio.stream = null
	if is_instance_valid(audio):
		audio.stop()
		audio.stream = null
	# The last frame can queue Metal work after the quit request. This also
	# covers an engine-driven shutdown which skips the normal input handler.
	drain_render_queue()


func _notification(what):
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT]:
		pointer_input.cancel()
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		gamepad.foreground(false)
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		gamepad.foreground(true)
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		rest_eyes()
		# Keep a manual ride from running away while switching apps.
		if (
			is_node_ready()
			and not exiting
			and club.active(self)
			and club.screen == "ride"
			and not paused
			and not finished
			and not autopilot
			and not club.lookout.active
		):
			club.guide_page(self, 2 if gamepad.active else 0)
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and dragging_view:
		centre_view()
		if ferry_tour:
			update_ferry_tour(flight_t)
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		finish_app()


var tour_audio_started = -1000
# Preserve a stricter user frame cap. Only static panels need the lower rate.
var menu_frame_limit = -1


func update_frame_limit():
	if backgrounded or not RenderingServer.render_loop_enabled:
		return
	var static_panel = club.enabled and (club.credits.visible or club.screen in ["map", "help", "end"] or paused)
	static_panel = static_panel and not (flight or ferry_tour or film_camera or club.lookout.active)
	static_panel = static_panel or (ferry_tour and filmhold and not passenger_walk)
	if static_panel and menu_frame_limit < 0:
		menu_frame_limit = Engine.max_fps
		Engine.max_fps = mini(30, menu_frame_limit) if menu_frame_limit > 0 else 30
	elif not static_panel and menu_frame_limit >= 0:
		Engine.max_fps = menu_frame_limit
		menu_frame_limit = -1


var backgrounded = false
var prior_window_state = []


func window_minimized() -> bool:
	# Headless simulations have no window. A caller driving the renderer
	# manually owns the frame clock, even if its window is hidden.
	if DisplayServer.get_name() == "headless":
		return false
	if not backgrounded and not RenderingServer.render_loop_enabled:
		return false
	return get_window().mode == Window.MODE_MINIMIZED


func set_backgrounded(hidden: bool):
	if hidden == backgrounded:
		return
	if hidden:
		prior_window_state = [
			Engine.max_fps, RenderingServer.render_loop_enabled, audio.stream_paused, tour_audio.stream_paused
		]
		audio.stream_paused = true
		soundscape.silence(true)
		tour_audio.stream_paused = true
		RenderingServer.render_loop_enabled = false
		Engine.max_fps = 10
	else:
		Engine.max_fps = prior_window_state[0]
		RenderingServer.render_loop_enabled = prior_window_state[1]
		audio.stream_paused = prior_window_state[2]
		tour_audio.stream_paused = prior_window_state[3]
	backgrounded = hidden
	soundscape.silence(hidden or audio.stream_paused or flight or ferry_tour or paused)


static func idle_before_quit() -> void:
	pass


func finish_app():
	if exiting:
		return
	exiting = true
	set_backgrounded(false)
	soundscape.silence(true)
	var active = false
	for player in [audio, tour_audio]:
		if is_instance_valid(player) and (player.playing or player.stream_paused):
			active = true
			player.volume_db = -80
			player.stream_paused = false
	if active:
		# Give the mixer time to acquire just-started streams before releasing them.
		var mixer_deadline = maxi(tour_audio_started + 250, Time.get_ticks_msec() + 160)
		while Time.get_ticks_msec() < mixer_deadline:
			await get_tree().process_frame
		soundscape.finish()
		for player in [audio, tour_audio]:
			if is_instance_valid(player):
				player.stop()
				player.stream = null
		await get_tree().create_timer(.38, true, false, true).timeout
	drain_render_queue()
	get_tree().quit()


static func drain_render_queue() -> void:
	# A final low-priority job waits behind the engine's queued pipelines.
	# In Godot 4.5.1, entering exit_languages_threads() while that queue
	# still holds jobs can leave workers asleep. See Godot issue 126038.
	if DisplayServer.get_name() == "headless":
		return
	var fence = WorkerThreadPool.add_task(idle_before_quit, false, "Tideway quit")
	WorkerThreadPool.wait_for_task_completion(fence)


#endregion

#region Vessels, equipment and materials

var tour_surface
var kit = {}
var sports = []
var tailoring = preload("res://scripts/rider/sports.gd").new()


# Layer 4 includes displaced craft and articulated skin, without HUD, sea,
# billboard mist or the instrument panel. Keep glass-camera mask independent.
func mount_reflector(reflector_root: Node3D):
	for reflector_part in reflector_root.get_children():
		if reflector_part is MeshInstance3D and reflector_part.layers == 2:
			if reflector_part.mesh is ArrayMesh:
				reflector_part.layers = 10
		if reflector_part is Node3D and reflector_part.get_child_count():
			mount_reflector(reflector_part)


func gear_piece(root, group, id):
	var m = MeshInstance3D.new()
	m.mesh = kit[group]
	m.name = id
	m.layers = 2
	root.add_child(m)
	return m


func athlete(root, title):
	var person = preload("res://scripts/rider/rider.gd").new()
	person.attach(tailoring, self, root, title)
	sports.append(person)


func boom_height(z: float) -> float:
	# Width of the wishbone along the chord. The same curve is used for
	# the carbon tubing, standing reach and finger contact.
	var u = clampf((z - .115) / 1.785, .0, 1.)
	return .039 + .197 * pow(maxf(.0, sin(PI * pow(u, .706))), .597)


var board_mesh: MeshInstance3D
var foot_straps: MeshInstance3D


func fit_foot_straps():
	var a: Transform3D = sailor.steps[0]
	var b: Transform3D = sailor.steps[1]
	var first = Vector4(a.origin.x, a.origin.z, a.basis.z.x, a.basis.z.z)
	var second = Vector4(b.origin.x, b.origin.z, b.basis.z.x, b.basis.z.z)
	var pivot = Vector4(a.origin.y, a.basis.z.y, b.origin.y, b.basis.z.y)
	for piece in [board_mesh, foot_straps]:
		piece.set_instance_shader_parameter("right_boot", first)
		piece.set_instance_shader_parameter("left_boot", second)
		piece.set_instance_shader_parameter("boot_rotation", Vector4(pivot.z, pivot.w, pivot.x, pivot.y))
		waterfront.coast.imprint(piece, [&"right_boot", &"left_boot", &"boot_rotation"])


func animate_pilot():
	var seated_rider = sports[int(sail)]
	seated_rider.update(self)
	if sail:
		fit_foot_straps()
	else:
		var hip_anchor: Vector3 = seated_rider.balance_point
		var cushion_depth = clampf(.773 - hip_anchor.y, .0, .027)
		jet_hull.set_instance_shader_parameter(
			"seat_contact", Vector4(hip_anchor.x, hip_anchor.y, hip_anchor.z, cushion_depth)
		)
		var right_knee: Vector3 = seated_rider.contacts[0].knee
		var left_knee: Vector3 = seated_rider.contacts[1].knee
		jet_hull.set_instance_shader_parameter("right_leg", Vector4(right_knee.x, right_knee.y, right_knee.z, 1.))
		jet_hull.set_instance_shader_parameter("left_leg", Vector4(left_knee.x, left_knee.y, left_knee.z, 1.))
		waterfront.coast.imprint(jet_hull, [&"seat_contact", &"right_leg", &"left_leg"])


var moored = []


func anchorage():
	# Snapshot of the seeded fleet after clearing the combined set of gates.
	# Do not re-roll later moorings when one coastal cell changes.
	var fixed = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("tenders.json")))
	if fixed is Array and fixed.size() > 0:
		for item in fixed:
			var unit = Node3D.new()
			unit.name = "SwingAnchor"
			add_child(unit)
			unit.position = Vector3(item[0], .0, item[1])
			unit.scale = Vector3.ONE * item[3]
			unit.rotation.y = item[2]
			moored.append([unit, Vector2(item[0], item[1])])
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = 2453
	var sites = [
		Vector2(-1755, 488),
		Vector2(-1735, -300),
		Vector2(-1040, -721),
		Vector2(-802, -757),
		Vector2(1287, -1206),
		Vector2(2271, -1077),
		Vector2(4527, -2435),
		Vector2(5759, -5570),
		Vector2(6030, -5960),
		Vector2(6244, -5793),
		Vector2(6401, -6060)
	]
	for site in sites:
		for j in range(11):
			var x = site + Vector2(rng.randf_range(-141., 141.), rng.randf_range(-106., 106.))
			var good = true
			for i in range(1, route.size()):
				if Geometry2D.get_closest_point_to_segment(x, route[i - 1], route[i]).distance_to(x) < 74.:
					good = false
			for row in moored:
				if row[1].distance_to(x) < 43:
					good = false
			for i in 8:
				if not safe(x + Vector2(15, 0).rotated(i * PI / 4.)):
					good = false
			if not good:
				continue
			var yacht = gear_piece(self, "Sloop" + str(j % 2), "Mooring")
			yacht.layers = 1
			yacht.visibility_range_end = 1500
			yacht.scale = Vector3.ONE * rng.randf_range(.77, 1.18)
			yacht.rotation.y = rng.randf_range(-1.5, -.45)
			yacht.position = point(x, 0)
			moored.append([yacht, x])
	for k in range(245):
		var x = Vector2(rng.randf_range(-827., -545.), rng.randf_range(-1353., -919.))
		if x.distance_to(Vector2(-709, -1230)) < 24. or x.distance_to(Vector2(-747, -1363)) < 56.:
			continue
		var good = true
		for row in moored:
			if row[1].distance_to(x) < 34.:
				good = false
		for i in 8:
			if not safe(x + Vector2(14, 0).rotated(i * PI / 4.)):
				good = false
		if not good:
			continue
		var yacht = gear_piece(self, "Sloop" + str(k % 2), "Lavender")
		yacht.layers = 1
		yacht.visibility_range_end = 1690
		yacht.scale = Vector3.ONE * rng.randf_range(.83, 1.19)
		yacht.rotation.y = rng.randf_range(-.59, .42)
		yacht.position = point(x, 0)
		moored.append([yacht, x])
	# Keep RNG order and the same fleet. Berth the offshore group inside the bay.
	for berth_row in moored:
		# The new Midway deck now covers one old Lavender Bay mooring.
		if berth_row[1].distance_to(Vector2(-551.307, -919.932)) < .478:
			berth_row[1] = Vector2(-584.214, -900.956)
			berth_row[0].position = point(berth_row[1], .0)
		# Keep the Manly ferry channel clear. Two seeded moorings overlap it.
		if (
			berth_row[1].distance_to(Vector2(6121.83, -5977.32)) < .4
			or berth_row[1].distance_to(Vector2(6135.3, -6024.67)) < .4
		):
			var outer_bay = berth_row[1] + Vector2(108., 18.)
			for nearby_berth in moored:
				if nearby_berth[1].distance_to(outer_bay) < 20.:
					outer_bay.x -= 24.
			for nearby_mooring in manly_moorings:
				if Vector2(nearby_mooring[0], nearby_mooring[1]).distance_to(outer_bay) < 19.:
					outer_bay.x -= 20.
			if safe(outer_bay) and safe(outer_bay + Vector2(0., -22.)):
				berth_row[1] = outer_bay
				berth_row[0].position = point(outer_bay, 0.)
		if berth_row[1].distance_to(Vector2(4527, -2435)) < 182.:
			var slip_point = berth_row[1] + Vector2(-664, 621)
			if safe(slip_point) and safe(slip_point + Vector2(0, -22)):
				berth_row[1] = slip_point
				berth_row[0].position = point(slip_point, 0.)


var manly_moorings = [
	[6031.0, -6218.0, 1.02, 0.97],
	[6035.15, -6192.14, 1.77, 0.6],
	[6038.93, -6170.75, -0.34, 1.18],
	[6041.99, -6145.91, 2.75, 1.23],
	[6044.07, -6112.88, -0.78, 0.62],
	[6044.97, -6074.45, 2.56, 0.9],
	[6044.62, -6038.36, 0.01, 1.36],
	[6463.78, -6167.21, -0.72, 1.03],
	[6465.49, -6135.36, 2.4, 1.33],
	[6465.99, -6111.45, 0.24, 0.72],
	[6479.54, -6089.88, 1.05, 0.75],
	[6463.29, -6062.91, 1.74, 1.34],
	[6460.33, -6027.75, -0.32, 0.98],
	[6456.62, -5989.14, 2.74, 0.59],
	[6365.73, -6171.77, 1.98, 0.86],
	[6363.43, -6134.83, -0.49, 0.64],
	[6360.2, -6105.41, 2.81, 1.26],
	[6356.31, -6082.96, -0.73, 1.14],
	[6352.13, -6060.55, 2.42, 0.59],
	[6348.03, -6031.2, 0.22, 1.01],
	[6344.38, -5994.31, 1.08, 1.33],
	[6405.98, -6177.93, 2.23, 1.13],
	[6386.78, -6139.33, 0.47, 1.27],
	[6397.78, -6104.1, 0.81, 0.65],
	[6394.34, -6077.06, 1.95, 0.85],
	[6391.77, -6055.48, -0.47, 1.36],
	[6390.3, -6031.62, 2.8, 0.87],
	[6390.06, -5999.84, -0.74, 0.63],
	[6444.4, -6181.66, -0.61, 0.76],
	[6442.17, -6145.63, 2.83, 0.71],
	[6441.09, -6107.18, -0.65, 1.32],
	[6441.25, -6074.08, 2.26, 1.04],
	[6442.66, -6049.18, 0.44, 0.58],
	[6445.17, -6027.8, 0.84, 1.12]
]
var docked_hulls = [
	[-422.3, 76.5, -1.3908, 157., 19.],
	[772.8, 948.3, -1.1688, 116.4, 17.0],
	[664.6, 1191.4, 1.9728, 74.6, 10.3],
	[871.7, 712.1, -1.1688, 74.6, 10.3],
	[1133.3, 264.6, -1.2070, 60.0, 8.4]
]


func near_hull(x):
	var hull_limit = (
		5
		if x.x > 540.
		else (
			1
			if (
				x.x < -395.
				and x.x > -480.
				and x.y > -85.
				and x.y < 240.
				and has_node("Liner014")
				and get_node("Liner014").visible
			)
			else 0
		)
	)
	if hull_limit > 0:
		for docked_hull in docked_hulls.slice(1 if hull_limit == 5 else 0, hull_limit):
			var hull_offset = (x - Vector2(docked_hull[0], docked_hull[1])).rotated(-docked_hull[2]).abs()
			if hull_offset.x < docked_hull[3] and hull_offset.y < docked_hull[4]:
				return true
	if city_berths.meets(x) or train_service.blocked(x):
		return true
	if marine_traffic.meets(x):
		return true
	if quay_obstacles(x):
		return true
	if hits_vessel(x):
		return true
	# Robertsons Point and its landing are now in the quarter-metre mask.
	if x.distance_squared_to(Vector2(2121., -585.)) < 285.:
		var cruiser_offset = (x - Vector2(2121., -585.)).rotated(-.4)
		if absf(cruiser_offset.x) < 16.1 and absf(cruiser_offset.y) < 5.95:
			return true
	if (
		Geometry2D.get_closest_point_to_segment(x, Vector2(2908.5, -355), Vector2(2897, -373)).distance_squared_to(
			x
		)
		< 4.84
	):
		return true
	if (
		x.distance_squared_to(Vector2(1640.43, -893.98)) < 8.5
		or x.distance_squared_to(Vector2(2908.88, -353.61)) < 8.25
	):
		return true
	if x.x > 4350. and x.x < 5700. and x.y > -2900. and x.y < -1300.:
		for passage_marker in passage_markers:
			if x.distance_squared_to(passage_marker) < 7.29:
				return true
		for marker_pile in marker_piles:
			if x.distance_squared_to(marker_pile) < 16.:
				return true
		var crossing_offset = x - passage_centre
		if abs(crossing_offset.dot(passage_axis)) < 19.25 and abs(crossing_offset.cross(passage_axis)) < 6.35:
			return true
	if ferry_local and in_ferry(x, ferry_centre, ferry_heading, 1.82):
		return true
	if in_manly(x):
		return true
	if x.x > 6010. and x.x < 6500. and x.y > -6255. and x.y < -5940.:
		for manly_berth in manly_moorings:
			var mooring_offset = (x - Vector2(manly_berth[0], manly_berth[1])).rotated(manly_berth[2]).abs()
			if mooring_offset.x < 2.2 * manly_berth[3] + .98 and mooring_offset.y < 6.2 * manly_berth[3] + .98:
				return true
	if near_luna_park(x):
		return true
	for row in docks:
		var delta = (x - row[0]).rotated(-row[2]).abs()
		if delta.x < row[1].x and delta.y < row[1].y:
			return true
	for j in vessels.size():
		var gap = x - Vector2(positions[j].x, positions[j].y)
		if gap.length_squared() > 98.:
			continue
		var d = Vector2(positions[j].z, positions[j].w)
		if (
			absf(gap.cross(d)) < marine_traffic.services.BEAM[5 + j] + .89
			and absf(gap.dot(d)) < marine_traffic.services.LENGTH[5 + j] + 1.
		):
			return true
	for row in moored:
		if row[1].distance_squared_to(x) > 85.:
			continue
		var p = row[0].to_local(point(x, 0))
		if abs(p.x) < 2.65 and abs(p.z) < 6.45:
			return true
	return false


func rock_boats():
	for j in charters.size():
		if docks[j][0].distance_squared_to(pos) > 1100000.:
			continue
		charters[j].position.y = .41 * wave(docks[j][0]) + .024 * sin(1.16 * clock + j)
	for row in moored:
		var x = row[1]
		if x.distance_squared_to(pos) > 1050000.:
			continue
		var yacht = row[0]
		yacht.position.y = wave(x) * .54
		yacht.rotation.x = .023 * sin(x.y + clock * .86)
		yacht.rotation.z = .047 * cos(x.x + clock * 1.56)


var film_traffic = preload("res://scripts/scene/crossings.gd").new()
var marine_traffic = preload("res://scripts/traffic/shipping.gd").new()
var vessels = []
var lanes = [
	Vector4(-1470, 510, 26, 165),
	Vector4(1040, -422, 192, 32),
	Vector4(2880, -25, 350, 60),
	Vector4(5970, -5370, 31, 165)
]
var positions = PackedVector4Array()
var weather = 0
var storm = 0.
var rain = preload("res://scripts/water/shower.gd").new()


func launch():
	for i in lanes.size():
		var hull = film_traffic.visual(self, marine_traffic.services.body(i + 5))
		vessels.append(hull)
		positions.append(Vector4.ZERO)
	marine_traffic.install(self, asset_path, lanes)
	city_berths.install(self)
	seagulls.install(self)
	train_service.install(self)
	marine_traffic.services.install(self, marine_traffic)
	rain.setup(self)


func maritime(dt):
	if moored_cruiser != null:
		moored_cruiser.position.y = .097 * sin(1.42 * clock)
		moored_cruiser.rotation = Vector3(
			.021 * cos(clock * 1.32), -1.97 + .037 * sin(clock * .18), .033 * sin(clock * 1.74)
		)
	if lighting_override.is_empty():
		storm = move_toward(storm, [0., .5, 1.][weather], dt * .133)
		env.sky.sky_material.set_shader_parameter("cloud", storm)
		sun.light_energy = (2.35 if dusk else 2.18) * (1. - .86 * storm)
		env.fog_density = (.00019 if dusk else .000035) + storm * storm * .0011
		env.fog_light_color = (Color("efaf88") if dusk else Color("94b1ce")).lerp(Color("738796"), storm)
		env.adjustment_saturation = (1.06 if dusk else 1.163) - .273 * storm
	for i in vessels.size():
		var lane = lanes[i]
		var t = clock * [.035, .034, .023, .027][i] + i * 1.6
		var dir = Vector2(lane.z * cos(t), -lane.w * sin(t)).normalized()
		var at = Vector2(lane.x + lane.z * sin(t), lane.y + lane.w * cos(t))
		positions[i] = Vector4(at.x, at.y, dir.x, dir.y)
		vessels[i].position = point(at, .057 * sin(clock * 1.459 + i) + .012 * sin(clock * 2.72 - i))
		var roll = (.016 + .008 * sin(clock * .49)) * sin(clock * 1.63 + i)
		if i == 1:
			roll -= .096 * tanh(4.83 * dir.cross(winddir))
		vessels[i].rotation = Vector3(.018 * sin(clock * 1.51 + i), atan2(dir.x, dir.y), roll)
	water.set_shader_parameter("traffic", positions)
	marine_traffic.update(clock, water, ferry_tour, flight and not flight_reel, pos)
	vessel_contacts.read(self)


func sea_state():
	if not lighting_override.is_empty():
		return minf(2.25, wind * lighting_override.water.breeze)
	return minf(2.25, wind * (1. + storm * (.66 + .11 * sin(clock * .39))))


#endregion

#region Aerial tours

# Aerial tour keyframes. Each pair stores eye, aim and vertical field of view.
var flight = false
var filmhold = false
var flight_t = 0.
var saved_flight = []


func flight_section(t):
	var j = 0
	while j + 1 < TourPath.FLIGHT.size() and t >= TourPath.FLIGHT[j + 1][0]:
		j += 1
	return j


func update_flight(t):
	var j = flight_section(t)
	var row = TourPath.FLIGHT[j]
	var flight_end = TourPath.FLIGHT[j + 1][0] if j + 1 < TourPath.FLIGHT.size() else 321.
	var a = clampf((t - row[0]) / (flight_end - row[0]), 0., 1.)
	var p = []
	for k in 7:
		p.append(lerpf(row[1][k], row[2][k], a))
	var eye = Vector3(p[0], p[1], p[2])
	var look = Vector3(p[3], p[4], p[5])
	var use_sunset = j in [4, 5, 6, 14, 15, 21]
	if dusk != use_sunset or not env.sky.sky_material.get_shader_parameter("air"):
		lighting(use_sunset)
		env.sky.sky_material.set_shader_parameter("air", true)
		env.sky.sky_material.set_shader_parameter("skytex", air_light)
		for skin in skins:
			skin.set_shader_parameter("skyline", air_light)
	clock = t
	animate_passage(t)
	pos = Vector2(eye.x, eye.z)
	yaw = 0.
	bank = 0.
	weather = 0
	storm = 0.
	speed = 0.
	free = true
	ferry = (
		Vector2(-705. + fmod(16. * t + 512., 660.), -384.)
		if j in [10, 11]
		else Vector2(-705. + fmod(16. * t, 660.), -384.)
	)
	fh = Vector2(1., 0.)
	maritime(0.)
	view()
	jet.hide()
	board.hide()
	water.set_shader_parameter("boat", Vector2(10000, 10000))
	cam.position = eye
	cam.near = .42
	cam.fov = p[6]
	tree_groves.focus(p[6] < 26.)
	cam.look_at(look)
	reflected.fov = p[6]
	reflected.position = eye * Vector3(1, -1, 1)
	reflected.look_at(look * Vector3(1, -1, 1))
	crop_mirror()
	sun.rotation_degrees = Vector3(-7., -71., 0.) if use_sunset else Vector3(-12., -62., 0.)
	sun.light_color = Color("ffca9b") if not use_sunset else Color("ffad68")
	sun.light_energy = 1.92
	env.fog_density = .000046
	env.fog_light_color = Color("95aed1")
	env.ambient_light_energy = .43
	env.adjustment_saturation = 1.24
	env.adjustment_contrast = 1.16
	env.tonemap_exposure = .73 if not use_sunset else .55
	tour_daylight()


func start_flight():
	if close_camera:
		toggle_close_camera()
	saved_lighting = lighting_override
	reset_lighting()
	if ferry_local:
		local_ferry.hide()
		water.set_shader_parameter("local_ferry_speed", 0.)
	saved_flight = [
		pos,
		yaw,
		clock,
		speed,
		bank,
		free,
		weather,
		storm,
		dusk,
		orbit,
		photo,
		paused,
		mode,
		audio.stream_paused,
		ui.visible,
		ferry,
		fh,
		records.duplicate(),
		wake_path.duplicate(),
		tack,
		tack_clock,
		wind,
		landing,
		splash_entry
	]
	records = []
	landing = Vector4(.0, .0, -10., .0)
	flight = true
	filmhold = false
	flight_t = 0.
	orbit = false
	photo = true
	mode = 0
	paused = false
	ui.hide()
	audio.stream_paused = true
	soundscape.silence(true)


func stop_flight(ride = false):
	flight_reel = false
	tree_groves.focus(false)
	mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sea.show()
	passenger_walk = false
	window_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	centre_view()
	ferry_tour = false
	env.sky.sky_material.set_shader_parameter("ferry_passage", 0.)
	water.set_shader_parameter("stern_view", 0.)
	water.set_shader_parameter("manly_approach", 0.)
	env.sky.sky_material.set_shader_parameter("manly_approach", 0.)
	for cafe_material in cafe_materials:
		cafe_material.set_shader_parameter("backlight_gain", 0.)
	if tour_audio.is_inside_tree():
		tour_audio.stop()
		tour_audio.stream = null
	tour_overlay.hide()
	quayfleet.hide()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	ferry_deck.hide()
	env.sky.sky_material.set_shader_parameter("ferry_view", false)
	tour_boat.hide()
	tour_victor.hide()
	tour_friendship.show()
	boat.show()
	water.set_shader_parameter("cruise", 0.)
	cam.near = .09
	flight = false
	pos = saved_flight[0]
	yaw = saved_flight[1]
	clock = saved_flight[2]
	animate_passage(clock + passage_offset)
	speed = saved_flight[3]
	bank = saved_flight[4]
	free = saved_flight[5]
	weather = saved_flight[6]
	storm = saved_flight[7]
	lighting(saved_flight[8])
	orbit = saved_flight[9]
	photo = saved_flight[10]
	paused = saved_flight[11]
	mode = saved_flight[12]
	cam.near = .09
	audio.stream_paused = saved_flight[13]
	ui.visible = saved_flight[14]
	ferry = saved_flight[15]
	fh = saved_flight[16]
	records = saved_flight[17]
	wake_path = saved_flight[18]
	tack = saved_flight[19]
	tack_clock = saved_flight[20]
	wind = saved_flight[21]
	landing = saved_flight[22]
	splash_entry = saved_flight[23]
	if not ride and not saved_lighting.is_empty():
		apply_lighting(saved_lighting)
	saved_lighting = {}
	if ride:
		reset()
		mode = 0
		orbit = false
		free = true
		course_ok = false
		pos = Vector2(-709, -1230)
		yaw = 2.75
		say("Lavender Bay   /   Free ride")
	maritime(0.)
	view()


var harbour_bridge = preload("res://scripts/harbour/harbour_span.gd").new()
var rail_cars = []
var waratah_train = preload("res://scripts/harbour/waratah.gd").new()


func install_train():
	waratah_train.load_cars(asset_path, harbour_sky)
	rail_cars = waratah_train.carriages(self, 8)


func update_train(t):
	waratah_train.advance(t, dusk)
	train_service.advance(self, t)
	harbour_bridge.advance(t, dusk, storm)
	var carriage_origin = fposmod((t - 143.) * 18. + 860., 1560.) - 1040.
	if flight and t > 130. and t < 190.:
		carriage_origin = (-75. - (t - 143.) * 17.) if t < 158. else (-289. + (t - 158.) * 19.2)
	for j in rail_cars.size():
		var car = rail_cars[j]
		var z = carriage_origin - 20.37 * j
		# Follow the mapped railway on the western edge of the carriageway.
		# Offset curves have a shorter arclength on the inside of the bend.
		var rail = -16.3 if flight and t >= 158. and t < 190. else -19.85
		var bend = clampf((z - 286.) / (466. + rail), 0., .75)
		z -= rail * bend
		car.visible = z < 681.5 and z > -729.
		if not car.visible:
			continue
		var extra = maxf(0., z - 635.5)
		var ahead = minf(z, 286.) + (466. + rail) * sin(bend) + extra * cos(bend)
		var x = (466. + rail) * cos(bend) - 466. - extra * sin(bend)
		var north = maxf(0., z - 432.)
		var south = maxf(0., -z - 532.)
		var y = 54.19 - .000055 * z * z + .000198 * north * north + .000205 * south * south
		car.position = Vector3(-428. + .886 * x + .463 * ahead, y, -501. + .463 * x - .886 * ahead)
		car.rotation = Vector3(.00011 * z - .000396 * north + .00041 * south, 2.66002 + bend, 0)


#endregion

#region Passenger tour

var ferry_deck
var tour_boat
var ferry_tour = false
var tour_friendship
var tour_victor
var tour_duration = 7673.
var ferry_player = preload("res://scripts/ui/ferry_player.gd").new()


func tour_section(t):
	var i = 0
	while i + 1 < TourPath.FERRY_SHOTS.size() and t >= TourPath.FERRY_SHOTS[i + 1][0]:
		i += 1
	return i


func start_ferry_tour():
	tree_groves.focus(false)
	tour_overlay.show()
	tour_rate = 1.
	muted_tour = audio.stream_paused
	start_flight()
	if not tour_chart:
		tour_chart = load_texture("chart66.jpg")
		tour_routes = JSON.parse_string(
			FileAccess.get_file_as_string(preload("res://assets.gd").path("paths66.json"))
		)
	ferry_deck.show()
	ferry_tour = true
	lighting(false)
	env.sky.sky_material.set_shader_parameter("ferry_view", true)


func update_ferry_tour(t):
	set_water_quality(true)
	passenger_deck.hide()
	var i = tour_section(t)
	sync_tour_audio(t)
	stern_rail.visible = false
	fore_rail.visible = false
	tour_overlay.queue_redraw()
	water.set_shader_parameter("passing", Vector4(10000., 10000., 0., 1.))
	env.sky.sky_material.set_shader_parameter("ferry_passage", smoothstep(6600., 6630., t))
	chart_time = t
	ui.visible = i in [10, 11, 12, 13]
	ui.queue_redraw()
	if ui.visible:
		return
	var row = TourPath.FERRY_SHOTS[i] if i < 16 else tour_pose(t, true)
	var mist_strength = .15
	if i >= 16:
		mist_strength = (
			0. if t < 105.071633 else (.94 - .55 * smoothstep(112., 129., t) + .47 * smoothstep(178., 196., t))
		)
	if i == 0:
		mist_strength = 0.
	env.sky.sky_material.set_shader_parameter(
		"clearing", smoothstep(216., 240., t) * (1. - smoothstep(295., 333., t)) + .7 * smoothstep(840., 910., t)
	)
	if t >= 220.:
		mist_strength = (
			.15
			+ .52 * smoothstep(247., 258., t) * (1. - smoothstep(272., 281., t))
			+ .38 * smoothstep(314., 337., t) * (1. - smoothstep(394., 404., t))
		)
	if t >= 1000.:
		var cloud_blend = (
			smoothstep(1045., 1080., t) * (1. - smoothstep(1110., 1150., t))
			+ smoothstep(1445., 1450., t) * (1. - smoothstep(1455., 1465., t))
			+ smoothstep(1512., 1515., t)
		)
		env.sky.sky_material.set_shader_parameter(
			"clearing", .82 - .72 * cloud_blend + .13 * smoothstep(1660., 1730., t)
		)
		mist_strength = .13 + .44 * cloud_blend
	if t >= 1800.:
		var clear_blend = (
			.89
			- .81 * smoothstep(1990., 2110., t)
			+ .71 * smoothstep(2490., 2600., t)
			- .72 * smoothstep(2660., 2750., t)
		)
		env.sky.sky_material.set_shader_parameter("clearing", clear_blend)
		mist_strength = (
			.06
			+ .35 * smoothstep(2060., 2130., t) * (1. - smoothstep(2450., 2540., t))
			+ .31 * smoothstep(2830., 2860., t)
		)
	env.sky.sky_material.set_shader_parameter("northern_light", smoothstep(2850., 2910., t))
	env.sky.sky_material.set_shader_parameter("tour_haze", mist_strength)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("eee8df")
	tour_extras.visible = t >= 220.
	if liner_material:
		liner_material.set_shader_parameter("is_naval", t < 1750.)
	quayfleet.visible = i >= 16
	if i >= 16:
		for k in tour_berths.size():
			var tour_hull = tour_berths[k]
			tour_hull.position.y = sin(t * 1.23 + k) * (.025 if k == 0 else .088)
		sister_ferry.visible = (t > 177. and t < 230.) or (t > 94. and t < 105.)
		sister_ferry.position = (
			Vector3(-360. + (t - 200.) * -.47, .064 * sin(t * 1.24), 131. - (t - 200.) * 7.4)
			if t > 177.
			else Vector3(-340., 0., 430.)
		)
		sister_ferry.rotation.y = .064 if t > 177. else -.116
		tour_train.position = Vector3(-396 + fmod((t - 105.) * 10.2 + 45., 448.), 12.8, 515.)
		tour_train.position.z += .116 * (tour_train.position.x + 360)
		tour_train.visible = t >= 105. and t < 120.
	var p = row[1]
	var u = t - row[0]
	var path_delta = Vector3(row[3][0], 0., row[3][1]) * u
	var eye = Vector3(p[0], p[1], p[2]) + path_delta
	var look = Vector3(p[3], p[4], p[5]) + path_delta
	if i == 15:
		var angle = .435 + .171 * u
		look = eye + Vector3(cos(angle) * 181., 28., sin(angle) * 181.)
	if i == 0:
		ferry_deck.position = Vector3(.12, -.155, 0.)
	clock = t
	animate_passage(t)
	pos = Vector2(eye.x, eye.z)
	yaw = 0.
	bank = 0.
	weather = 0
	storm = 0.
	speed = 0.
	free = true
	var f = row[2]
	ferry_deck.visible = i == 0
	tour_boat.visible = i == 3 or (t > 330. and t < 425.)
	tour_boat.position = Vector3(342., .1 * sin(t), -158.) if t >= 220. else Vector3(-1512, 0, 827)
	tour_boat.rotation.y = -1.61 if t >= 220. else 0.
	boat.visible = f.size() > 0
	tour_friendship.visible = i < 4 or i >= 16
	tour_victor.visible = i >= 4 and i < 16
	if boat.visible:
		fh = Vector2(f[2], f[3]).normalized()
		ferry = Vector2(f[0], f[1]) + fh * f[4] * u
	else:
		ferry = Vector2(12000, 12000)
	maritime(0.)
	view()
	jet.hide()
	board.hide()
	water.set_shader_parameter("breeze", .64)
	water.set_shader_parameter("boat", Vector2(10000, 10000))
	water.set_shader_parameter("cruise", .01 if i in [4, 5] or (i >= 16 and t < 178.) else 1.)
	cam.position = eye
	cam.near = .19
	var view_aspect = get_viewport().get_visible_rect().size.aspect()
	cam.fov = rad_to_deg(2. * atan(tan(deg_to_rad(p[6]) * .5) * maxf(1., 16. / (9. * view_aspect))))
	if t >= 7535.:
		cam.near = .045
	if dragging_view:
		var viewing_axis = (look - eye).normalized().rotated(Vector3.UP, pan_delta.x)
		var viewing_angle = asin(clampf(viewing_axis.y, -1., 1.))
		look = (
			eye
			+ (
				viewing_axis.rotated(
					viewing_axis.cross(Vector3.UP).normalized(),
					clampf(viewing_angle + pan_delta.y, -1.48, 1.48) - viewing_angle
				)
				* 100.
			)
		)
	cam.look_at(look)
	reflected.fov = cam.fov
	reflected.position = eye * Vector3(1, -1, 1)
	reflected.look_at(look * Vector3(1, -1, 1))
	if t >= 6993.:
		var lens_roll = deg_to_rad(fairlight_camera(t)[7] if t >= 7535. else sample_angle(t, 2))
		cam.rotate_object_local(Vector3.BACK, lens_roll)
		reflected.rotate_object_local(Vector3.BACK, -lens_roll)
	crop_mirror()
	sun.rotation_degrees = Vector3(-42, -98 if i == 15 else (92 if i < 2 else 128), 0)
	if i >= 16:
		sun.rotation_degrees = Vector3(-46, 150, 0)
		water.set_shader_parameter("breeze", .97)
		if not quay_traffic:
			water.set_shader_parameter(
				"passing",
				(
					Vector4(sister_ferry.position.x, sister_ferry.position.z, -.064, -.998)
					if t > 177. and t < 230.
					else Vector4(10000., 10000., 0., 1.)
				)
			)
		if t >= 182.5:
			sun.rotation_degrees = Vector3(-46, 150, 0).lerp(Vector3(-32, 312, 0), smoothstep(182.5, 193., t))
	if t >= 220.:
		sun.rotation_degrees = Vector3(-49, 235, 0)
		water.set_shader_parameter("breeze", .91)
		animate_rose_bay(t, eye)
		animate_city_fleet(t, eye)
	sun.light_color = Color("fff4df")
	sun.light_energy = 2.37
	env.fog_density = .000034
	env.fog_light_color = Color("b3c5d5")
	env.ambient_light_energy = .49
	env.adjustment_saturation = 1.085
	env.adjustment_contrast = 1.175
	env.tonemap_exposure = 1.05
	animate_luna_park(t, eye)
	if t > 172. and t < 420.:
		var smooth_count = smoothstep(172., 183., t) * (1. - smoothstep(364., 420., t))
		sun.rotation_degrees = sun.rotation_degrees.lerp(Vector3(-54., 159., 0.), smooth_count)
		sun.light_color = sun.light_color.lerp(Color("fffcf7"), smooth_count)
		sun.light_energy = lerpf(sun.light_energy, 2.73, smooth_count)
		env.ambient_light_energy = lerpf(env.ambient_light_energy, .703, smooth_count)
		env.ambient_light_color = env.ambient_light_color.lerp(Color("dfe8f7"), smooth_count)
	animate_pilot_boat(t, eye)
	animate_manly(t, eye)
	water.set_shader_parameter(
		"stern_view", smoothstep(6320.92999, 6320.93, t) * (1. - smoothstep(6356., 6366., t))
	)
	env.sky.sky_material.set_shader_parameter(
		"departure_amount", smoothstep(6320.92999, 6320.93, t) * (1. - smoothstep(6355., 6361., t))
	)
	if not fore_rail.visible:
		env.sky.sky_material.set_shader_parameter(
			"wharf_light", smoothstep(6160., 6190., t) * (1. - smoothstep(6264., 6276., t))
		)
	if t > 5980. and t < 6570.:
		for anchorage_index in manly_anchorage.size():
			manly_anchorage[anchorage_index].position.y = .129 * sin(1.82 * t + anchorage_index)
			manly_anchorage[anchorage_index].rotation.z = .027 * sin(1.42 * t + anchorage_index)
	for launch_index in manly_launches.size():
		var manly_skiff = manly_launches[launch_index]
		manly_skiff.visible = t > 6181. and t < 6223.
		if manly_skiff.visible:
			var white_skiff = launch_index == 0
			var skiff_velocity = Vector2(1.52, -3.32) if white_skiff else Vector2(-1.09, -2.51)
			var skiff_axis = skiff_velocity.normalized()
			var skiff_start = Vector2(6201., -6044.8) if white_skiff else Vector2(6223., -6028.)
			var skiff_point = manly_local(skiff_start + (t - 6202.) * skiff_velocity)
			skiff_axis = skiff_axis.rotated(MANLY_AXIS)
			manly_skiff.position = Vector3(skiff_point.x, .053 * sin(3.39 * t + float(launch_index)), skiff_point.y)
			manly_skiff.rotation = Vector3(
				-.054 + .031 * sin(2.11 * t),
				atan2(skiff_axis.x, skiff_axis.y),
				.033 * sin(t * 1.84 + float(launch_index))
			)
			water.set_shader_parameter(
				"white_tender" if white_skiff else "blue_tender",
				Vector4(skiff_point.x, skiff_point.y, skiff_axis.x, skiff_axis.y)
			)
	manly_express.visible = t >= 6200. and t < 6296.
	wharf_apron.visible = t >= 6150. and t < 6400.
	if manly_express.visible:
		var departure_point = manly_departure(t)
		var departure_axis = manly_departure(t + .125) - manly_departure(t - .125)
		if departure_axis.length() < .00001:
			departure_axis = Vector2.DOWN
		departure_axis = departure_axis.normalized()
		manly_express.position = Vector3(departure_point.x, .057 * sin(t * 2.1), departure_point.y)
		manly_express.rotation = Vector3(
			.009 * sin(1.63 * t), atan2(departure_axis.x, departure_axis.y), .012 * cos(1.78 * t)
		)
		water.set_shader_parameter(
			"passing", Vector4(departure_point.x, departure_point.y, departure_axis.x, departure_axis.y)
		)
	if t > 5610. and t < 6190.:
		tour_bow.hide()
		passenger_deck.show()
		passenger_deck.transform = tour_bow.transform
		passenger_deck.position.y = eye.y - 6.416 - .058 * sin(.63 * t)
		passenger_deck.rotation.y -= (.297 + .126 * smoothstep(6120., 6161., t)) * smoothstep(5986., 6009., t)
	if t > 6100. and t < 6190.:
		tour_bow.hide()
		emerald_ferry.hide()
		water.set_shader_parameter("ferry", Vector4(18600., 16200., 0., 1.))
	if t >= 6160. and t < 6264.01:
		var manly_light = smoothstep(6160., 6190., t)
		sun.rotation_degrees = sun.rotation_degrees.lerp(Vector3(-47., -73., 0.), manly_light)
		env.sky.sky_material.set_shader_parameter("inlet_light", .92 * manly_light)
		env.sky.sky_material.set_shader_parameter("northern_light", lerpf(.73, .85, manly_light))
		env.ambient_light_energy = lerpf(env.ambient_light_energy, .76, manly_light)
	if t >= 7535.:
		passenger_deck.hide()
		update_cabin(t)
		# Exposure compensation under the upper deck canopy, based on local eye position.
		var deck_eye = fairlight.to_local(eye)
		var cabin_shade = (
			smoothstep(3.84, 4.35, absf(deck_eye.x))
			* (1. - smoothstep(5.18, 5.62, absf(deck_eye.x)))
			* (1. - smoothstep(6., 9.8, absf(deck_eye.z)))
			* smoothstep(5.37, 6.8, deck_eye.y)
		)
		env.tonemap_exposure *= 1. + .13 * cabin_shade
		env.ambient_light_energy = .68
		env.adjustment_contrast = 1.09
		sun.light_energy = 2.67
		var inlet_blend = smoothstep(7631., 7635., t) * (1. - smoothstep(7652., 7656., t))
		env.tonemap_exposure *= 1. - .178 * inlet_blend
		env.adjustment_contrast += .027 * inlet_blend
		sun.light_energy *= 1. - .46 * inlet_blend
		env.ambient_light_energy *= 1. - .19 * inlet_blend
		var berth_blend = smoothstep(7661., 7665., t)
		env.tonemap_exposure *= 1. + .22 * berth_blend
		env.adjustment_contrast += .048 * berth_blend
		sun.light_energy += 2.52 * berth_blend
		# Fine penumbra around the people passing between roof edges.
		env.ambient_light_energy += .16 * berth_blend
		var indoors = smoothstep(7672., 7676., t)
		env.tonemap_exposure *= (
			1. - .18 * indoors - .385 * smoothstep(7684., 7691., t) + .103 * smoothstep(7697., 7702., t)
		)
		env.ambient_light_energy *= 1. - .27 * indoors
		sun.light_energy *= 1. - .42 * indoors
	else:
		window_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	tour_daylight()
	tour_sea()


func tour_daylight():
	var daylight_direction = sun.global_basis.z.normalized()
	if is_instance_valid(spray_system) and spray_system.engine.shader != null:
		spray_system.engine.set_shader_parameter("spray_sun", daylight_direction)
		spray_system.engine.set_shader_parameter("spray_tint", sun.light_color.srgb_to_linear())
	water.set_shader_parameter(
		"water_sun",
		Vector4(
			daylight_direction.x,
			daylight_direction.y,
			daylight_direction.z,
			clampf(sun.light_energy / 2.18, 0., 1.)
		)
	)


# The convex projection of the view cone onto the station wall is bounded
# by its four corners. Above the wall, upward rays cannot see the water.
func tour_walls():
	if not quay_traffic or not ferry_tour or not ferry_pier.is_visible_in_tree():
		return false
	var o = ferry_pier.to_local(cam.global_position)
	if o.x < -14. or o.x > -5. or o.y < 2. or o.y > 5.8:
		return false
	var half_height = tan(deg_to_rad(cam.fov) * .5)
	var half_width = half_height * get_viewport().get_visible_rect().size.aspect()
	var pier_basis = ferry_pier.global_basis.inverse() * cam.global_basis
	for h in [-half_height, half_height]:
		for w in [-half_width, half_width]:
			var ray = pier_basis * Vector3(w, h, -1.)
			if ray.x >= -.01:
				return false
			var hit = o + ray * ((-14.36 - o.x) / ray.x)
			if hit.z < -21.56 or hit.z > 1.26 or hit.y < 1.72:
				return false
	return true


func tour_sea():
	var obscured = tour_walls()
	mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED if obscured else SubViewport.UPDATE_ALWAYS
	reflection_filter.render_target_update_mode = mirror.render_target_update_mode
	sea.visible = not obscured


func leave_ferry_tour():
	var instant = flight_t
	var i = tour_section(flight_t)
	if i >= 10:
		i = 0
	var inherited = snapshot_lighting() if instant >= 180. else {}
	stop_flight(true)
	if not inherited.is_empty():
		clock = instant
		animate_passage(clock)
		lighting(false)
		weather = 0
		storm = 0.
		wind = 1.
		apply_lighting(inherited)
		update_quay(instant)
		maritime(0.)
		records.clear()
	pos = [Vector2(-292, 40), Vector2(430, -388), Vector2(-1650, 180), Vector2(-1495, 790), Vector2(6140, -5510)][mini(
		i, 4
	)]
	yaw = 0. if i < 4 else 2.8
	if instant >= 220.:
		var a = tour_pose(
			(1480. if instant > 1480. and instant < 1540. else instant) if instant >= 1000. else minf(instant, 948.)
		)[1]
		if instant > 1980. and instant < 2030.:
			a = tour_pose(1970.)[1]
		if instant > 2700. and instant < 2835.:
			a = tour_pose(2690.)[1]
		if instant >= 3000.:
			for seg in [
				[6210, 6370, 6200],
				[4760, 4950, 4980],
				[4330, 4400, 4300],
				[3030, 3125, 3020],
				[3150, 3230, 3140],
				[3410, 3450, 3390],
				[3580, 3650, 3560],
				[3710, 3830, 3690],
				[3890, 3980, 3870],
				[4100, 4180, 4080]
			]:
				if instant >= seg[0] and instant <= seg[1]:
					a = tour_pose(seg[2])[1]
		var x = Vector2(a[0], a[2])
		if safe(x) and not near_hull(x):
			pos = x
		yaw = atan2(a[3] - a[0], a[2] - a[5])
	if instant >= 7535.:
		pos = fairlight_launch(instant)
		update_fairlight(instant)
		yaw = deg_to_rad(6.53)
		speed = 0.
		records.clear()
	if instant >= 6275. and instant < 6370.:
		board_ferry(instant)
	say("Manly   /   Free ride" if ferry_local else "Sydney Harbour   /   Free ride")
	view()


func attach_sign(parent, caption, location, sign_size, angle):
	var nameplate = Label3D.new()
	parent.add_child(nameplate)
	nameplate.double_sided = not caption.begins_with("Wharf   ")
	nameplate.text = caption
	nameplate.font_size = 54
	nameplate.pixel_size = sign_size
	nameplate.outline_size = 1
	nameplate.position = location
	nameplate.rotation.y = angle
	nameplate.visibility_range_end = 240


var tour_chart
var tour_routes
var chart_time = 0.


func chart_text(txt, x, y, sz, col = Color.WHITE):
	var pt = Vector2(x - custom.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * .5, y)
	ui.draw_string_outline(custom, pt, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, Color("081827ed"))
	ui.draw_string(custom, pt, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func draw_tour_chart():
	var ratio = minf(ui.size.x / 960., ui.size.y / 540.)
	ui.draw_rect(Rect2(Vector2.ZERO, ui.size), Color("061626"))
	ui.draw_set_transform((ui.size - Vector2(960, 540) * ratio) * .5, 0., Vector2.ONE * ratio)
	ui.draw_texture_rect(tour_chart, Rect2(0, 0, 960, 540), false, Color(.84, .86, .91))
	chart_text("SYDNEY", 480, 80, 62)
	chart_text("Ferry Tour Map", 480, 112, 24)
	var colours = [Color("ffea17"), Color("65fe68"), Color("ff353b"), Color("f193ee")]
	for j in 4:
		var clr = colours[j]
		var sec = [38.2, 46.5, 54., 63., 78.]
		var frac = clampf((chart_time - sec[j]) / (sec[j + 1] - sec[j]), 0., 1.)
		var path = Curve2D.new()
		for pt in tour_routes[j]:
			path.add_point((Vector2(pt[0], pt[1]) + Vector2(13450, 8560)) / 25.)
		var line = PackedVector2Array()
		var sign_steps = ceili(path.get_baked_length() * frac / 2.)
		if sign_steps > 0:
			for k in sign_steps + 1:
				line.append(path.sample_baked(path.get_baked_length() * frac * k / sign_steps))
			ui.draw_polyline(line, Color("0a142388"), 6., true)
			ui.draw_polyline(line, clr, 3.2, true)
			ui.draw_circle(line[-1], 3.5, clr, true, -1, true)
		var name66a = ["Rose Bay · Watsons Bay", "Pyrmont Bay", "Manly", "Sydney Olympic Park"][j]
		var txt = str(j + 1) + "   " + name66a
		chart_text(
			txt, 42 + custom.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x * .5, 397 + j * 26, 18, clr
		)
	for p in [
		["Sydney", 72, 142],
		["Olympic Park", 72, 161],
		["Manly", 796, 79],
		["Circular Quay", 555, 379],
		["Pyrmont Bay", 420, 404],
		["Rose Bay", 741, 423],
		["Watsons Bay", 834, 306]
	]:
		chart_text(p[0], p[1], p[2], 17)
	ui.draw_circle(Vector2(523, 355), 8, Color.WHITE)
	ui.draw_circle(Vector2(523, 355), 6, Color("8aff31"))
	chart_text("© OpenStreetMap contributors", 846, 525, 12, Color("cad6db"))
	ui.draw_set_transform(Vector2.ZERO)


#endregion

#region Ferry paths and onboard camera

var quayfleet = Node3D.new()
var tour_berths = []
var sister_ferry
var tour_train = Node3D.new()
var train_service = preload("res://scripts/traffic/transit.gd").new()


func build_tour():
	add_child(quayfleet)
	quayfleet.hide()
	for row in [
		["Liner", -422, 78, 2.962],
		["WhiteShip", -421, 405, 2.90],
		["Rivercat", -381, 415, 3.026],
		["Rivercat", -459, 418, -.115],
		["Rivercat", -285, 438, 3.027]
	]:
		var ship = gear_piece(quayfleet, row[0], row[0])
		ship.layers = 1
		ship.position = Vector3(row[1], 0, row[2])
		ship.rotation.y = row[3]
		tour_berths.append(ship)
	var quay_liner = preload("res://scripts/traffic/liner.gd").new()
	quay_liner.mesh = kit["Liner"]
	quay_liner.name = "Liner014"
	quay_liner.position = Vector3(-422, 0, 78)
	quay_liner.rotation.y = 2.962
	quay_liner.fleet = quayfleet
	quay_liner.root = self
	add_child(quay_liner)
	for side in [-1, 1]:
		attach_sign(tour_berths[0], "E C L I P S E", Vector3(side * 17.72, 12.5, -87), .068, side * PI * .5)
		attach_sign(tour_berths[2], "R I V E R C A T", Vector3(side * 3.69, 1.23, 3), .012, side * PI * .5)
	sister_ferry = gear_piece(quayfleet, "Friendship", "Sister")
	sister_ferry.layers = 1
	build_rose_bay()
	build_city_fleet()
	build_luna_park()
	build_pilot_boat()
	build_manly()
	build_channel_markers()
	quayfleet.add_child(tour_train)
	tour_train.rotation.y = -.115
	tour_train.visible = false
	waratah_train.load_cars(asset_path, harbour_sky)
	waratah_train.carriages(tour_train, 5, true)


func camera_adjustment(t):
	return (
		(3.5 * smoothstep(6745., 6754., t) + 5.9 * smoothstep(6752., 6769., t)) * (1. - smoothstep(6778., 6786., t))
		- 2.75 * smoothstep(6782., 6785., t) * (1. - smoothstep(6785., 6791., t))
	)


func sample_sweep(t, p):
	if t < 6728. or t > 6816.:
		return
	var j = 0
	while j + 2 < TourPath.COVE_SWEEP.size() and TourPath.COVE_SWEEP[j + 1][0] < t:
		j += 1
	var a = TourPath.COVE_SWEEP[j]
	var b = TourPath.COVE_SWEEP[j + 1]
	var l = TourPath.COVE_SWEEP[maxi(0, j - 1)]
	var r = TourPath.COVE_SWEEP[mini(j + 2, TourPath.COVE_SWEEP.size() - 1)]
	var h = b[0] - a[0]
	var u = clampf((t - a[0]) / h, 0., 1.)
	var blend = smoothstep(6728., 6732., t) * (1. - smoothstep(6811., 6816., t))
	for k in [1, 2]:
		var m = h * (b[k] - l[k]) / (b[0] - l[0])
		var n = h * (r[k] - a[k]) / (r[0] - a[0])
		var val = lerpf(a[k], b[k], u * u * (3. - 2. * u)) + u * (1. - u) * ((1. - u) * m - u * n)
		p[k + 3] = lerpf(p[k + 3], val - (1080. if k == 1 else 0.), blend)
	p[4] += camera_adjustment(t)
	p[5] -= .29 * smoothstep(6762., 6774., t) * (1. - smoothstep(6778., 6785., t))


func sample_angle(t, k):
	var i = clampi(floori(t - 6993.), 0, TourPath.LENS.size() - 2)
	var u = clampf(t - 6993. - i, 0., 1.)
	return cubic_interpolate(
		TourPath.LENS[i][k],
		TourPath.LENS[i + 1][k],
		TourPath.LENS[maxi(i - 1, 0)][k],
		TourPath.LENS[mini(i + 2, TourPath.LENS.size() - 1)][k],
		u
	)


# Motion of fixed shoreline features, estimated from film 02 at 3 Hz.
var heads_track = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("track150.json")))


func sample_heads(t, p):
	var u = clampf((t - 5972.) * 3., 1., heads_track.size() - 2.02)
	var j = floori(u)
	var w = smoothstep(5972., 6002., t) * (1. - smoothstep(6096., 6106., t))
	for k in 2:
		var a = cubic_interpolate(
			heads_track[j][k], heads_track[j + 1][k], heads_track[j - 1][k], heads_track[j + 2][k], u - j
		)
		p[4 + k] = lerpf(p[4 + k], a - 360. if k == 0 else a, w)


var northern_track = JSON.parse_string(
	FileAccess.get_file_as_string(preload("res://assets.gd").path("track141.json"))
)


func sample_north(t, p):
	var mask = smoothstep(6088., 6099., t) * (1. - smoothstep(6233., 6241., t))
	var pitch_mask = smoothstep(6088., 6099., t) * (1. - smoothstep(6232., 6241., t))
	var u = clampf((t - 6088.) * 3., 1., northern_track.size() - 2.01)
	var j = floori(u)
	for k in 2:
		var a = cubic_interpolate(
			northern_track[j][k],
			northern_track[j + 1][k],
			northern_track[j - 1][k],
			northern_track[j + 2][k],
			u - j
		)
		p[4 + k] = lerpf(p[4 + k], a - 360. if k == 0 else a, mask if k == 0 else pitch_mask)
	var east = smoothstep(6210., 6220., t) * (1. - smoothstep(6228., 6238., t))
	p[1] += east * 18.
	p[3] += east * 22.
	p[4] += smoothstep(6227., 6236., t) * 9.9 * (1. - smoothstep(6236., 6244., t))


var headland_track = JSON.parse_string(
	FileAccess.get_file_as_string(preload("res://assets.gd").path("track171.json"))
)


func sample_headland(t: float, p):
	var u = clampf((t - 172.) * 4., 1., headland_track.size() - 2.02)
	var j = floori(u)
	var amount = smoothstep(172., 182.1, t) * (1. - smoothstep(355., 365., t))
	for k in 6:
		var v = cubic_interpolate(
			headland_track[j][k],
			headland_track[j + 1][k],
			headland_track[j - 1][k],
			headland_track[j + 2][k],
			u - j
		)
		p[1 + k] = lerpf(p[1 + k], v, amount)


# Calibrated passenger view. Keep free driving, launch points and the
# on-water ferry entirely independent of this observation path.
var cove_track = JSON.parse_string(FileAccess.get_file_as_string(preload("res://assets.gd").path("window212.json")))
# One datum for OSM 428092136. The detailed imported terminal, the
# landing sequence and the boat paths share the former quay frame.
const MANLY_WHARF = Vector2(6345.81, -6319.22)
const MANLY_AXIS = .35


func manly_local(pt: Vector2) -> Vector2:
	return MANLY_WHARF + (pt - Vector2(6190., -6300.)).rotated(MANLY_AXIS)


func in_manly(q: Vector2) -> bool:
	if q.x < 6306. or q.x > 6502. or q.y > -6205. or q.y < -6390.:
		return false
	var p = (q - MANLY_WHARF).rotated(-MANLY_AXIS)
	# Include the fenders, the two landings and the outer pontoon.
	if p.y > -47. and p.y < 103.09 and p.x > 9.39 and p.x < 43.46:
		return true
	if p.x > -17. and p.x < 20. and p.y > -55. and p.y < 10. and (p.y < 12.1 or p.x > 8.):
		return true
	if p.x > -4.2 and p.x < 17. and p.y > -46. and p.y < 12. + .24 * p.x:
		return true
	if p.x > 39. and p.x < 148. and p.y > -45. and p.y < 10.:
		return true
	return false


func manly_approach(t: float) -> float:
	return smoothstep(6090., 6177., t) * (1. - smoothstep(6354., 6446., t))


func sample_cove(t, p):
	var departure = t > 6334.
	var trace = cove_track[1 if departure else 0]
	var s = clampf((t - (6334. if departure else 6257.)) * 2., .0, trace.size() - 1.001)
	var m = floori(s)
	var blend = (
		smoothstep(6334., 6344., t) * (1. - smoothstep(6487., 6500., t))
		if departure
		else smoothstep(6253.8, 6257.2, t)
	)
	for j in 6:
		var v = cubic_interpolate(
			trace[m][j], trace[m + 1][j], trace[maxi(0, m - 1)][j], trace[mini(trace.size() - 1, m + 2)][j], s - m
		)
		if j == 3 and departure:
			v -= 720.
		p[j + 1] = lerpf(p[j + 1], v, blend)


func tour_pose(t, as_passenger = false):
	if t >= 7535.:
		return fairlight_pose(t)
	var j = 0
	while j + 2 < TourPath.FERRY_POSES.size() and TourPath.FERRY_POSES[j + 1][0] <= t:
		j += 1
	var a = TourPath.FERRY_POSES[j]
	var b = TourPath.FERRY_POSES[j + 1]
	var p = []
	var u = clampf((t - a[0]) / (b[0] - a[0]), 0., 1.)
	for i in 7:
		var h = b[0] - a[0]
		var d = b[i] - a[i]
		var m = d
		var n = d
		if j > 0 and a[0] - TourPath.FERRY_POSES[j - 1][0] > .02:
			var small = TourPath.FERRY_POSES[j - 1]
			m = 0. if (a[i] - small[i]) * d <= 0 else (b[i] - small[i]) * h / (b[0] - small[0])
		if j + 2 < TourPath.FERRY_POSES.size() and TourPath.FERRY_POSES[j + 2][0] - b[0] > .02:
			var big = TourPath.FERRY_POSES[j + 2]
			n = 0. if (big[i] - b[i]) * d <= 0 else (big[i] - a[i]) * h / (big[0] - a[0])
		p.append(lerpf(a[i], b[i], u * u * (3. - 2. * u)) + u * (1. - u) * ((1. - u) * m - u * n))
	# Hold the vessel pose across cuts.
	if t >= 6273. and t < 6274.71:
		p[1] = 6180.2 + .65 * (t - 6273.)
		p[3] = -6293. - 1.2 * (t - 6273.)
		p[4] = -431.
		p[5] = 2.
	if t >= 6274.71 and t < 6300.66:
		p[5] -= .39 * smoothstep(6274., 6287., t)
	if t >= 6300.66 and t < 6306.80:
		p[3] += 14.33
		p[1] -= 2.08
		p[2] = 5.84
		var cafe_pan = clampf((t - 6300.66) / 1.52, 0., 1.)
		cafe_pan = cafe_pan * (1.14 - .14 * cafe_pan)
		p[4] = -714.56 + 15.26 * cafe_pan
		p[5] = -6.12 - 3.36 * clampf((t - 6300.66) / 2.75, 0., 1.) * cafe_pan
	elif t >= 6306.80 and t < 6320.93:
		var arrival_roll = smoothstep(6309., 6316., t)
		p[4] = -539.87 + 1.34 * smoothstep(6314., 6320.9, t)
		p[5] = 1.47 - 1.46 * arrival_roll - .25 * smoothstep(6316., 6320., t)
		p[6] = 44.45
	if t >= 6320.93 and t < 6343.:
		var stern_blend = 1. - smoothstep(6334., 6343., t)
		p[2] -= stern_blend * .42
		p[5] += .13 * stern_blend
	# Cut from the water to the restaurant observation deck, then back aboard.
	if (t >= 6274.71 and t < 6300.66) or (t >= 6306.80 and t < 6320.93):
		p[3] -= 24.
		p[4] += 2.18 * (1. - smoothstep(6275., 6280., t))
	sample_sweep(t, p)
	if t >= 6088. and t < 6242.:
		sample_north(t, p)
	if t >= 5972. and t < 6107.:
		sample_heads(t, p)
	var heads_lag = smoothstep(5926., 6003., t) * (1. - smoothstep(6098., 6167., t))
	p[1] -= 34. * heads_lag
	p[3] += 108. * heads_lag
	p[4] -= heads_lag * smoothstep(6099., 6113., t) * 1.4
	p[6] *= 1. + .023 * heads_lag
	if t > 7240. and t < 7350.:
		var path_second = clampi(floori(t - 7240.), 0, 109)
		for path_channel in 2:
			p[1 + 2 * path_channel] += cubic_interpolate(
				TourPath.OFFSETS[path_second][path_channel],
				TourPath.OFFSETS[path_second + 1][path_channel],
				TourPath.OFFSETS[maxi(0, path_second - 1)][path_channel],
				TourPath.OFFSETS[mini(110, path_second + 2)][path_channel],
				t - 7240. - path_second
			)
	if t >= 6993.:
		p[4] = sample_angle(t, 0)
		p[5] = sample_angle(t, 1)
	# Line of sight to the tops and bases of the gateway towers from the
	# passenger deck. The boat and its collision track stay in world space.
	var cove_blend = smoothstep(7439., 7471., t) * (1. - smoothstep(7517., 7533., t))
	p[4] += cove_blend * (1.27 + 1.53 * smoothstep(7478., 7506., t))
	p[5] += cove_blend * (1.29 + .664 * smoothstep(7488., 7505., t))
	p[6] *= 1. + .041 * cove_blend
	p[5] += .643 * smoothstep(7301., 7328., t) * (1. - smoothstep(7341., 7363., t))
	if t >= 172. and t <= 365.:
		sample_headland(t, p)
	if t >= 6185. and t < 6261.:
		# Same berth, crossing and vessel physics. Lens changes around
		# the pan onto Cove Ave, before and after the fast ferry passes.
		var east_weight = smoothstep(6185., 6195., t) * (1. - smoothstep(6206., 6217., t))
		var rear_weight = smoothstep(6243., 6251., t) * (1. - smoothstep(6254., 6260., t))
		p[4] += (
			9.91 * east_weight
			+ 1.83 * rear_weight
			+ .69 * smoothstep(6240., 6244., t) * (1. - smoothstep(6245., 6249., t))
		)
		p[5] += 1.93 * east_weight + .13 * rear_weight
		p[6] -= 9.33 * east_weight + 7.28 * rear_weight
	if as_passenger and ((t > 6334. and t < 6500.) or (t >= 6253.8 and t < 6264.01)):
		sample_cove(t, p)
	var approach_weight = manly_approach(t)
	if approach_weight > .0:
		# Rear terrace relocated to the actual seawall. Keep the lens
		# clear as it leaves the quay. Do not offset the passenger deck view.
		var cafe_weight = smoothstep(6266., 6273., t) * (1. - smoothstep(6321., 6340., t))
		p[3] += 28.5 * cafe_weight
		var unaligned_point = Vector2(p[1], p[3])
		var aligned_point = unaligned_point.lerp(manly_local(unaligned_point), approach_weight)
		p[1] = aligned_point.x
		p[3] = aligned_point.y
		p[4] += rad_to_deg(MANLY_AXIS) * approach_weight
	var water_blend = 1. if t >= 105.071633 else 0.
	var ang = deg_to_rad(p[4] + .075 * sin(.88 * t) * water_blend)
	var pitch = deg_to_rad(p[5] + .13 * sin(1.67 * t) * water_blend)
	var y = p[2] + .055 * sin(t * 1.42) * water_blend
	var f = [-340, 428, -.115, .99, 0.] if t > 105. else [-386, 316, -.21, -.98, 1.]
	if t > 178.:
		f = [-330. + (t - 185.) * 3.12, -152. + (t - 185.) * 7.1, .4, .916, 0.]
	if t >= 220.:
		f = []
	return [
		t, [p[1], y, p[3], p[1] + sin(ang) * 100., y + 100. * tan(pitch), p[3] - cos(ang) * 100., p[6]], f, [0., 0.]
	]


var tour_audio = AudioStreamPlayer.new()
var muted_tour = false


func sync_tour_audio(t):
	if tour_audio.stream == null:
		var clip = AudioStreamMP3.new()
		clip.data = FileAccess.get_file_as_bytes(asset_path("ambience.mp3"))
		tour_audio.stream = clip
	var fade := smoothstep(tour_duration - 2.5, tour_duration, t)
	tour_audio.volume_db = -4. + linear_to_db(maxf(0.001, 1. - fade))
	var tour_seconds = t
	if not tour_audio.playing:
		tour_audio.play(tour_seconds)
		tour_audio_started = Time.get_ticks_msec()
	tour_audio.pitch_scale = tour_rate
	tour_audio.stream_paused = filmhold or muted_tour
	if not tour_audio.stream_paused and abs(tour_audio.get_playback_position() - tour_seconds) > .25:
		tour_audio.seek(tour_seconds)
		tour_audio_started = Time.get_ticks_msec()


var tour_overlay = Control.new()
var tour_rate = 1.


func draw_tour_overlay():
	var sz = tour_overlay.size
	var border = maxf(0., (sz.y - sz.x * 9. / 16.) * .5)
	var dx = maxf(0., (sz.x - sz.y * 16. / 9.) * .5)
	for side_factor in [0., 1.]:
		if border > .1:
			tour_overlay.draw_rect(Rect2(0, (sz.y - border) * side_factor, sz.x, border), Color.BLACK)
		if dx > .1:
			tour_overlay.draw_rect(Rect2((sz.x - dx) * side_factor, 0, dx, sz.y), Color.BLACK)
	ferry_player.draw(self)


#endregion

#region Shore visits and passing vessels

var tour_extras = Node3D.new()
var rose_deck
var rose_glass
var liner_material: ShaderMaterial
var rose_rivercat


func tour_piece(group):
	var g = gear_piece(tour_extras, group, group)
	g.layers = 1
	return g


func build_rose_bay():
	quayfleet.add_child(tour_extras)
	var wharf = gear_piece(self, "Bay68", "RoseBay")
	wharf.layers = 1
	wharf.position = Vector3(4418, 0, 1454)
	wharf.rotation.y = .447
	attach_sign(wharf, "Rose Bay", Vector3(-6.81, 5.11, -3.), .016, -PI * .5)
	rose_deck = tour_piece("Deck68")
	rose_deck.layers = 2
	rose_glass = tour_piece("Tour68")
	preload("res://scripts/harbour/foreshore.gd").new().install(
		rose_glass, asset_path, load_texture, ["glass176.bin"]
	)
	rose_rivercat = tour_piece("Rivercat")
	var grey = tour_piece("Grey68")
	grey.position = Vector3(1136, 0, -153)
	grey.rotation.y = .17
	build_watsons_bay()
	var rnd = RandomNumberGenerator.new()
	rnd.seed = 15868
	for j in 145:
		var x = rnd.randf_range(3930., 4920.)
		var z = rnd.randf_range(1050., 1480.)
		var p = Vector2(x, z)
		if not safe(p) or (x > 4270 and x < 4440) or near_hull(p):
			continue
		var hull = tour_piece("Sloop" + str(j % 2))
		hull.position = Vector3(x, 0, z)
		hull.rotation.y = .64 + rnd.randf_range(-.5, .5)
		hull.visibility_range_end = 1700.


func animate_rose_bay(t, eye):
	rose_glass.visible = t > 271 and t < 370
	if rose_glass.visible:
		# Course integrated around the passing point measured on the opposite bearings.
		var passage_seconds = t - 310.
		var passage_angle = 1.442862 - .002204 * passage_seconds
		var mean_angle = 1.442862 - .001102 * passage_seconds
		var vessel_axis = Vector2(sin(passage_angle), -cos(passage_angle))
		var vessel_origin = (
			Vector2(-123.86, -109.05) + 1.336 * passage_seconds * Vector2(sin(mean_angle), -cos(mean_angle))
		)
		rose_glass.position = Vector3(vessel_origin.x, .044 * sin(t * 1.37), vessel_origin.y)
		rose_glass.rotation = Vector3(.004 * cos(t * .73), -passage_angle, .006 * sin(t * .69))
		rose_glass.scale = Vector3(.924, .883, .843)
		water.set_shader_parameter("cruise", .31)
		var vessel_pose = Vector4(vessel_origin.x, vessel_origin.y, vessel_axis.x, vessel_axis.y)
		water.set_shader_parameter("ferry", vessel_pose)
		water.set_shader_parameter("passing", vessel_pose)
	rose_deck.visible = t > 901.
	rose_deck.position = Vector3(
		eye.x, eye.y - 8.68 + .88 * smoothstep(907., 935., t) + 1.16 * smoothstep(957., 972., t), eye.z
	)
	rose_deck.scale = Vector3(1.07, 1., 1.1)
	rose_deck.rotation.y = -1.75 + 1.17 * smoothstep(935., 980., t) + .82 * smoothstep(980., 994., t)
	rose_rivercat.visible = t > 745. and t < 1035.
	animate_watsons_bay(t, eye)
	var d = maxf(0., t - 949.)
	var move = .089 * d * d
	rose_rivercat.position = Vector3(4405. - .433 * move, .062 * sin(t), 1458. - .901 * move)
	rose_rivercat.rotation.y = .447
	if d > 2. and d < 43.:
		water.set_shader_parameter(
			"passing", Vector4(rose_rivercat.position.x, rose_rivercat.position.z, -.433, -.901)
		)


var watsons_ferry
var watsons_wharf
var crossing_cat
var indigo_sloop
var watsons_moorings = []


func build_watsons_bay():
	watsons_wharf = gear_piece(self, "Wharf69", "WatsonsBay")
	watsons_ferry = tour_piece("BayBoat69")
	watsons_ferry.layers = 2
	watsons_wharf.position = Vector3(6073, 0, -1479)
	watsons_wharf.rotation.y = .207
	watsons_wharf.layers = 1
	var passengers = gear_piece(watsons_wharf, "Queue69", "Passengers")
	passengers.layers = 1
	passengers.visibility_range_end = 290.
	attach_sign(watsons_wharf, "Watsons Bay", Vector3(3.363, 6.92, -1.05), .0083, -PI * .5)
	attach_sign(watsons_wharf, "Watsons Bay", Vector3(13., 4.98, 2.5), .0075, 0.)
	attach_sign(watsons_wharf, "NO  WAVES", Vector3(.25, 2.94, -2), .015, -PI * .5)
	watsons_wharf.get_child(-1).modulate = Color("102439")
	attach_sign(watsons_wharf, "EXIT", Vector3(18.64, 2.83, 4.48), .0068, -PI * .5)
	watsons_wharf.get_child(-1).modulate = Color("25353b")
	var rng = RandomNumberGenerator.new()
	rng.seed = 60239
	for i in 124:
		var x = rng.randf_range(5480., 6070.)
		var z = rng.randf_range(-1660., -1010.)
		var p = Vector2(x, z)
		if not safe(p) or (z < -1360. and z > -1530.) or near_hull(p):
			continue
		var space = true
		for other in watsons_moorings:
			if p.distance_to(Vector2(other.position.x, other.position.z)) < 24.:
				space = false
		if not space:
			continue
		var v = tour_piece("Sloop" + str(i % 2))
		v.position = Vector3(x, 0, z)
		v.rotation.y = rng.randf_range(.77, 1.62)
		v.scale = Vector3.ONE * rng.randf_range(.68, 1.38)
		v.visibility_range_end = 1550.
		watsons_moorings.append(v)
	crossing_cat = tour_piece("Rivercat")
	indigo_sloop = tour_piece("Sloop0")
	var cloth = gear_piece(indigo_sloop, "Sail69", "Indigo")
	cloth.layers = 1


func animate_watsons_bay(t, eye):
	crossing_cat.visible = t > 1010. and t < 1150.
	indigo_sloop.visible = t > 1630. and t < 1799.
	watsons_ferry.visible = t >= 1448. and t < 1512.
	if t < 1000.:
		return
	watsons_ferry.position = eye + Vector3(.21, 0., .98) * (1.95 - 3.16 * smoothstep(1492., 1503., t))
	watsons_ferry.position.y = eye.y - 6.4
	watsons_ferry.rotation.y = -1.14 + 1.39 * smoothstep(1476., 1502., t)
	rose_deck.visible = (
		t < 1030.
		or (t >= 1112. and t < 1131.)
		or (t >= 1270. and t < 1293.)
		or (t >= 1344. and t < 1376.)
		or (t >= 1514. and t < 1555.)
	)
	rose_deck.position.y = eye.y - 8.5 + .96 * smoothstep(1514., 1520., t)
	rose_deck.rotation.y = .24 if t < 1200. else (-1.43 if t < 1450. else 1.27)
	if crossing_cat.visible:
		crossing_cat.position = Vector3(4070. + 1.42 * (t - 1080.), .06 * sin(t), 892. + 8.2 * (t - 1080.))
		crossing_cat.rotation.y = -2.97
		water.set_shader_parameter("passing", Vector4(crossing_cat.position.x, crossing_cat.position.z, .171, .985))
	if indigo_sloop.visible:
		indigo_sloop.position = Vector3(3714. - 8.6 * (t - 1760.), .1 * sin(t), -717. - .4 * (t - 1760.))
		indigo_sloop.rotation = Vector3(0, 1.43, .115 + .038 * sin(t * .99))
	if t > 1230. and t < 1700.:
		for j in watsons_moorings.size():
			watsons_moorings[j].position.y = .068 * sin(t * 1.38 + j)
			watsons_moorings[j].rotation.z = .028 * sin(t * .93 + 2.64 * j)


var supply_boat
var tour_bow
var tour_cabin
var passing_sail
var harbour_cutter
var harbour_tender


func build_city_fleet():
	quay_street()
	var phillip_tower = gear_piece(self, "Phillip105", "PhillipStreet")
	phillip_tower.layers = 1
	phillip_tower.position = Vector3(-272., 0., 549.)
	phillip_tower.visibility_range_end = 1990.
	for glass_group in ["Glass103", "Lift103"]:
		var detail = gear_piece(self, glass_group, glass_group)
		detail.layers = 1
		detail.position = Vector3(-240., 0., 495.) if glass_group == "Glass103" else Vector3(-335., 0., 497.)
		detail.rotation.y = -.115
		detail.visibility_range_end = 1450.
	supply_boat = tour_piece("Supply70")
	for side in [-1, 1]:
		attach_sign(supply_boat, "SUPPLY", Vector3(3.87 * side, 8.23, 10.1), .007, side * PI * .5)
	attach_sign(supply_boat, "S U P P L Y", Vector3(0, 1.66, 18.85), .011, 0.)
	attach_sign(supply_boat, "SYDNEY", Vector3(0, 1.24, 18.85), .006, 0.)
	tour_bow = tour_piece("Bow70")
	tour_bow.layers = 2
	tour_cabin = tour_piece("Cabin70")
	tour_cabin.layers = 2
	passing_sail = tour_piece("Sloop1")
	var indigo = gear_piece(passing_sail, "Sail69", "Main")
	indigo.layers = 1
	harbour_cutter = tour_piece("Sloop1")
	var cloth = gear_piece(harbour_cutter, "WhiteSail70", "Jib")
	cloth.layers = 1
	harbour_tender = tour_piece("Rivercat")


func move_tour_vessel(node, center, velocity, t0, t):
	var p = center + velocity * (t - t0)
	node.position = Vector3(p.x, .072 * sin(t * .9), p.y)
	node.rotation = Vector3(.006 * sin(t * 1.35), atan2(-velocity.x, -velocity.y), .017 * sin(t))


func animate_city_fleet(t, eye):
	var go = t >= 1800.
	tour_bow.visible = t > 2694. and (t < 2727. or t > 2747.)
	tour_cabin.visible = t >= 2726.81 and t < 2745.
	passing_sail.visible = t >= 2110. and t < 2220.
	harbour_cutter.visible = t > 2400. and t < 2540.
	harbour_tender.visible = (t > 1860. and t < 2050.) or (t > 2690. and t < 2750.)
	supply_boat.visible = (t > 2290. and t < 2370.) or (t > 2640. and t < 2860.) or (t > 2907. and t < 2984.)
	if not go:
		return
	sun.rotation_degrees = Vector3(-46, 212, 0)
	if t > 2680.:
		sun.rotation_degrees = Vector3(-43, 214, 0).lerp(Vector3(-41, 268, 0), smoothstep(2820., 2860., t))
	tour_bow.position = (
		eye - Vector3(0, 6.68 - 1.16 * smoothstep(2745., 2751., t) * (1. - smoothstep(2800., 2819., t)), 0)
	)
	tour_bow.rotation.y = 2.997 if t < 2854.51 else .015 + .41 * smoothstep(2910., 2960., t)
	tour_cabin.position = eye + Vector3(-2.35, -5.81, -.47)
	tour_cabin.rotation.y = 1.54
	rose_deck.visible = t < 1820. or (t > 1900. and t < 1981.) or (t > 2100. and t < 2240.)
	rose_deck.position.y = eye.y - 8.3
	rose_deck.rotation.y = 2.93 if t < 2000. else 1.45
	if passing_sail.visible:
		move_tour_vessel(passing_sail, Vector2(3795., -143.), Vector2(1.7, 3.4), 2179., t)
		passing_sail.rotation.z = .14 + .045 * sin(t)
	if harbour_cutter.visible:
		move_tour_vessel(harbour_cutter, Vector2(268, -244), Vector2(-1.3, -3.7), 2480., t)
		harbour_cutter.rotation.z = -.14 + .03 * sin(t)
	if harbour_tender.visible:
		harbour_tender.position = (
			Vector3(4434., .04 * sin(t), 1489.) if t < 2300. else Vector3(-352., .054 * sin(t), 444.)
		)
		harbour_tender.rotation.y = .5 if t < 2300. else -.116
	if supply_boat.visible:
		if t < 2500.:
			move_tour_vessel(supply_boat, Vector2(2015, -575), Vector2(-8.5, 3.25), 2320., t)
		elif t < 2860.:
			supply_boat.position = Vector3(-321.7, .059 * sin(t), 464.)
			supply_boat.rotation.y = 3.034
			supply_boat.scale = Vector3(.8, .88, .82)
		else:
			move_tour_vessel(supply_boat, Vector2(-311., -151.9), Vector2(3.6, 13.6), 2960., t)
		if t < 2500. or t > 2860.:
			supply_boat.scale = Vector3(1.15, 1.04, 1.26) if t < 2500. else Vector3(1.04, 1.09, 1.13)
			var course = -supply_boat.transform.basis.z.normalized()
			water.set_shader_parameter(
				"ferry", Vector4(supply_boat.position.x, supply_boat.position.z, course.x, course.z)
			)
			water.set_shader_parameter("cruise", .86)
	if t > 2023. and t < 2080.:
		water.set_shader_parameter(
			"passing", Vector4(4350. - (t - 2040.) * 2.66, 1340. - (t - 2040.) * 7., -.35, -.937)
		)
	if t > 2860.:
		tour_bow.position.y = eye.y - 6.18 + .11 * sin(t * .44) + .63 * (1. - smoothstep(2950., 2958., t))
		tour_bow.rotation.y -= .31 * smoothstep(2954., 2960., t)
		sun.rotation_degrees = Vector3(-47, 129, 0)
	if t > 2700. and t < 2825.:
		water.set_shader_parameter("breeze", .54)


var wheel_frame = Node3D.new()
var wheel_hub
var gondolas = []
var wheel_crowd
var park_tower
var park_shore = Node3D.new()
var park_ferries = []


func place_landmark(group, x, z, landmark_yaw):
	var b = gear_piece(self, group, group)
	b.layers = 1
	b.position = Vector3(x, 0., z)
	b.rotation.y = landmark_yaw
	b.visibility_range_end = 1700.
	return b


func build_luna_park():
	add_child(wheel_frame)
	wheel_frame.position = Vector3(-521, 23, -902)
	wheel_frame.rotation.y = .55
	wheel_frame.scale = Vector3(.863, .863, .94)
	wheel_hub = Node3D.new()
	wheel_hub.name = "Rim"
	wheel_frame.add_child(wheel_hub)
	waterfront.assembly.install(wheel_hub, asset_path, load_texture, ["wheel512.bin"])
	for j in 24:
		var b = gear_piece(wheel_frame, "Car72" + str(j % 4), "Gondola")
		b.scale = Vector3(.847, .889, .847)
		b.layers = 1
		b.visibility_range_end = 1480.
		b.visibility_range_end_margin = 107.
		gondolas.append(b)
	spin_wheel(0.)
	for row in [
		["Jetty72", -461., -850., -.73, "Milsons Point"],
		["Point72", -804., -882., 1.38, "McMahons Point"],
		["Point72", -1773., 7., 1.21, "Balmain East"],
		["Hall72", -1371., 837., -.48, "Barangaroo Wharf 1"],
		["Hall72", -1369., 890., -.48, "Barangaroo Wharf 2"],
		["Jetty72", -1527., 1264., -.12, "Pyrmont Bay"]
	]:
		if row[4] == "Pyrmont Bay":
			continue
		var p = place_landmark(row[0], row[1], row[2], row[3])
		if row[0] == "Hall72":
			p.scale.y = 1.36
			p.hide()
			continue
		if row[0] == "Point72":
			p.scale.y = 1.21
		if row[4] == "Milsons Point":
			p.hide()
		for side in [1, -1]:
			if row[0] == "Jetty72":
				continue
			if row[0] == "Hall72":
				for xx in [-11]:
					attach_sign(p, row[4], Vector3(xx, 5.45, 5.46 * side), .017, 0. if side > 0 else PI)
			if row[0] == "Point72":
				attach_sign(p, row[4], Vector3(0, 5.45, 5.456 * side), .017, 0. if side > 0 else PI)
		park_ferries.append(p)
	place_landmark("Fenders72", -479, -851, -.72)
	# Cape Bowling Green and the jetty are now permanent waterfront scenery.
	tour_extras.add_child(park_shore)
	wheel_crowd = gear_piece(park_shore, "Deck72", "DayPassengers")
	park_tower = gear_piece(park_shore, "Barque", "TallShip")
	park_tower.hide()
	park_tower.layers = 1
	park_tower.position = Vector3(-1476, 0, 1265)
	park_tower.rotation.y = 1.65
	park_tower.scale = Vector3(.62, .68, .55)


func spin_wheel(t):
	var a = t * .036
	wheel_hub.rotation.z = -a
	for j in gondolas.size():
		var b = a + j * TAU / float(gondolas.size())
		gondolas[j].position = Vector3(19.64 * sin(b), 19.64 * cos(b), 0)
		gondolas[j].rotation.z = .018 * sin(2.017 * t + .827 * j) + .008 * cos(1.44 * t + b)


func animate_luna_park(t, eye):
	park_shore.visible = t >= 3000.
	spin_wheel(t)
	env.sky.sky_material.set_shader_parameter("cloud", 0.)
	if not park_shore.visible:
		return
	var j = 0
	while j + 2 < TourPath.WHEEL.size() and t >= TourPath.WHEEL[j + 1][0]:
		j += 1
	var a = TourPath.WHEEL[j]
	var b = TourPath.WHEEL[j + 1]
	var angle = lerpf(a[1], b[1], smoothstep(a[0], b[0], t))
	tour_bow.rotation.y = -deg_to_rad(angle)
	tour_bow.position = eye - Vector3(0, 5.81 + .112 * sin(t * .66) + .59 * (1. - smoothstep(3000., 3038., t)), 0)
	tour_bow.position.y -= .64 * smoothstep(6600., 6630., t)
	wheel_crowd.transform = tour_bow.transform
	wheel_crowd.rotation.y = -deg_to_rad(53. if t < 3150. else (-116. if t < 4000. else 117.))
	wheel_crowd.position.y -= .11
	wheel_crowd.visible = (t >= 3082. and t < 3094.) or (t >= 3207. and t < 3217.) or (t >= 4163. and t < 4179.)
	park_tower.position.y = .09 * sin(t)
	park_tower.rotation.z = .016 * sin(t * .5)
	if t >= 3340. and t < 3420.:
		supply_boat.visible = true
		move_tour_vessel(supply_boat, Vector2(-1610, -44), Vector2(1.2, -7.3), 3400., t)
		supply_boat.scale = Vector3.ONE
		var forward = -supply_boat.transform.basis.z.normalized()
		water.set_shader_parameter(
			"ferry", Vector4(supply_boat.position.x, supply_boat.position.z, forward.x, forward.z)
		)
		water.set_shader_parameter("cruise", .81)
	var overcast = (
		smoothstep(3140., 3220., t) * .23 + .21 * smoothstep(3400., 3500., t) + .50 * smoothstep(3980., 4060., t)
	)
	sun.rotation_degrees = Vector3(-47, 129, 0).lerp(Vector3(-49, -83, 0), smoothstep(3000., 3030., t))
	sun.light_energy = 1.95 - overcast * 1.48
	env.sky.sky_material.set_shader_parameter("cloud", overcast * .71)
	env.ambient_light_energy = .53 + overcast * .22
	env.fog_density = .000052 + overcast * .000061
	env.adjustment_saturation = 1.04 - overcast * .17
	env.sky.sky_material.set_shader_parameter("northern_light", 1. - smoothstep(3010., 3050., t) * .56)
	env.sky.sky_material.set_shader_parameter("clearing", .15 - .14 * overcast)
	env.sky.sky_material.set_shader_parameter("tour_haze", .09 + overcast * .39)
	water.set_shader_parameter("breeze", .59 + .27 * sin(.018 * t))


func near_luna_park(p):
	if p.x < -1850. or p.x > -350. or p.y < -960. or p.y > 1340.:
		return false
	for w in park_ferries:
		var d = (p - Vector2(w.position.x, w.position.z)).rotated(w.rotation.y).abs()
		if d.x < (27.4 if w.mesh == kit["Hall72"] else 16.5) and d.y < 6.5:
			return true
	for w in [[-479., -851., -.72, 6.6, 5.2], [-1509., 1281., 0., 4., 4.]]:
		var d = (p - Vector2(w[0], w[1])).rotated(w[2]).abs()
		if d.x < w[3] and d.y < w[4]:
			return true
	return false


var pilot_boat
var lookout_deck
var stern_gallery


func build_pilot_boat():
	stern_gallery = gear_piece(tour_berths[0], "Terrace73", "Gallery")
	stern_gallery.layers = 1
	attach_sign(stern_gallery, "Celebrity  ECLIPSE", Vector3(0, 11.3, 154.16), .034, 0)
	pilot_boat = tour_piece("Pilot73")
	attach_sign(pilot_boat, "SHANE  GOULD", Vector3(0., 4.39, -3.04), .009, PI)
	pilot_boat.get_child(0).modulate = Color("#202932")
	lookout_deck = gear_piece(tour_bow, "Fore73", "Lookout")


func animate_pilot_boat(t, eye):
	passing_sail.scale = Vector3.ONE
	pilot_boat.visible = t >= 4888.01 and t <= 4895.
	lookout_deck.visible = t >= 4975. and t < 5150.
	lookout_guest.visible = lookout_deck.visible
	lookout_guest.position.z = 3.76 * smoothstep(5106., 5114., t)
	stern_gallery.visible = t >= 4200.
	if t < 4200.:
		return
	var day = smoothstep(4390., 4510., t)
	var clear = smoothstep(4900., 5070., t)
	sun.light_energy = 0.56 + day * 1.43
	env.sky.sky_material.set_shader_parameter("cloud", .667 - .53 * day - .13 * clear)
	env.sky.sky_material.set_shader_parameter("clearing", .02 + .45 * day + .50 * clear)
	env.sky.sky_material.set_shader_parameter("tour_haze", .46 - .36 * day)
	env.ambient_light_energy = .75 - .16 * day
	env.fog_density = .00011 - .000047 * day
	env.adjustment_saturation = .88 + .21 * day
	tour_bow.visible = t < 4340. or (t > 4380. and t < 4450.) or (t > 4498. and t < 4559.) or t >= 4975.
	if t >= 5090. and t < 5121.:
		tour_bow.position.y -= .34
	if pilot_boat.visible:
		pilot_boat.rotation.y = -deg_to_rad(8.)
		pilot_boat.position = eye + Vector3(-1.34, -6.4 + .063 * sin(t), 9.5)
	if t >= 4920. and t < 4940.:
		harbour_tender.visible = true
		harbour_tender.position = Vector3(-351, .05 * sin(t * 1.3), 459)
		harbour_tender.rotation.y = -.11
	if t >= 5220. and t < 5270.:
		passing_sail.visible = true
		move_tour_vessel(passing_sail, Vector2(804, -429), Vector2(-2.8, -1.3), 5250., t)
		passing_sail.scale = Vector3.ONE * 2.25
		passing_sail.rotation.z = .12 + .035 * sin(t)


var ferry_flag
var emerald_ferry
var lookout_guest
var side_materials = []
var last_sun = -1.


func update_west_light():
	var west_light = smoothstep(-.1, .59, -sun.transform.basis.z.x)
	if absf(west_light - last_sun) < .001:
		return
	last_sun = west_light
	for m in side_materials:
		m.set_shader_parameter("western_light", west_light)


var cafe_materials = []
var awning_materials = []
var stern_rail
var fore_rail
var manly_jetty
var manly_launches = []
var manly_anchorage = []
var manly_express
var wharf_apron


func build_manly():
	for mooring_index in manly_moorings.size():
		var mooring_row = manly_moorings[mooring_index]
		var moored_vessel = Node3D.new()
		moored_vessel.name = "ManlyAnchor"
		add_child(moored_vessel)
		moored_vessel.position = Vector3(mooring_row[0], 0., mooring_row[1])
		moored_vessel.rotation.y = mooring_row[2]
		moored_vessel.scale = Vector3.ONE * mooring_row[3]
		manly_anchorage.append(moored_vessel)
	var eastern_pines = gear_piece(self, "Grove78", "EasternPines")
	# The former balcony collection included disconnected upper floors.
	# The integrated Corso envelopes use the same datums as the shore kit.
	eastern_pines.layers = 1
	eastern_pines.hide()
	for launch_index in 2:
		var manly_skiff = tour_piece("Launch78" if launch_index == 0 else "Cruise78")
		manly_skiff.scale = Vector3.ONE * (.596 if launch_index == 0 else .723)
		manly_skiff.hide()
		manly_launches.append(manly_skiff)
	manly_express = tour_piece("Express78")
	manly_express.visible = false
	wharf_apron = gear_piece(tour_bow, "Apron78", "Promenade")
	wharf_apron.visible = false
	preload("res://scripts/traffic/first_fleet.gd").decorate(self, manly_express)
	lookout_guest = gear_piece(tour_bow, "Guest74", "Passenger")
	manly_jetty = gear_piece(self, "Landing74", "ManlyWest")
	manly_jetty.position = point(MANLY_WHARF, 0.)
	manly_jetty.rotation.y = -MANLY_AXIS
	manly_jetty.layers = 1
	var north_terrace = gear_piece(self, "Cafe78", "NorthTerrace")
	north_terrace.layers = 1
	north_terrace.transform = manly_jetty.transform.translated_local(Vector3(0., 0., 28.5))
	north_terrace.visibility_range_end = 1450.
	stern_rail = tour_piece("Stern82")
	stern_rail.layers = 2
	stern_rail.visible = false
	fore_rail = tour_piece("Rail81")
	fore_rail.layers = 2
	fore_rail.visible = false
	attach_sign(fore_rail, "KEEP CLEAR", Vector3(2.88, 4.119, -3.77), .00225, 0.)
	var rail_lettering = fore_rail.get_child(-1)
	rail_lettering.outline_size = 0
	rail_lettering.rotation.x = -PI * .5
	rail_lettering.modulate = Color("#5e3929")
	attach_sign(fore_rail, "MUSTER HERE", Vector3(.89, 4.411, -4.466), .00047, 0.)
	fore_rail.get_child(-1).outline_size = 0
	fore_rail.get_child(-1).modulate = Color("#883c31")
	var south_gate = gear_piece(manly_jetty, "Gate82", "SouthGate")
	south_gate.layers = 1
	south_gate.visibility_range_end = 1300.
	attach_sign(south_gate, "Manly", Vector3(12.347, 9.33, 35.02), .017, -PI * .5)
	south_gate.get_child(-1).outline_size = 0
	manly_jetty.visibility_range_end = 1450.
	emerald_ferry = tour_piece("Emerald74")
	ferry_flag = gear_piece(emerald_ferry, "Ensign74", "Signal")
	ferry_flag.layers = 1
	for side in [-1, 1]:
		attach_sign(emerald_ferry, "CLONTARF", Vector3(0, 9.83, side * 20.42), .0068, PI if side < 0 else 0.)
		var emerald_label = emerald_ferry.get_child(-1)
		emerald_label.modulate = Color("#3f3a32")
		emerald_label.outline_size = 0
		attach_sign(emerald_ferry, "CLONTARF", Vector3(side * 7.49, 3.05, -19.18), .008, PI * .5 * side)
		emerald_ferry.get_child(-1).modulate = Color("#dcc595")
		emerald_ferry.get_child(-1).outline_size = 0


func ferry_distance_at(t):
	var acceleration_time = clampf(t - 6316., 0., 8.)
	var braking_time = clampf(t - 6370., 0., 8.)
	return (
		.32 * acceleration_time * acceleration_time
		+ 5.12 * clampf(t - 6324., 0., 54.)
		- .32 * braking_time * braking_time
	)


# The express departs on the starboard side of the visible wharf.
# Match the existing straight run with a continuous speed and tangent.
func manly_departure(t: float) -> Vector2:
	return manly_local(express_position(t))


func express_position(t: float) -> Vector2:
	var path = [
		[6210., 6255., -6242., 0., 0.],
		[6220., 6255., -6221., 0., 3.7],
		[6228., 6248., -6188., -2.63, 3.95],
		[6233., 6229., -6176., -5.41, 1.37],
		[6238., 6199., -6169., -5.34, 2.],
		[6242., 6183.5, -6154., -2.32, 5.8],
		[6246., 6179., -6126., 0., 320. / 36.]
	]
	if t >= 6246.:
		return Vector2(6179. + 27. * smoothstep(6269., 6296., t), -6126. + (320. / 36.) * (t - 6246.))
	var j = 0
	while j + 2 < path.size() and t > path[j + 1][0]:
		j += 1
	var a = path[j]
	var b = path[j + 1]
	var h = b[0] - a[0]
	var u = clampf((t - a[0]) / h, 0., 1.)
	var v = Vector2(a[1], a[2]).lerp(Vector2(b[1], b[2]), smoothstep(0., 1., u))
	return v + u * (1. - u) * h * ((1. - u) * Vector2(a[3], a[4]) - u * Vector2(b[3], b[4]))


func animate_manly(t, eye):
	passenger_deck.visible = t >= 6600.
	emerald_ferry.visible = t >= 6000. and t < 6375.
	env.sky.sky_material.set_shader_parameter(
		"inlet_light", smoothstep(6160., 6250., t) * (1. - smoothstep(6380., 6460., t))
	)
	if t < 5400.:
		return
	var strait = smoothstep(5420., 5590., t) * (1. - smoothstep(5950., 6110., t))
	var bay = smoothstep(6000., 6190., t) * (1. - smoothstep(6355., 6490., t))
	env.sky.sky_material.set_shader_parameter("northern_light", .44 + .29 * bay)
	water.set_shader_parameter("breeze", .65 + .37 * strait + .048 * bay + .085 * sin(t * .081))
	env.sky.sky_material.set_shader_parameter("cloud", .04 + .23 * strait + .04 * bay)
	env.sky.sky_material.set_shader_parameter("clearing", .93 - .26 * strait - .16 * bay)
	env.sky.sky_material.set_shader_parameter("tour_haze", .065 + .12 * strait)
	env.fog_density = .000052 + strait * .000034
	env.ambient_light_energy = .59 - .16 * bay
	env.adjustment_saturation = 1.09 + .12 * bay
	env.adjustment_contrast = 1.175 + .07 * bay
	sun.rotation_degrees = Vector3(-49, -83, 0).lerp(Vector3(-47, -71, 0), smoothstep(5600., 6100., t))
	tour_bow.visible = (
		t < 5480.
		or (t > 5525. and t < 5557.)
		or (t > 5610. and t < 6190.)
		or (t > 6323. and t < 6337.)
		or t > 6473.
	)
	if t >= 6600.:
		tour_bow.hide()
		passenger_deck.transform = tour_bow.transform
		passenger_deck.rotation.y -= deg_to_rad(
			(
				2.2
				- 14. * (1. - smoothstep(6660., 6710., t)) * smoothstep(6630., 6660., t)
				+ 7. * smoothstep(6792., 6808., t) * (1. - smoothstep(6814., 6831., t))
			)
		)
		passenger_deck.position.y = (
			eye.y
			- 6.405
			- .19 * smoothstep(6761., 6779., t) * (1. - smoothstep(6781., 6798., t))
			- .038 * sin(t * .66)
			- .36 * (1. - smoothstep(6630., 6695., t))
			+ .071 * smoothstep(6795., 6809., t) * (1. - smoothstep(6813., 6827., t))
		)
		var approach_mix = smoothstep(6728., 6740., t) * (1. - smoothstep(6805., 6810., t))
		var vessel_bearing = (
			camera_adjustment(t) + 209.4 + 2.6 * smoothstep(6750., 6775., t) + 8.6 * smoothstep(6779., 6795., t)
		)
		passenger_deck.rotation.y = lerp_angle(passenger_deck.rotation.y, -deg_to_rad(vessel_bearing), approach_mix)
		passenger_deck.position.y = lerpf(
			passenger_deck.position.y,
			(
				eye.y
				- 6.42
				- .04 * smoothstep(6740., 6750., t)
				- .27 * smoothstep(6759., 6765., t) * (1. - smoothstep(6777., 6784., t))
				- .13 * smoothstep(6780., 6783., t) * (1. - smoothstep(6784., 6787., t))
				- .035 * sin(t * .66)
			),
			approach_mix
		)
		var heads_blend = smoothstep(6600., 6630., t)
		env.sky.sky_material.set_shader_parameter("cloud", .04 + .074 * heads_blend)
		env.sky.sky_material.set_shader_parameter("clearing", .93 - .17 * heads_blend)
		env.adjustment_saturation = 1.09 + .07 * heads_blend
		water.set_shader_parameter("breeze", .65 + .116 * heads_blend + .065 * sin(t * .081))
	if t >= 7535.:
		passenger_deck.hide()
		var terminal_weight = smoothstep(7535., 7548., t) * (1. - smoothstep(7567., 7574., t))
		env.tonemap_exposure *= 1. + .124 * terminal_weight
	if t >= 6993.:
		var bow_depth = sample_angle(t, 3)
		passenger_deck.position.y = lerpf(passenger_deck.position.y, eye.y - bow_depth, smoothstep(6993., 6996., t))
		var city_weight = smoothstep(6993., 7002., t)
		env.fog_density = lerpf(env.fog_density, .000029, city_weight)
		env.fog_light_color = Color("b3c5d5")
		env.sky.sky_material.set_shader_parameter("cloud", .114 - .013 * city_weight)
		env.adjustment_contrast = lerpf(env.adjustment_contrast, 1.19, city_weight)
	for awning_fabric in awning_materials:
		awning_fabric.set_shader_parameter("flag_clock", t - 6300.)
	if t >= 6306.8 and t < 6320.93:
		env.adjustment_saturation = 1.06
		env.adjustment_contrast = 1.19
	var berth_sky = (
		smoothstep(6265., 6278., t) * (1. - smoothstep(6300.64, 6300.66, t))
		+ smoothstep(6306.78, 6306.8, t) * (1. - smoothstep(6320.92, 6320.93, t))
	)
	env.sky.sky_material.set_shader_parameter(
		"manly_approach", berth_sky * (.08 + .92 * smoothstep(6306.78, 6306.8, t))
	)
	water.set_shader_parameter("manly_approach", berth_sky)
	var rear_blend = smoothstep(6320.92999, 6320.93, t) * (1. - smoothstep(6356., 6364., t))
	if rear_blend > .0:
		env.ambient_light_energy = lerpf(env.ambient_light_energy, .42, rear_blend)
		env.adjustment_contrast = lerpf(env.adjustment_contrast, 1.16, rear_blend)
		sun.rotation_degrees = sun.rotation_degrees.lerp(Vector3(-43., -146., 0.), rear_blend)
	stern_rail.visible = t >= 6320.93 and t < 6365.
	if stern_rail.visible:
		stern_rail.position = (
			eye + Vector3(0., -.012 + .022 * sin(1.81 * t) - .44 * (1. - smoothstep(6341., 6345., t)), 0.)
		)
		stern_rail.rotation.y = (
			-MANLY_AXIS + deg_to_rad(-.7 + 11. * smoothstep(6345., 6351., t) - 14. * smoothstep(6352., 6359., t))
		)
	var departure_blend = smoothstep(6320.92999, 6320.93, t) * (1. - smoothstep(6357., 6366., t))
	for cafe_material in cafe_materials:
		cafe_material.set_shader_parameter("backlight_gain", departure_blend)
	fore_rail.visible = t >= 6300.66 and t < 6306.80
	if fore_rail.visible:
		fore_rail.position = eye - Vector3(0, 6.44, 0)
		fore_rail.rotation.y = -.205 - MANLY_AXIS
		fore_rail.position += Vector3(.103, 0., .038)
		fore_rail.rotation.z = .039
		sun.rotation_degrees = Vector3(-47, -52, 0)
		env.ambient_light_energy = .68
		env.adjustment_saturation = 1.04
		env.adjustment_contrast = 1.13
		env.sky.sky_material.set_shader_parameter("wharf_light", .76)
	update_west_light()
	if emerald_ferry.visible:
		for flag_surface in ferry_flag.mesh.get_surface_count():
			ferry_flag.mesh.surface_get_material(flag_surface).set_shader_parameter("flag_clock", t - 6280.)
		clontarf_pose(t, emerald_ferry)
		var emerald_angle = -emerald_ferry.rotation.y
		var approach = clampf((6318. - t) / 64., 0., 1.)
		water.set_shader_parameter(
			"ferry",
			Vector4(emerald_ferry.position.x, emerald_ferry.position.z, sin(emerald_angle), -cos(emerald_angle))
		)
		water.set_shader_parameter("cruise", .001 + 1.32 * approach)
	if t >= 6375. and t < 6500.:
		# Leave the passenger lens active as the receding ferry leaves the frustum.
		water.set_shader_parameter("cruise", .001)
		water.set_shader_parameter("ferry", Vector4(11000., 11000., 0., 1.))
	if t >= 5410. and t < 5580.:
		passing_sail.visible = true
		passing_sail.scale = Vector3.ONE * (1.85 if t > 5480. else 1.21)
		move_tour_vessel(
			passing_sail,
			Vector2(3150, -466) if t > 5480. else Vector2(2645, -353),
			Vector2(2.3, 1.5),
			5510. if t > 5480. else 5440.,
			t
		)
		passing_sail.rotation.z = .18 + .044 * sin(t * .85)


func clontarf_pose(t, clontarf_hull):
	var approach = clampf((6318. - t) / 64., 0., 1.)
	var run = 128. * approach * approach
	var turn_weight = smoothstep(6255., 6276., t) * (1. - smoothstep(6296., 6318., t))
	var approach_to_berth = smoothstep(6283., 6305., t) * (1. - smoothstep(6316., 6331., t))
	var emerald_angle = .194 + .101 * turn_weight + .212 * approach_to_berth
	clontarf_hull.position = Vector3(
		6188.5 - .19 * run + 7. * (1. - smoothstep(6200., 6254., t)), .056 * sin(t * .92), -6231. + run
	)
	clontarf_hull.position.x -= 2.37 * turn_weight + 1.26 * smoothstep(6296., 6307., t)
	var lead_in = 1. - smoothstep(6250., 6279., t)
	clontarf_hull.position.x -= 101. * lead_in
	clontarf_hull.position.z += 88. * lead_in + ferry_distance_at(t)
	clontarf_hull.position.x += 1.88 * smoothstep(6285., 6294., t) * (1. - smoothstep(6300., 6306., t))
	clontarf_hull.position.x -= (
		5.13 * approach_to_berth + 7.32 * smoothstep(6310., 6321., t) * (1. - smoothstep(6321., 6344., t))
	)
	clontarf_hull.position.z += (
		3. * smoothstep(6275., 6290., t) * (1. - smoothstep(6313., 6319., t))
		+ 15.2 * smoothstep(6310., 6321., t) * (1. - smoothstep(6321., 6344., t))
	)
	clontarf_hull.position.z -= 24. * smoothstep(6253., 6275., t) * (1. - smoothstep(6316., 6344., t))
	clontarf_hull.scale = Vector3(.936, .956, 1.)
	clontarf_hull.position.x -= 6.45 * smoothstep(6276., 6290., t) * (1. - smoothstep(6316., 6328., t))
	clontarf_hull.position.z += 28.5 * smoothstep(6254., 6275., t) * (1. - smoothstep(6319., 6341., t))
	clontarf_hull.position = point(
		manly_local(Vector2(clontarf_hull.position.x, clontarf_hull.position.z)), clontarf_hull.position.y
	)
	clontarf_hull.rotation.y = -emerald_angle - MANLY_AXIS
	clontarf_hull.rotation.z = .008 * sin(t * 1.14)


# The survey and player share a track and mesh. Keep the ridden vessel outside the camera-only hierarchy.
var ferry_local = false
var local_ferry
var ferry_route_time = 0.
var ferry_speed = 0.
var ferry_centre = Vector2.ZERO
var ferry_heading = 0.


func clear_local_ferry():
	ferry_local = false
	if is_instance_valid(local_ferry):
		local_ferry.hide()
	if water != null:
		water.set_shader_parameter("local_ferry_speed", 0.)


func in_ferry(x, c, a, r):
	var rel = (x - c).rotated(-a).abs()
	var beam = 7.48 - 2.24 * smoothstep(19., 28., rel.y)
	return rel.x < beam + r and rel.y < 28.35 + r


func pass_ferry(dt):
	var future = minf(6378., ferry_route_time + dt)
	clontarf_pose(future, local_ferry)
	var ahead = Vector2(local_ferry.position.x, local_ferry.position.z)
	if dt > 0. and in_ferry(pos, ahead, -local_ferry.rotation.y, 2.5):
		clontarf_pose(ferry_route_time, local_ferry)
		ahead = ferry_centre
	else:
		ferry_route_time = future
	ferry_speed = 0. if dt <= 0. else minf(6.5, ferry_centre.distance_to(ahead) / dt)
	ferry_centre = ahead
	ferry_heading = -local_ferry.rotation.y
	local_ferry.position.y += .062 * sin(clock * 1.15)
	local_ferry.rotation.z += .004 * sin(clock * 1.31)
	for j in ferry_flag.mesh.get_surface_count():
		ferry_flag.mesh.surface_get_material(j).set_shader_parameter("flag_clock", clock)
	water.set_shader_parameter(
		"local_ferry_pose", Vector4(ferry_centre.x, ferry_centre.y, sin(ferry_heading), -cos(ferry_heading))
	)
	water.set_shader_parameter("local_ferry_speed", 1. + ferry_speed)


func board_ferry(instant):
	if not is_instance_valid(local_ferry):
		local_ferry = emerald_ferry.duplicate()
		local_ferry.name = "Clontarf"
		add_child(local_ferry)
	ferry_route_time = instant
	pass_ferry(0.)
	var original = tour_pose(instant)[1]
	var start = Vector2(original[0], original[2])
	# The row of timber fenders cuts across the southward line of sight. Launch just clear of it.
	if instant < 6320.93 and not (instant >= 6300.66 and instant < 6306.8):
		start = manly_local(Vector2(6188., -6276.5))
	for candidate in [start, manly_local(Vector2(6184., -6274.5)), manly_local(Vector2(6162., -6252.5))]:
		if not safe(candidate) or near_hull(candidate) or in_ferry(candidate, ferry_centre, ferry_heading, 3.):
			continue
		ferry_local = true
		local_ferry.show()
		pos = candidate
		var target = ferry_centre if instant < 6320.93 else manly_local(Vector2(6214., -6201.))
		if (instant >= 6320.93 and instant < 6341.) or (instant >= 6300.66 and instant < 6306.8):
			target = Vector2(original[3], original[5])
		yaw = atan2(target.x - pos.x, pos.y - target.y)
		mode = 1
		drift = Vector2.ZERO
		speed = 0.
		racing = false
		return
	clear_local_ferry()


# Return passage, metres. Positions are reference estimates.

#endregion

#region Channel markers and ferry deck

var passage_markers = [Vector2(4765.53, -2560.91), Vector2(4411.49, -2087.80)]
var green_beacon = Node3D.new()
var passage_launch
var passage_offset = 0.
var passage_centre = Vector2.ZERO
var passage_axis = Vector2.RIGHT
# Pile positions in the local metre projection.
var marker_piles = [Vector2(4534.19, -1810.91), Vector2(5231.1, -1664.64)]


func build_channel_markers():
	build_cruisers()
	build_passenger_deck()
	add_child(green_beacon)
	var lattice = Node3D.new()
	add_child(lattice)
	lattice.position = point(passage_markers[1], 0.)
	for base in [green_beacon, lattice]:
		var fixed = base == lattice
		var h = 4.74 if fixed else 1.19
		var g = "196a48" if fixed else "198946"
		if fixed:
			for j in 3:
				var a = j * TAU / 3.
				var v = Vector3(.37 * cos(a), 0, .37 * sin(a))
				part(base, v + Vector3.UP * .28, Vector3(.19, 2.36, .19), "624632", 2)
				part(base, v + Vector3.UP * 2.78, Vector3(.167, 3.37, .167), "e6e0cf", 2)
			for y in [1.57, 3.41, 4.37]:
				part(base, Vector3.UP * y, Vector3(1.07, .12, 1.07), "e4dfd5", 2)
		else:
			part(base, Vector3.UP * .12, Vector3(2.22, .75, 2.22), "264733", 2)
			part(base, Vector3.UP * .51, Vector3(2.18, .22, 2.18), g, 2)
			part(base, Vector3.UP * .84, Vector3(1.35, .51, 1.35), g, 2)
		part(base, Vector3.UP * (h + .44), Vector3(.73, 1.68, .73), g, 2)
		for y in [h, h + .89]:
			part(base, Vector3.UP * y, Vector3(1.53, .08, 1.53), g, 2)
		for j in 8:
			var a = TAU * j / 8.
			part(base, Vector3(.69 * cos(a), h + .45, .69 * sin(a)), Vector3(.049, 1., .049), g, 2)
		part(base, Vector3.UP * (h + 1.43), Vector3(.29, .52, .29), "d6ebd8", 2)
		part(base, Vector3.UP * (h + 1.99), Vector3(.53, .59, .53), g, 2)
	passage_launch = gear_piece(self, "Emerald74", "ChannelFerry")
	passage_launch.layers = 1
	passage_launch.scale = Vector3(.625, .67, .624)
	passage_launch.visibility_range_end = 2400.
	animate_passage(0.)


func animate_passage(t):
	if wheel_hub != null and not ferry_tour:
		spin_wheel(t)
	city_berths.tick(t)
	seagulls.update(t)
	shore_plants.move(t, sea_state())
	update_quay(t)
	update_fairlight(t)
	animate_hall(t)
	place_vessel(t)
	var phase = (t - 6776.) * .01822 - .852
	passage_axis = Vector2(cos(phase), sin(phase))
	passage_centre = Vector2(5095., -1882.5) + 465. * Vector2(passage_axis.y, -passage_axis.x)
	passage_launch.position = point(passage_centre, .063 * sin(1.66 * t))
	passage_launch.rotation = Vector3(
		.006 * sin(t * 1.9), atan2(passage_axis.x, passage_axis.y), .012 * sin(t * .96)
	)
	green_beacon.position = point(passage_markers[0], .14 * sin(1.74 * t) + .05 * cos(t * 3.29))
	green_beacon.rotation = Vector3(.073 * cos(1.74 * t), .32, .084 * sin(t * 2.3))
	water.set_shader_parameter(
		"passing_launch", Vector4(passage_centre.x, passage_centre.y, passage_axis.x, passage_axis.y)
	)


func passage_wave(q):
	var delta = q - passage_centre
	if delta.length_squared() > 102400.:
		return 0.
	var back = -delta.dot(passage_axis)
	if back < 6.:
		return 0.
	var radial = Vector2(q.x - 5095., q.y + 1882.5)
	var along = 465. * atan2(back, 465. + delta.cross(passage_axis))
	var lateral = absf(radial.length() - 465.)
	var travel = maxf(0., along - 16.)
	var wake_band = (lateral - 3.65 - .156 * travel) / (1.18 + .023 * travel)
	return smoothstep(6., 19., along) * (1. - smoothstep(73., 302., along)) * exp(-wake_band * wake_band)


# Return ferry. A curved white cover sits behind two short brass-capped bulwarks.
var passenger_deck = Node3D.new()


func add_deck_edge(a, b, width, height, tone):
	var beam = part(passenger_deck, (a + b) * .5, Vector3(width, height, a.distance_to(b) + .009), tone)
	beam.rotation.y = atan2(b.x - a.x, b.z - a.z)
	beam.layers = 2
	beam.material_override.roughness = .54


func build_passenger_deck():
	preload("res://scripts/harbour/foreshore.gd").new().install(
		passenger_deck, asset_path, load_texture, ["deck151.bin"], 2
	)
	quayfleet.add_child(passenger_deck)
	passenger_deck.hide()
	var mesh = SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 28:
		var a = -3.745 + .2675 * j
		var b = a + .2675
		var edgeA = Vector3(a, 4.005 - .004 * a * a, -7.87 + .032 * a * a)
		var edgeB = Vector3(b, 4.005 - .004 * b * b, -7.87 + .032 * b * b)
		var aft = Vector3(a, 4.005 - .004 * a * a, -5.658)
		var aftB = Vector3(b, 4.005 - .004 * b * b, -5.658)
		for edge_point in [edgeA, edgeB, aft, aft, edgeB, aftB]:
			mesh.add_vertex(edge_point)
	mesh.generate_normals()
	var cover = MeshInstance3D.new()
	cover.mesh = mesh.commit()
	cover.layers = 2
	var enamel = StandardMaterial3D.new()
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	enamel.albedo_color = Color("f0eded")
	enamel.roughness = .73
	cover.material_override = enamel
	passenger_deck.add_child(cover)
	for side in [-1., 1.]:
		var last = Vector3(3.68 * side, 4.10, -7.38)
		for j in 9:
			var angle = minf(j + 1, 6.) * .225
			var end = Vector3(
				side * (3.68 + 1.48 * sin(angle)), 4.10, -7.38 + 1.40 * (1. - cos(angle)) + maxf(0., j - 5.) * 1.28
			)
			add_deck_edge(last - Vector3.UP * .19, end - Vector3.UP * .19, .11, .75, "d8ab54")
			add_deck_edge(last - Vector3.UP * .134, end - Vector3.UP * .134, .117, .047, "bc9746")
			add_deck_edge(last + Vector3.UP * .195, end + Vector3.UP * .195, .135, .047, "debb74")
			add_deck_edge(last + Vector3.UP * .213, end + Vector3.UP * .213, .142, .016, "e8cd82")
			add_deck_edge(last - Vector3.UP * .12, last + Vector3(.008, -.12, .02), .14, .63, "d8af6d")
			add_deck_edge(last + Vector3.UP * .108, end + Vector3.UP * .108, .117, .035, "9b6d37")
			last = end

		var rail_joint = Vector3(side * 4.73, 4.14, -6.87)
		for j in 5:
			var joint_offset = Vector3(side * .044, 0, .042)
			var pin = part(passenger_deck, rail_joint + joint_offset * j, Vector3(.095, .128, .095), "f1dfb8", 2)
			pin.layers = 2
		add_deck_edge(rail_joint + Vector3(.0, -.1, .12), rail_joint + Vector3(.0, -.1, .29), .08, .29, "e3d7b8")


var moored_cruiser


func build_cruisers():
	white_flybridge = gear_piece(self, "Flybridge96", "WhiteFlybridge")
	preload("res://scripts/traffic/first_fleet.gd").marque(self, white_flybridge)
	white_flybridge.layers = 1
	white_flybridge.visibility_range_end = 2100.
	moored_cruiser = gear_piece(self, "Cruise78", "Channel cruiser")
	moored_cruiser.layers = 1
	moored_cruiser.scale = Vector3(2.12, 2.33, 2.45)
	moored_cruiser.position = Vector3(2121., .1, -585.)
	moored_cruiser.visibility_range_end = 2700.


# Local metre spline. Relative time samples from the observed yacht crossing.
var white_flybridge
var track_position = Vector2.ZERO
var track_direction = Vector2.RIGHT
var track_velocity = 0.


func sample_vessel_track(t):
	var i = 0
	while i + 2 < TourPath.PASSAGE.size() and TourPath.PASSAGE[i + 1][0] < t:
		i += 1
	var a = TourPath.PASSAGE[i]
	var b = TourPath.PASSAGE[i + 1]
	var c = TourPath.PASSAGE[maxi(i - 1, 0)]
	var d = TourPath.PASSAGE[mini(i + 2, TourPath.PASSAGE.size() - 1)]
	var h = b[0] - a[0]
	var v = clampf((t - a[0]) / h, 0., 1.)
	var m = Vector2(b[1] - c[1], b[2] - c[2]) * (h / (b[0] - c[0]))
	var n = Vector2(d[1] - a[1], d[2] - a[2]) * (h / (d[0] - a[0]))
	if i == 0:
		m = Vector2.ZERO
	if i + 2 == TourPath.PASSAGE.size():
		n = Vector2.ZERO
	return (
		Vector2(a[1], a[2]).lerp(Vector2(b[1], b[2]), v * v * (3. - 2. * v)) + v * (1. - v) * ((1. - v) * m - v * n)
	)


func place_vessel(t):
	if white_flybridge == null:
		return
	white_flybridge.visible = t >= 7150.
	if not white_flybridge.visible:
		track_velocity = 0.
		water.set_shader_parameter("flybridge_power", 0.)
		return
	track_position = sample_vessel_track(t)
	var u = clampf(t, 7150.1, 7479.9)
	track_direction = (sample_vessel_track(u + .1) - sample_vessel_track(u - .1)).normalized()
	track_velocity = clampf(sample_vessel_track(t + .1).distance_to(sample_vessel_track(t - .1)) * .86, 0., 1.)
	white_flybridge.position = point(track_position, .095 * sin(t * 1.69) + .042 * cos(t * .9))
	white_flybridge.rotation = Vector3(
		.022 * sin(1.47 * t) - .025 * track_velocity,
		atan2(track_direction.x, track_direction.y),
		.036 * sin(1.82 * t)
	)
	water.set_shader_parameter(
		"flybridge_pose", Vector4(track_position.x, track_position.y, track_direction.x, track_direction.y)
	)
	water.set_shader_parameter("flybridge_power", track_velocity)
	# Reconstruct stern position on the shared simulation clock, including seeks.
	if track_velocity > .001:
		var stern_path = PackedVector4Array()
		var previous_stern = track_position - track_direction * 10.1
		var trail_distance = 0.
		for trail_step in 10:
			var sample_seconds = maxf(7150.1, t - trail_step * 1.55)
			var sampled_velocity = (
				sample_vessel_track(sample_seconds + .1) - sample_vessel_track(sample_seconds - .1)
			)
			var stern_point = sample_vessel_track(sample_seconds) - sampled_velocity.normalized() * 10.1
			trail_distance += stern_point.distance_to(previous_stern)
			stern_path.append(
				Vector4(
					stern_point.x, stern_point.y, trail_distance, clampf(sampled_velocity.length() * .86, 0., 1.)
				)
			)
			previous_stern = stern_point
		water.set_shader_parameter("flybridge_trail", stern_path)


func hits_vessel(x):
	if white_flybridge == null or not white_flybridge.visible:
		return false
	var d = x - track_position
	return absf(d.dot(track_direction)) < 11.96 and absf(d.cross(track_direction)) < 4.48


func resolve_vessel_contact():
	if not hits_vessel(pos):
		return
	var side = Vector2(-track_direction.y, track_direction.x)
	var passing_side = 1. if side.dot(pos - track_position) >= 0. else -1.
	for push in [
		side * passing_side * 4.85, side * (-passing_side) * 4.85, track_direction * 12.22, -track_direction * 12.22
	]:
		var goal = (
			track_position + push + track_direction * (pos - track_position).dot(track_direction)
			if absf(push.dot(side)) > 1.
			else track_position + push
		)
		if safe(goal) and not near_hull(goal):
			pos = goal
			speed *= .36
			if delay <= 0.:
				count += 1
				say("Yacht contact")
			return


func vessel_wake(q):
	if track_velocity < .01:
		return 0.
	var v = q - track_position
	var aft = -v.dot(track_direction)
	if aft < 4. or aft > 92.:
		return 0.
	var u = (absf(v.cross(track_direction)) - 1.8 - .23 * aft) / (.83 + .018 * aft)
	return track_velocity * exp(-u * u) * smoothstep(4., 10., aft) * (1. - smoothstep(28., 92., aft))


# The wharf scene and traffic share world coordinates in the tour and on takeover.

#endregion

#region Circular Quay

var quay_port = Node3D.new()
var quay_moorings = []
var quay_run
var quay_crossing = Vector2.ZERO
var quay_traffic = false


func build_quay():
	add_child(quay_port)
	quay_port.hide()
	var berth_alignment = JSON.parse_string(
		FileAccess.get_file_as_string(preload("res://assets.gd").path("berth110.json"))
	)
	var berth_angle = berth_alignment[2]
	var berth_scale = Vector3(10. / 10.03, 1., 25.4 / 25.55)
	water.set_shader_parameter(
		"moored_ferry", Vector4(berth_alignment[0], berth_alignment[1], cos(berth_angle), sin(berth_angle))
	)
	water.set_shader_parameter("berth_post", Vector2(berth_alignment[3], berth_alignment[4]))
	water.set_shader_parameter("pier_origin", Vector2(berth_alignment[5], 415.))
	water.set_shader_parameter("berth_inverse_scale", Vector2(1. / berth_scale.x, 1. / berth_scale.z))
	for entry in [
		["Friend100", berth_alignment[0], berth_alignment[1], berth_angle, 5.7, 13.8],
		["Collaroy100", -374., 428., -.114, 7.5, 35.6],
		["Harbour98", -391., 101., -.18, 8.3, 35.],
		["Apron98", -352., 410., -.114, 9.7, 8.9],
		["Apron98", berth_alignment[5], 415., -.114, 9.7, 8.9],
		["Pile100", -322.46, 433., 0., 1.36, 1.36],
		["Pile100", berth_alignment[3], berth_alignment[4], 0., 1.36, 1.36],
		["Pile100", -362.6, 403., 0., 1.36, 1.36]
	]:
		var cove_piece = gear_piece(quay_port, entry[0], "Cove" + entry[0])
		cove_piece.layers = 1
		if entry[0] == "Friend100":
			cove_piece.scale = berth_scale
		if entry[0] == "Harbour98":
			cove_piece.scale = Vector3(1.16, 1.18, 1.28)
		cove_piece.visibility_range_end = 1440.
		cove_piece.position = Vector3(entry[1], 0, entry[2])
		if entry[0] == "Pile100" and entry[2] == 433.:
			cove_piece.scale.y = 1.18
		cove_piece.rotation.y = entry[3]
		quay_moorings.append([cove_piece, Vector2(entry[1], entry[2]), entry[3], entry[4], entry[5]])
	var waiting_room = gear_piece(quay_port, "Lobby100", "WaitingRoom")
	waiting_room.position = Vector3(-352., 0., 410.)
	waiting_room.rotation.y = -.114
	waiting_room.layers = 1
	waiting_room.visibility_range_end = 1440.
	var moored_stern = quay_moorings[0][0]
	attach_sign(moored_stern, "FRIENDSHIP", Vector3(0., 1.944, -12.828), .0071, PI)
	attach_sign(moored_stern, "S Y D N E Y", Vector3(0., 1.57, -12.828), .00445, PI)
	for berth_side in [-1., 1.]:
		var moored_hull = quay_moorings[1][0]
		attach_sign(moored_hull, "COLLAROY", Vector3(berth_side * 3.79, 3.63, -30.06), .0068, berth_side * 2.19)
	for channel_model in ["Friend100", "Rivercat", "Swift114"]:
		var channel_hull = gear_piece(quay_port, channel_model, "Channel" + channel_model)
		channel_hull.layers = 1
		channel_hull.visibility_range_end = 1520.
		quay_lanes.append(channel_hull)
	quay_express = gear_piece(quay_port, "Swift114", "EastQuayExpress")
	quay_express.layers = 1
	for express_side in [-1., 1.]:
		attach_sign(
			quay_express,
			"TIDEWAY   •   MANLY",
			Vector3(express_side * 4.016, 3.813, .6),
			.0076,
			express_side * PI * .5
		)
		quay_express.get_child(-1).modulate = Color("192b48")
	quay_pontoon = gear_piece(quay_port, "Float114", "Pontoon")
	quay_pontoon.layers = 1
	quay_pontoon.position = Vector3(-333.71, 0., 396.)
	quay_pontoon.rotation.y = -.114
	quay_pontoon.scale.y = 1.13
	east_pontoon = gear_piece(quay_port, "Float114", "EastPontoon")
	east_pontoon.position = Vector3(-304.1, 0., 402.8)
	east_pontoon.rotation.y = 1.58
	east_pontoon.layers = 1
	quay_run = gear_piece(quay_port, "Rivercat", "Eastbound98")
	quay_run.layers = 1
	quay_run.visibility_range_end = 1500.
	quay_run.rotation.y = -PI * .5


var quay_lanes = []


# Approximate positions from the relative motion against the north bank.
func update_lanes(t):
	var traffic_elapsed = t - 7635.
	var traffic_shift = tanh(traffic_elapsed / 24.) * 24.
	var lane_centres = [
		Vector2(-282. - traffic_shift * .36, -43.),
		Vector2(-254. + 3.92 * traffic_shift, -81.),
		Vector2(-201. + traffic_shift * .47, -5.)
	]
	for lane_index in quay_lanes.size():
		var channel_vessel = quay_lanes[lane_index]
		channel_vessel.position = point(lane_centres[lane_index], .068 * sin(1.83 * t + lane_index))
		channel_vessel.rotation = Vector3(
			.006 * cos(t * 1.2 + lane_index),
			PI * .5 if lane_index == 0 else -PI * .5,
			.01 * sin(t * 1.7 + lane_index)
		)
	water.set_shader_parameter(
		"catamaran_pose", Vector3(lane_centres[1].x, lane_centres[1].y, 1. - pow(traffic_shift / 24., 2.))
	)


func hits_lane(q):
	for lane_index in quay_lanes.size():
		var lane_offset = q - Vector2(quay_lanes[lane_index].position.x, quay_lanes[lane_index].position.z)
		if absf(lane_offset.x) < [14., 17.6, 15.][lane_index] and absf(lane_offset.y) < [6.2, 4.9, 5.4][lane_index]:
			return lane_index
	return -1


func resolve_lane_contact():
	if not quay_traffic or pos.y > 3. or pos.y < -90.:
		return
	var lane_index = hits_lane(pos)
	if lane_index < 0:
		return
	var lane_z = quay_lanes[lane_index].position.z
	for exit_side in [1., -1.]:
		var exit_point = Vector2(pos.x, lane_z + exit_side * (7. if pos.y >= lane_z else -7.))
		if safe(exit_point) and not near_hull(exit_point):
			pos = exit_point
			speed *= .34
			count += 1
			return


var quay_express
var quay_pontoon
var east_pontoon


func animate_east_quay(t):
	var east_blend = (
		(
			smoothstep(7631., 7635., t)
			* (1. - smoothstep(120., 400., pos.distance_to(Vector2(-328., 413.))) if not ferry_tour else 1.)
		)
		if quay_traffic
		else 0.
	)
	env.sky.sky_material.set_shader_parameter("quay_blend", east_blend)
	water.set_shader_parameter("quay_blend", east_blend)
	water.set_shader_parameter("express_wash", smoothstep(7629., 7631., t) * (1. - smoothstep(7656., 7662., t)))
	var express_seconds = clampf(t - 7643., -14., 13.)
	var express_axis = Vector2(sin(.87), cos(.87))
	var express_centre = Vector2(-285.55, 372.86) - express_seconds * 1.14 * express_axis
	quay_express.position = point(express_centre, .063 * sin(1.64 * t))
	quay_express.rotation = Vector3(.008 * cos(t * 1.25), .87, .012 * sin(1.14 * t))
	water.set_shader_parameter(
		"express_pose", Vector4(express_centre.x, express_centre.y, express_axis.x, express_axis.y)
	)


func update_quay(t):
	if pedestrian_material != null:
		pedestrian_material.set_shader_parameter("crowd_clock", t)
	if quay_run == null:
		return
	quay_traffic = t >= 7160.
	quay_port.visible = quay_traffic
	animate_east_quay(t)
	if quay_traffic:
		update_lanes(t)
	water.set_shader_parameter("quay_traffic", quay_traffic)
	tour_berths[2].visible = not quay_traffic
	if not ferry_tour:
		quayfleet.visible = quay_traffic
		passenger_deck.hide()
	if not quay_traffic:
		return
	for quay_index in 3:
		quay_moorings[quay_index][0].position.y = .064 * sin(1.07 * t + quay_index)
	var quay_blend = clampf((t - 7340.) / 94., 0., 1.)
	quay_crossing = Vector2(-354. + 821. * quay_blend * quay_blend * (3. - 2. * quay_blend), -122.)
	quay_run.position = point(quay_crossing, .084 * sin(1.4 * t))
	if ferry_tour or not lighting_override.is_empty():
		water.set_shader_parameter(
			"passing",
			(
				Vector4(quay_crossing.x, quay_crossing.y, 1., 0.)
				if quay_blend > .03 and quay_blend < .97
				else Vector4(10000., 10000., 0., 1.)
			)
		)


func quay_obstacles(q):
	if not quay_traffic or q.x > 540. or q.x < -530. or q.y < -178. or q.y > 518.:
		return false
	if q.y <= 3. and hits_lane(q) >= 0:
		return true
	if fairlight.visible:
		var fairlight_offset = (q - Vector2(fairlight.position.x, fairlight.position.z)).rotated(-.114)
		if absf(fairlight_offset.x) < 6.22 and absf(fairlight_offset.y) < 20.3:
			return true
	var dock_landing = (q - Vector2(-329.94, 430.4)).rotated(-.114)
	if dock_landing.x > -16.63 and dock_landing.x < -10.57 and dock_landing.y > -2.7 and dock_landing.y < 46.62:
		return true
	if dock_landing.x < -6.68 and dock_landing.x > -10.83 and dock_landing.y > -7.46 and dock_landing.y < 1.59:
		return true
	if dock_landing.x < -10.0 and dock_landing.x > -15.84 and dock_landing.y > -22.52 and dock_landing.y < 2.15:
		return true
	if (
		dock_landing.x < -5.2
		and dock_landing.x > -10.8
		and absf(dock_landing.y + 11.13 + .56 * (dock_landing.x + 5.3)) < 2.45
	):
		return true
	var express_offset = (q - Vector2(quay_express.position.x, quay_express.position.z)).rotated(.87)
	if absf(express_offset.x) < 4.8 and absf(express_offset.y) < 14.4:
		return true
	var pontoon_offset = (q - Vector2(quay_pontoon.position.x, quay_pontoon.position.z)).rotated(-.114)
	if pontoon_offset.x > -6.2 and pontoon_offset.x < 1.1 and pontoon_offset.y > -1.2 and pontoon_offset.y < 4.4:
		return true
	var starboard_offset = (q - Vector2(east_pontoon.position.x, east_pontoon.position.z)).rotated(1.58)
	if (
		starboard_offset.x > -6.2
		and starboard_offset.x < 1.1
		and starboard_offset.y > -1.2
		and starboard_offset.y < 4.4
	):
		return true
	if absf(q.x - quay_crossing.x) < 17.7 and absf(q.y - quay_crossing.y) < 5.1:
		return true
	for quay_berth in quay_moorings:
		var quay_offset = (q - quay_berth[1]).rotated(quay_berth[2])
		var quay_width = quay_berth[3]
		if quay_berth[0] == quay_moorings[1][0]:
			var hull_distance = absf(quay_offset.y)
			if hull_distance > 20.:
				quay_width = lerpf(7.5, 4.94, clampf((hull_distance - 20.) / 10., 0., 1.))
			if hull_distance > 30.:
				quay_width = lerpf(4.94, 1.15, clampf((hull_distance - 30.) / 5.6, 0., 1.))
		if absf(quay_offset.x) < quay_width and absf(quay_offset.y) < quay_berth[4]:
			return true
	for berth_hull in tour_berths:
		if not berth_hull.visible:
			continue
		var berth_test = berth_hull.to_local(point(q, 0.))
		var berth_bounds = berth_hull.get_aabb().grow(.87)
		if berth_bounds.has_point(Vector3(berth_test.x, berth_bounds.get_center().y, berth_test.z)):
			return true
	return false


# Fairlight. The local deck frame follows the same trajectory for the tour and free ride.

#endregion

#region Fairlight and the passenger cabin

var fairlight
var fairlight_route = JSON.parse_string(
	FileAccess.get_file_as_string(preload("res://assets.gd").path("fair101.json"))
)


func fairlight_path(t):
	var x = clampf((t - 7534.) * 8., 0., fairlight_route.size() - 1.)
	var j = mini(floori(x), fairlight_route.size() - 2)
	var q = []
	for k in 12:
		q.append(lerpf(fairlight_route[j][k], fairlight_route[j + 1][k], x - j))
	return q


func fairlight_launch(t):
	var a = fairlight_path(t)
	return Vector2(a[0] + 3.16, a[1] - 27.6)


var fairlight_frames = JSON.parse_string(
	FileAccess.get_file_as_string(preload("res://assets.gd").path("camera118.json"))
)


func fairlight_camera(t):
	var x = clampf((t - 7534.) * 8., 0., fairlight_frames.size() - 1.)
	var j = mini(floori(x), fairlight_frames.size() - 2)
	var q = []
	for k in 12:
		q.append(lerpf(fairlight_frames[j][k], fairlight_frames[j + 1][k], x - j))
	return q


func fairlight_pose(t):
	var a = fairlight_camera(t)
	var eye = Vector3(a[0], 0., a[1]) + Vector3(a[2], a[3], a[4]).rotated(Vector3.UP, -.114)
	eye.y += boarding_deck(a[2], t) - 2.06 if t >= 7650. else .041 * sin(t * 1.42)
	# Preserve focal length and world scale through the uninterrupted pan.
	var quay_weight = smoothstep(7632., 7635., t) * (1. - smoothstep(7652., 7655., t))
	var east_quay_weight = smoothstep(7635., 7639., t) * (1. - smoothstep(7645., 7649., t))
	# Look down the promenade while passing the cabin. Leave the right
	# mouse button free to pan back to the saloon windows.
	var promenade = smoothstep(7574., 7576., t) * (1. - smoothstep(7581., 7584., t))
	var theta = deg_to_rad(lerpf(a[5], 366., promenade * .93) - .13 * east_quay_weight)
	var pitch = deg_to_rad(lerpf(a[6], .5, promenade) + .49 * quay_weight - .90 * east_quay_weight)
	return [
		t,
		[
			eye.x,
			eye.y,
			eye.z,
			eye.x + sin(theta) * 100.,
			eye.y + tan(pitch) * 100.,
			eye.z - cos(theta) * 100.,
			(
				41.
				+ 12. * smoothstep(7658., 7662., t)
				- 7.6 * smoothstep(7672., 7675.3, t) * (1. - smoothstep(7678., 7679.95, t))
				- 6. * smoothstep(7672., 7675., t) * (1. - smoothstep(7680., 7684., t))
			)
		],
		[],
		[0., 0.]
	]


func build_fairlight():
	fairlight = gear_piece(quay_port, "Fair101", "Fairlight")
	fairlight.layers = 1
	fairlight.rotation.y = -.114
	fairlight.hide()
	var passenger_access = gear_piece(quay_port, "Shed101", "PassengerAccess")
	passenger_access.layers = 1
	passenger_access.rotation.y = -.114
	passenger_access.position = Vector3(-339.6, 1.51, 435.4)
	attach_sign(fairlight, "F A I R L I G H T", Vector3(0., 8.509, 9.539), .0058, 0.)
	fairlight.get_child(-1).modulate = Color("22396a")
	fairlight.get_child(-1).outline_size = 0
	attach_sign(fairlight, "Circular Quay", Vector3(0., 8.322, 9.61), .0041, 0.)
	setup_cabin()
	ferry_pier = gear_piece(quay_port, "Pier115", "GlassHall")
	ferry_pier.layers = 1
	ferry_pier.rotation.y = -.114
	ferry_pier.position = Vector3(-329.94, 0., 430.4)
	gangway = gear_piece(fairlight, "Gang115", "HingedRamp")
	gangway.position = Vector3(-5.3, 2.06, -11.13)
	gangway.layers = 1
	gangway.hide()
	for j in 7:
		var waiting_passenger = gear_piece(
			ferry_pier, "Walker" + str([2, 1, 0, 3, 0, 1, 2][j]) + "101", "Waiting" + str(j)
		)
		waiting_passenger.layers = 1
		waiting_passenger.position = Vector3(
			-13.32 if j < 5 else -11.29, 1.892, [-8.43, -7.58, -6.84, -5.68, -4.82, -3.84, -2.61][j]
		)
		waiting_passenger.rotation.y = [-1.5, -1.1, 2.8, -2.3, 1.1, 2.4, -2.9][j]
		waiting_passenger.scale = Vector3.ONE * (.937 + .022 * (j % 5))
		waiting_passenger.material_override = waiting_passenger.mesh.surface_get_material(0).duplicate()
		waiting_passenger.material_override.set_shader_parameter("walking_cycle", Vector2.ZERO)
	for guest_index in 4:
		var apron_guest = gear_piece(
			ferry_pier, "Guest" + str([2, 1, 3, 2][guest_index]) + "116", "Apron" + str(guest_index)
		)
		apron_guest.position = [
			Vector3(-8.11, 1.894, -5.92),
			Vector3(-9.862, 1.894, -5.738),
			Vector3(-9.63, 1.894, -4.69),
			Vector3(-8.32, 1.894, -3.98)
		][guest_index]
		apron_guest.rotation.y = [1.42, -1.1, 2.4, .35][guest_index]
		apron_guest.layers = 1
		apron_guest.scale = Vector3.ONE * [1.027, .931, .98, .962][guest_index]
		apron_guest.material_override = apron_guest.mesh.surface_get_material(0).duplicate()
		apron_guest.material_override.set_shader_parameter("walking_cycle", Vector2.ZERO)
	build_station()


var ferry_pier
var gangway


func boarding_deck(x, t):
	return lerpf(2.06 + .041 * sin(t * 1.42), 1.884, clampf((-x - 5.3) / 5.6, 0., 1.))


func update_fairlight(t):
	if fairlight == null:
		return
	if t < 7535.:
		fairlight.hide()
		return
	var a = fairlight_path(t)
	if not ferry_tour:
		var boarding_offset = (pos - Vector2(a[0], a[1])).rotated(-.114)
		if absf(boarding_offset.x) < 6.5 and absf(boarding_offset.y) < 20.6:
			return
	fairlight.show()
	fairlight.position = Vector3(a[0], .041 * sin(t * 1.42), a[1])
	gangway.visible = t >= 7590.
	gangway.rotation.z = atan2(.176 + fairlight.position.y, 5.6)
	gangway.scale.x = 1. / cos(gangway.rotation.z)
	update_queue(t)


var passenger_group = []
var window_viewport = SubViewport.new()
var window_camera = Camera3D.new()
var passenger_walk = false


func setup_cabin():
	reflected.cull_mask = 5
	fairlight.layers = 4
	window_viewport.size = Vector2i(704, 396)
	window_viewport.mesh_lod_threshold = 1.6
	window_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(window_viewport)
	window_viewport.add_child(window_camera)
	window_camera.current = true
	window_camera.cull_mask = 1
	window_camera.far = 5000.
	for deck_index in fairlight.mesh.get_surface_count():
		fairlight.mesh.surface_get_material(deck_index).set_shader_parameter(
			"window_reflection", window_viewport.get_texture()
		)
	for passenger_index in 4:
		var deck_walker = gear_piece(
			fairlight, "Walker" + str(passenger_index) + "101", "Passenger" + str(passenger_index)
		)
		deck_walker.layers = 1
		deck_walker.scale = Vector3.ONE * [.926, .963, .997, 1.012][passenger_index]
		passenger_group.append(deck_walker)


func update_cabin(t):
	var clip_cabin = t > 7573.6 and t < 7602.2 and ferry_tour
	window_viewport.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if clip_cabin else SubViewport.UPDATE_DISABLED
	)
	var at_front = t < 7583.
	for passenger_index in fairlight.mesh.get_surface_count():
		var deck_material = fairlight.mesh.surface_get_material(passenger_index)
		deck_material.set_shader_parameter("reflection_kind", 0 if not clip_cabin else (1 if at_front else 2))
	if not clip_cabin:
		return
	var cabin_normal = fairlight.basis * (Vector3(0., .31, 1.).normalized() if at_front else Vector3.LEFT)
	var plane_origin = fairlight.to_global(Vector3(0., 5.4, 9.4) if at_front else Vector3(-3.91, 0., 0.))
	var plane_distance = cabin_normal.dot(cam.position - plane_origin)
	window_camera.fov = cam.fov
	window_camera.near = .07
	window_camera.position = cam.position - 2. * plane_distance * cabin_normal
	window_camera.look_at(
		window_camera.position + (-cam.global_basis.z).bounce(cabin_normal), cam.global_basis.y.bounce(cabin_normal)
	)


func update_queue(t):
	for passenger_index in passenger_group.size():
		var deck_passenger = passenger_group[passenger_index]
		var passenger_mesh = (
			kit["Guest" + str(passenger_index) + "116"]
			if t >= 7650.
			else kit["Walker" + str(passenger_index) + "101"]
		)
		if deck_passenger.mesh != passenger_mesh:
			deck_passenger.mesh = passenger_mesh
			if passenger_index == 0:
				deck_passenger.scale = Vector3.ONE * (.987 if t >= 7650. else .926)
		if t >= 7650.:
			var pier_time = fairlight_path(minf(t, 7702.))[8 + passenger_index]
			var pier_sample = fairlight_path(pier_time)
			var pier_ahead = fairlight_path(pier_time + .22)
			var pier_step = Vector2(pier_ahead[2] - pier_sample[2], pier_ahead[4] - pier_sample[4])
			var pier_x = pier_sample[2]
			var pier_z = pier_sample[4]
			# Move as staggered pairs on the approach, converging in the throat.
			var pair_spread = smoothstep(-3.12, -1.9, pier_z) * (1. - smoothstep(1.4, 3.38, pier_z))
			var pair_offset = [-.37, .36, -.33, .37][passenger_index]
			var next_spread = smoothstep(-3.12, -1.9, pier_ahead[4]) * (1. - smoothstep(1.4, 3.38, pier_ahead[4]))
			pier_step.x += pair_offset * (next_spread - pair_spread)
			pier_x += pair_offset * pair_spread
			deck_passenger.visible = true
			deck_passenger.position = Vector3(pier_x, boarding_deck(pier_x, t) - fairlight.position.y + .01, pier_z)
			deck_passenger.rotation.y = atan2(-pier_step.x, -pier_step.y)
			for pier_surface in deck_passenger.mesh.get_surface_count():
				if passenger_index == 0:
					deck_passenger.mesh.surface_get_material(pier_surface).set_shader_parameter(
						"head_turn", 2.21 * smoothstep(7660.9, 7661.8, t) * (1. - smoothstep(7662.47, 7663.56, t))
					)
				deck_passenger.mesh.surface_get_material(pier_surface).set_shader_parameter(
					"walking_cycle", Vector2(pier_time * 5.36, clampf(pier_step.length() / .224, 0., 1.))
				)
			continue
		var passenger_time = fairlight_path(t)[8 + passenger_index]
		# Stagger the queue along its established deck path, never across the stairs.
		var aisle_blend = smoothstep(7579., 7585., t) * (1. - smoothstep(7593., 7599., t))
		passenger_time += .68 * aisle_blend
		deck_passenger.visible = passenger_time > 7575.4 and passenger_time < 7634.7
		if not deck_passenger.visible:
			continue
		var deck_sample = fairlight_path(passenger_time)
		var deck_position = Vector3(deck_sample[2], deck_sample[3] - 7.04, deck_sample[4])
		if passenger_index == 0:
			deck_position.x += minf(.092 * aisle_blend, maxf(0., -4.572 - deck_position.x))
		if passenger_index == 1:
			deck_position.x -= .066 * aisle_blend
		var deck_ahead = fairlight_path(passenger_time + .26)
		var deck_step = Vector2(deck_ahead[2] - deck_sample[2], deck_ahead[4] - deck_sample[4])
		var walk_fraction = clampf(deck_step.length() / .21, 0., 1.)
		if passenger_time > 7629.:
			deck_position.x += clampf((passenger_time - 7629.) * .66, 0., 2.86)
			deck_step.x = .21
		deck_passenger.position = deck_position + Vector3(0, 5.356, 0)
		deck_passenger.rotation.y = (
			atan2(-deck_step.x, -deck_step.y)
			if deck_step.length() > .06
			else (PI * .5 if passenger_time > 7602. and passenger_time < 7614. else 0.)
		)
		for passenger_surface in deck_passenger.mesh.get_surface_count():
			deck_passenger.mesh.surface_get_material(passenger_surface).set_shader_parameter(
				"walking_cycle", Vector2(passenger_time * 5.36, walk_fraction)
			)


var pedestrian_material: ShaderMaterial


func quay_street():
	var avenue = Node3D.new()
	add_child(avenue)
	avenue.position = Vector3(-335, 0, 497)
	avenue.rotation.y = -.115
	var crowd_random = RandomNumberGenerator.new()
	crowd_random.seed = 4103
	var units = MultiMesh.new()
	units.transform_format = MultiMesh.TRANSFORM_3D
	units.use_custom_data = true
	units.mesh = kit["Commuter103"]
	units.instance_count = 48
	for j in units.instance_count:
		var pedestrian_scale = crowd_random.randf_range(.883, 1.072)
		var crowd_row = j % 4
		var crowd_x = -13. + (j / 4) * 3.24 + crowd_random.randf_range(-.23, .23)
		var crowd_z = -7.17 + 1.44 * crowd_row + crowd_random.randf_range(-.32, .32)
		var crowd_angle = PI if crowd_row % 2 == 0 else 0.
		if crowd_row == 0:
			crowd_angle = crowd_random.randf_range(.6, 2.5)
		units.set_instance_transform(
			j,
			Transform3D(
				Basis(Vector3.UP, crowd_angle).scaled(Vector3.ONE * pedestrian_scale),
				Vector3(crowd_x, 2.65, crowd_z)
			)
		)
		units.set_instance_custom_data(
			j,
			Color(
				crowd_random.randf(), float(crowd_row) * .25, 1. if crowd_row != 0 else 0., float(crowd_row) * .152
			)
		)
	units.custom_aabb = AABB(Vector3(-16, 2.4, -8.23), Vector3(44, 2.5, 6.7))
	var crowd = MultiMeshInstance3D.new()
	crowd.name = "Passengers103"
	crowd.multimesh = units
	pedestrian_material = ShaderMaterial.new()
	pedestrian_material.shader = load("res://shaders/concourse_crowd.gdshader")
	crowd.material_override = pedestrian_material
	crowd.layers = 1
	crowd.visibility_range_end = 580.
	crowd.visibility_range_end_margin = 85.
	avenue.add_child(crowd)
	var foliage = MeshInstance3D.new()
	var mesh = ArrayMesh.new()
	var verts = PackedVector3Array()
	var colors = PackedColorArray()
	var indices = PackedInt32Array()
	for j in 11:
		var tree = Vector3(-7 + j * 8.95, 12.1, 11.4)
		for k in 94:
			var angle = crowd_random.randf_range(0., TAU)
			var radius = crowd_random.randf_range(.23, 5.42)
			var centre = (
				tree
				+ Vector3(
					cos(angle) * radius,
					crowd_random.randf_range(-1.42, 3.42) - radius * .35,
					sin(angle) * radius * .72
				)
			)
			var a = Vector3(cos(angle * .5), 0, sin(angle * .5)) * crowd_random.randf_range(1.24, 2.66)
			var b = Vector3(0, crowd_random.randf_range(1.18, 2.46), crowd_random.randf_range(-.82, .82))
			var tone = Color("2d392b") * crowd_random.randf_range(.45, 1.08)
			var base = verts.size()
			for v in [centre - a - b, centre + a - b, centre + a + b, centre - a + b]:
				verts.append(v)
				colors.append(tone.srgb_to_linear())
			for i in [0, 1, 2, 0, 2, 3]:
				indices.append(base + i)
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	foliage.name = "Leaves103"
	foliage.mesh = mesh
	foliage.material_override = surfaces["LeafSprays"]
	foliage.visibility_range_end = 930.
	foliage.layers = 1
	avenue.add_child(foliage)


#endregion

#region Station concourse

var corridor_cuts = {}
var uncut_surfaces = []
var station_hall: Node3D
var hall_floor: ShaderMaterial
var station_commuters = []
var commuter_shadows = PackedVector2Array()


func read_positions(f, n):
	var bytes = f.get_buffer(n * 12)
	var arr = PackedVector3Array()
	arr.resize(n)
	var raw = bytes.to_float32_array()
	for i in n:
		arr[i] = Vector3(raw[i * 3], raw[i * 3 + 1], raw[i * 3 + 2])
	return arr


func load_corridor_cuts():
	var f = FileAccess.open(preload("res://assets.gd").path("cut124.bin"), FileAccess.READ)
	while f.get_position() < f.get_length():
		var id = f.get_32()
		var n = f.get_32()
		var k = f.get_32()
		var a = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = read_positions(f, n)
		var cols = read_positions(f, n)
		var c = PackedColorArray()
		for col in cols:
			c.append(Color(col.x, col.y, col.z))
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = f.get_buffer(k * 4).to_int32_array()
		var obj = ArrayMesh.new()
		obj.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		corridor_cuts[id] = obj


func build_station():
	station_hall = Node3D.new()
	station_hall.name = "Concourse"
	ferry_pier.add_child(station_hall)
	hall_floor = ShaderMaterial.new()
	hall_floor.shader = load("res://shaders/station_hall.gdshader")
	var glazing = ShaderMaterial.new()
	glazing.shader = load("res://shaders/concourse_glass.gdshader")
	var f = FileAccess.open(preload("res://assets.gd").path("hall124.bin"), FileAccess.READ)
	while f.get_position() < f.get_length():
		var clear = f.get_32()
		var n = f.get_32()
		var values = f.get_buffer(n * 40).to_float32_array()
		var vertices = PackedVector3Array()
		var normals = PackedVector3Array()
		var colors = PackedColorArray()
		var finish = PackedVector2Array()
		for i in n:
			var b = i * 10
			vertices.append(Vector3(values[b], values[b + 1], values[b + 2]))
			normals.append(Vector3(values[b + 3], values[b + 4], values[b + 5]))
			colors.append(Color(values[b + 6], values[b + 7], values[b + 8]).srgb_to_linear())
			finish.append(Vector2(values[b + 9], 0.))
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vertices
		arr[Mesh.ARRAY_NORMAL] = normals
		arr[Mesh.ARRAY_COLOR] = colors
		arr[Mesh.ARRAY_TEX_UV] = finish
		var piece = MeshInstance3D.new()
		piece.name = "Hall" + str(station_hall.get_child_count())
		piece.mesh = ArrayMesh.new()
		piece.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		piece.material_override = glazing if clear else hall_floor
		piece.cast_shadow = 0 if clear else 2
		piece.layers = 1
		station_hall.add_child(piece)
	for z in [34.97, 41.14]:
		attach_sign(station_hall, "Way out    ↑          Trains    →", Vector3(-13.52, 4.09, z - .112), .0036, PI)
		station_hall.get_child(-1).modulate = Color("ffd671")
	for i in 5:
		attach_sign(
			station_hall,
			["Ferry departures", "Circular Quay", "Manly", "Darling Harbour", "Parramatta"][i],
			Vector3(-12.246, 3.734 - i * .153, 5.54),
			.00115,
			PI
		)
	build_occluders()
	commuter_shadows.resize(16)
	for k in 12:
		var npc = gear_piece(
			station_hall, "Guest" + str([2, 1, 0, 3, 1, 0, 2, 1, 3, 0, 1, 2][k]) + "116", "Local" + str(k)
		)
		npc.layers = 1
		npc.scale = Vector3.ONE * (.928 + .017 * (k % 6))
		for i in npc.mesh.get_surface_count():
			var mat = npc.mesh.surface_get_material(i).duplicate()
			mat.set_shader_parameter("head_turn", 0.)
			npc.set_surface_override_material(i, mat)
		station_commuters.append(npc)


func animate_hall(t):
	if station_hall == null:
		return
	var active = quay_traffic
	show_hall(ferry_tour and t >= 7671.)
	if active != station_hall.visible or not station_hall.has_meta("started"):
		station_hall.set_meta("started", true)
		station_hall.visible = active
		for row in uncut_surfaces:
			row[0].mesh = row[2] if active else row[1]
	if not active:
		return
	var u = clampf(t - 7672., 0., 30.)
	for k in station_commuters.size():
		var npc = station_commuters[k]
		var z = 4.64 + k * 2.64 + u * (.34 + .07 * (k % 3) if k < 8 else .32)
		var x = -14.54 if k % 2 == 0 else -12.37
		if k == 1:
			x = -14.51
		npc.position = Vector3(x + .072 * sin(u * 1.19 + k), 1.894, z)
		npc.rotation.y = PI + .056 * cos(.7 * u + k)
		commuter_shadows[k + 4] = Vector2(npc.position.x, z)
		for i in npc.mesh.get_surface_count():
			npc.get_surface_override_material(i).set_shader_parameter(
				"walking_cycle", Vector2(4.3 * u + k, 1. if u > 0. and u < 30. else 0.)
			)
	for i in passenger_group.size():
		var p = passenger_group[i].position
		commuter_shadows[i] = Vector2(p.x, p.z)
	hall_floor.set_shader_parameter("people", commuter_shadows)


func build_occluders():
	var points = PackedVector3Array()
	var ids = PackedInt32Array()
	# Planes fully inset into opaque floor, walls, canopy, service cabinets.
	for rect in [
		[-15.86, 1.859, 1.44, 4.64, 0., 44.45],
		[-15.79, 4.606, 3.38, 4.56, 0., 28.61],
		[-14.24, 4.946, -3.38, 3.64, 0., 5.02],
		[-11.33, 1.955, 3.43, 0., 1.61, 21.27],
		[-12.82, 1.95, 5.72, 0., 2.34, 3.18],
		[-12.78, 1.98, 5.69, 1.28, 2.32, 0.],
		[-15.60, 1.985, -1.79, 0., 2.87, 4.62],
		[-11.32, 1.985, -1.79, 0., 2.87, 4.62]
	]:
		var p = Vector3(rect[0], rect[1], rect[2])
		var u = Vector3(rect[3], 0., 0.) if rect[3] > 0. else Vector3(0., rect[4], 0.)
		var v = Vector3(0., 0., rect[5]) if rect[5] > 0. else Vector3(0., rect[4], 0.)
		var j = points.size()
		points.append_array(PackedVector3Array([p, p + u, p + u + v, p + v]))
		ids.append_array(PackedInt32Array([j, j + 1, j + 2, j + 2, j + 3, j]))
	var occluder = OccluderInstance3D.new()
	var panels = ArrayOccluder3D.new()
	panels.set_arrays(points, ids)
	occluder.occluder = panels
	station_hall.add_child(occluder)


func show_hall(on: bool):
	if get_viewport().use_occlusion_culling != on:
		get_viewport().use_occlusion_culling = on
		mirror.use_occlusion_culling = on


# Casters share geometry between station bays. Parent visibility and movement propagate.
func update_commuter_shadows():
	var sources = {}
	var material = StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var src = FileAccess.open(asset_path("shadow125.bin"), FileAccess.READ)
	while src.get_position() < src.get_length():
		var key = src.get_buffer(16).get_string_from_ascii()
		var n = src.get_32()
		var levels = src.get_32()
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = src.get_buffer(n * 12).to_vector3_array()
		var lod = {}
		for j in levels:
			var radius = src.get_float() * .42
			var idx = src.get_buffer(src.get_32() * 4).to_int32_array()
			if j == 0:
				arr[Mesh.ARRAY_INDEX] = idx
			else:
				lod[radius] = idx
		var tile = ArrayMesh.new()
		tile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lod)
		tile.surface_set_material(0, material)
		var orig = kit[key]
		if not sources.has(orig):
			sources[orig] = []
		sources[orig].append(tile)
	var total = 0
	for obj in get_children():
		if not obj is MeshInstance3D or not sources.has(obj.mesh):
			continue
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for tile in sources[obj.mesh]:
			var shadow = MeshInstance3D.new()
			shadow.mesh = tile
			shadow.layers = obj.layers
			shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shadow.visibility_range_end = obj.visibility_range_end
			obj.add_child(shadow)
			total += 1


# Batches are in the same global metre coordinates as city.bin. No extra shadow pass.
func build_rooftops():
	var f = FileAccess.open(asset_path("roof131.bin"), FileAccess.READ)
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = .81
	var totals = 0
	while f.get_position() < f.get_length():
		var n = f.get_32()
		var verts = f.get_buffer(n * 12).to_vector3_array()
		var rgb = f.get_buffer(n * 3)
		var normals = PackedVector3Array()
		var colors = PackedColorArray()
		normals.resize(n)
		colors.resize(n)
		for i in range(0, n, 3):
			var norm = (verts[i + 2] - verts[i]).cross(verts[i + 1] - verts[i]).normalized()
			for j in [i, i + 1, i + 2]:
				colors[j] = Color8(rgb[3 * j], rgb[3 * j + 1], rgb[3 * j + 2]).srgb_to_linear()
				normals[j] = norm
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var node = MeshInstance3D.new()
		node.mesh = ArrayMesh.new()
		node.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		node.material_override = mat
		node.layers = 1
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 3600.
		node.visibility_range_end_margin = 150.
		add_child(node)
		totals += n / 3

#endregion
