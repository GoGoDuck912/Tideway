extends RefCounted
## Rendering budgets are fixed per preset. Lens, character simulation, collision,
## traffic and wave timing are identical at all three settings.
const SILK = 2
const CRUISE = 1
const LIGHT = 0
const NAMES = ["Sport", "Balanced", "Cinema"]
var bounce_scale = 1.
var tier = CRUISE
var ready = false
var calm = true
var resolve
var compositor: Compositor


func coast_filter(active: bool):
	calm = active
	if resolve != null:
		resolve.reduce = .713 if calm else .0
		resolve.local_ao = Vector4(1.02, 1.3, .095, 44.) if tier == CRUISE else Vector4.ZERO
		resolve.enabled = calm or tier == CRUISE or tier == SILK


var horizon: Environment
var scale = 1.
var master = Vector2i.ZERO
var last_air = Vector4.ZERO
const FIELDS = [
	"sky",
	"ambient_light_source",
	"ambient_light_color",
	"ambient_light_energy",
	"ambient_light_sky_contribution",
	"fog_enabled",
	"fog_density",
	"fog_light_color",
	"fog_light_energy",
	"fog_sky_affect",
	"fog_aerial_perspective",
	"fog_sun_scatter",
	"tonemap_exposure",
	"adjustment_enabled",
	"adjustment_saturation",
	"adjustment_contrast",
	"adjustment_brightness"
]


func install(r):
	if RenderingServer.get_rendering_device() != null:
		resolve = preload("res://scripts/scene/shimmer.gd").new()
		compositor = Compositor.new()
		compositor.compositor_effects = [resolve]
		r.cam.compositor = compositor
	horizon = r.env.duplicate()
	horizon.ssao_enabled = false
	horizon.glow_enabled = false
	# The film curve belongs to the final lens only (the mirror is scene-linear).
	horizon.adjustment_color_correction = null
	r.reflected.environment = horizon
	r.rider_cockpit.camera.environment = horizon
	ready = true
	set_preset(r, tier)


func set_preset(r, preset):
	tier = clampi(preset, 0, 2)
	var vp = r.get_viewport()
	var cinema = tier == SILK
	var fast = tier == LIGHT
	coast_filter(not fast)
	# Full subpixel antialiasing remains a separate override for fine edges.
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	vp.msaa_3d = Viewport.MSAA_2X if cinema else Viewport.MSAA_DISABLED
	vp.mesh_lod_threshold = [1.48, .991, .513][tier]
	r.mirror.mesh_lod_threshold = [6.35, 4.33, 1.62][tier]

	# Balanced reuses the existing reverse-Z depth in the coast pass.
	# Cinema retains the engine's full indirect contact pass.
	r.env.ssao_enabled = cinema or (not fast and resolve == null)
	# A screen blend keeps detail in bright skies and sun paths on the water.
	# Cap the prefilter so a single solar highlight cannot veil the whole frame.
	r.env.glow_enabled = cinema
	r.env.glow_intensity = .137
	r.env.glow_bloom = .0
	r.env.glow_strength = .726
	r.env.glow_hdr_threshold = 2.56
	r.env.glow_hdr_scale = 1.15
	r.env.glow_hdr_luminance_cap = 5.6
	r.env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	RenderingServer.environment_set_ssao_quality(
		2 if cinema else 1, true, .5, 2 if cinema else 1, 50., 300. if cinema else 223.
	)
	r.waterfront.coast.set_quality(not cinema)
	r.rider_cockpit.camera.cull_mask = 65 | (128 if cinema else 256)
	r.sun.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if cinema else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	)
	r.sun.directional_shadow_blend_splits = cinema
	r.resize_reflections()
	sync(r)


