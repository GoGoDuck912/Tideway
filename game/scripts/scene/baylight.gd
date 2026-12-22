extends RefCounted
## Key light, diffuse irradiance, reflection sky and the disc in one coordinate frame.
var recipes = {
	"bay": [12.876, -118., "ffdcad", 4.22, .421, 1.172, .000144, "bed1da", 1.087, 1.044],
	"slant": [7.251, -113., "ffbc82", 4.37, .457, 1.194, .000173, "f4cfac", 1.088, 1.068],
	"cotton": [43.022, -127., "ffe9c8", 3.08, .529, 1.142, .000109, "aac4d4", 1.121, 1.031],
	"pale": [4.614, -116., "ffbe7e", 3.69, .476, 1.124, .000193, "ffc79d", 1.064, 1.046],
	"sunrise": [11.382, 114., "ffcea4", 3.91, .471, 1.101, .000163, "c6ced8", 1.096, 1.068],
	"drift": [47.856, -128., "fff3de", 3.01, .514, 1.161, .000091, "acc3cf", 1.114, 1.072],
	"cloud": [12.876, 116., "ffdbac", 4.26, .418, 1.164, .000134, "bed1da", 1.102, 1.055]
}
# photographic grade: the linear display contrast no longer clips the sky;
# more sky/bounce fill holds shaded steel. Mid contrast comes from a 1D film
# curve (toe and shoulder, never clipping) in the tonemap pass, so all tiers,
# and stills share it at no extra pass (the scene-linear mirror must not).
const SKY_FILL = 1.
var film_curve: ImageTexture


func tone_curve():
	if film_curve != null:
		return film_curve
	var img = Image.create(256, 1, false, Image.FORMAT_RGBH)
	for i in 256:
		var x = (i + .5) / 256.
		var y = clampf(x + .2 * (x - .55) * (1. - 4. * (x - .5) * (x - .5)), 0., 1.)
		img.set_pixel(i, 0, Color(y, y, y))
	film_curve = ImageTexture.create_from_image(img)
	return film_curve


const EXPOSURE_GAIN = .75
const CONTRAST_BIAS = -.04
const SATURATION_BIAS = .062
var choice = "drift"
var config = []
var active = false
var ext = ""
var gain = 1.
var power = 1.
var reference
var map
var high = false


func use(r, id = choice, folder = ext):
	choice = id
	ext = folder
	config = recipes[id].duplicate()
	if reference == null:
		reference = r.skies[0]
	if folder != "":
		var render_dome = Image.load_from_file(ext + "/" + id + "_4k.hdr")
		render_dome.generate_mipmaps()
		map = ImageTexture.create_from_image(render_dome)
	elif id == "cotton":
		map = r.load_texture("cotton345.hdr")
	elif id == "bay":
		map = r.load_texture("bay344.hdr")
	else:
		map = r.load_texture(id + "410.hdr")
	r.skies[0] = map


func set_key(r):
	var s = r.sun
	var e = r.env
	s.rotation_degrees = Vector3(-config[0], config[1], 0.)
	s.light_color = Color(config[2])
	var d = s.global_basis.z.normalized()
	e.sky.sky_material.set_shader_parameter("solstice", Vector4(d.x, d.y, d.z, 1.))
	s.shadow_normal_bias = 1.045
	s.shadow_bias = .049
	s.shadow_opacity = .943
	# Four cascades for the tall tower / short wharf scale change.
	s.directional_shadow_max_distance = 826.
	s.directional_shadow_split_1 = .031
	s.directional_shadow_split_2 = .109
	s.directional_shadow_split_3 = .327
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = config[4] * SKY_FILL
	e.fog_sky_affect = .026
	e.fog_aerial_perspective = .72
	e.fog_light_energy = .9
	e.fog_sun_scatter = .187
	e.tonemap_exposure = config[5] * gain * EXPOSURE_GAIN
	e.adjustment_contrast = (config[8] + CONTRAST_BIAS)
	e.adjustment_color_correction = tone_curve()
	e.ssao_radius = 2.95
	e.ssao_intensity = 1.8
	e.ssao_power = 1.43
	e.ssao_detail = .786
	r.update_west_light()


func adjust(r):
	if config.is_empty():
		return
	var use_day = (
		not r.dusk and not r.ferry_tour and (not r.flight or r.flight_reel) and r.lighting_override.is_empty()
	)
	var e = r.env
	var s = r.sun
	if not use_day:
		if active:
			active = false
			e.sky.sky_material.set_shader_parameter("solstice", Vector4.ZERO)
			e.fog_sky_affect = .15
			e.fog_aerial_perspective = .0
			e.fog_light_energy = 1.
			e.fog_sun_scatter = 0.
			e.adjustment_color_correction = null
			s.shadow_opacity = 1.
		elif e.adjustment_color_correction != null:
			# Tours and weather use their own fog and exposure curves.
			e.adjustment_color_correction = null
			e.fog_aerial_perspective = .217
			e.fog_light_energy = .775
		return
	if not active or absf(s.rotation_degrees.x + config[0]) > .007:
		active = true
		set_key(r)
	var t = r.storm
	var dark = smoothstep(.0, .581, t)
	var heavy = smoothstep(.49, 1., t)
	s.light_energy = config[3] * power * (1. - .85 * t) * (1. - .37 * dark + .055 * heavy)
	s.shadow_opacity = .943 - .49 * dark - .286 * heavy
	e.ambient_light_energy = config[4] * (SKY_FILL + .193 * dark + .424 * heavy)
	e.fog_sun_scatter = .187 * (1. - .984 * dark)
	e.adjustment_contrast = (config[8] + CONTRAST_BIAS) - .059 * dark - .031 * heavy
	e.adjustment_saturation = config[9] + SATURATION_BIAS - .169 * t
	e.fog_density = config[6] * .593 + t * t * .000814
	e.fog_light_color = Color(config[7]).lerp(Color("839dac"), t)
	e.tonemap_exposure = config[5] * gain * (EXPOSURE_GAIN + .013 * dark + .066 * heavy)
	r.tour_daylight()