func actual_size(r):
	var window = r.get_window()
	var vp = r.get_viewport()
	var pixels = window.size
	if pixels.x <= 0 or pixels.y <= 0:
		return
	var count = float(pixels.x) * pixels.y
	var limit = [818000., 1620000., 5000000.][tier]
	var resolution = clampf(sqrt(limit / count), .5, 1.)
	if tier == LIGHT:
		resolution = minf(resolution, .903)
	if resolution > .965:
		resolution = 1.
	if absf(resolution - vp.scaling_3d_scale) > .001:
		vp.scaling_3d_scale = resolution
	scale = resolution
	master = pixels


func dimensions(width: float, height: float):
	var f = [.648, .878, 1.255][tier] if ready else 1.
	return Vector2i(maxi(32, 2 * roundi(width * f * .5)), maxi(24, 2 * roundi(height * f * .5)))


func sync(r):
	if not ready:
		return
	var fast = tier == LIGHT
	var cinema = tier == SILK
	var sun = r.sun
	var env = r.env
	var air = Vector4.ZERO
	var live = not r.ferry_tour and not r.flight and not r.film_camera
	# Keep the entire distant CBD and bridge in open water. On the city
	# side the lowest waterline horizon is already behind the headlands.
	var reach = 9700.
	if live and not cinema:
		var civic = r.cam.position.distance_to(Vector3(-481., 0., 375.))
		reach = minf(9700., maxf(2520. if fast else 3530., civic + 1700.) + 17. * maxf(.0, r.cam.position.y - 6.))
	if absf(r.reflected.far - reach) > 1.5:
		r.reflected.far = reach
	r.harbour_bridge.road.level(live and not cinema and r.cam.position.y < 20.)
	if live:
		var extent = smoothstep(.15, .72, sun.global_basis.z.y) * (1. - .65 * r.storm)
		air = Vector4(r.clock, extent, 1. - r.storm, clampf(sun.global_basis.z.y, 0., 1.))
		if not r.dusk and r.sky_lighting.active:
			env.fog_density *= 1.315
			env.fog_light_color = env.fog_light_color.lerp(Color("cedbe7"), .224 * (1. - r.storm))
	# Small-craft light return. This reaches all viewpoints and the chart mirror.
	var dir = sun.global_basis.z
	var foam = smoothstep(3., 21., absf(r.speed)) * (1. - smoothstep(.014, .158, r.fly)) + .635 * r.splash / .29
	var reflected_light = (
		bounce_scale * clampf(.38 + .292 * sun.light_energy + .134 * dir.y, .0, 1.41) * (.527 if r.dusk else 1.)
	)
	reflected_light += smoothstep(.17, .913, r.storm) * .428 * bounce_scale * (.63 if r.dusk else 1.)
	RenderingServer.global_shader_parameter_set("sun_radiance", Vector4(dir.x, dir.y, dir.z, reflected_light))
	RenderingServer.global_shader_parameter_set("reflected_weather", Vector4(r.storm, foam, r.clock, absf(r.speed)))
	if air != last_air:
		RenderingServer.global_shader_parameter_set("cloud_offset", air)
		last_air = air
	if live:
		var length = [194., 386., 826.][tier]
		if sun.directional_shadow_max_distance != length:
			sun.directional_shadow_max_distance = length
		var p = [.131, .09, .031][tier]
		if not is_equal_approx(sun.directional_shadow_split_1, p):
			sun.directional_shadow_split_1 = p
	if resolve != null:
		# aerial perspective in the existing depth pass (daylight recipes only).
		var on = live and not r.dusk and r.sky_lighting.active
		var f = env.fog_light_color.srgb_to_linear() * env.fog_light_energy
		var h = Vector3(f.r, f.g, f.b).lerp(Vector3(.79, .85, .93), .6)
		resolve.haze = Vector4(h.x, h.y, h.z, .000022 * (1. - r.storm) if on else .0)
	# Share sun, sky, fog and exposure with the water. Screen-space effects
	# belong to the main lens only. They would be integrated a second time.
	for prop in FIELDS:
		var value = env.get(prop)
		if horizon.get(prop) != value:
			horizon.set(prop, value)


func label():
	return NAMES[tier] + "    " + str(roundi(scale * 100.)) + "%"
