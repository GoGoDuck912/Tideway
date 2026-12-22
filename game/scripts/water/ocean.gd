extends RefCounted
# In-world metres, east/up/south. The CPU evaluates the same displacement
# bands as sea.gdshader. The optical capillary band has no force on the rigid body.
var wind_fronts: PackedByteArray
var current_map: PackedByteArray
var roller_frames: PackedByteArray
var long_band: PackedByteArray
var estuary_band: PackedByteArray
var mid_band: PackedByteArray
var shelter: PackedByteArray
var wind: PackedByteArray


func install(material: ShaderMaterial, loader: Callable):
	# Spectrum bands are square RGBA images stacked in time. The simulation
	# samples a subset of the same texels on the CPU for hull displacement.
	for row in [
		["swell_frames", 224, 128, "swell132.bin"],
		["estuary_frames", 192, 96, "estuary142.bin"],
		["chop_frames", 192, 120, "chop132.bin"],
		["capillary_frames", 144, 88, "facet132.bin"],
		["current_frames", 208, 96, "stream221.bin"],
		["crossing_waves", 216, 128, "cross_sea457.bin"]
	]:
		var pixels = FileAccess.get_file_as_bytes(loader.call(row[3]))
		var stride = int(row[1]) * int(row[1]) * 4
		assert(pixels.size() == stride * row[2])
		if row[0] == "swell_frames":
			long_band = pixels
		if row[0] == "current_frames":
			roller_frames = pixels
		if row[0] == "chop_frames":
			mid_band = pixels
		if row[0] == "estuary_frames":
			estuary_band = pixels
		var frames: Array[Image] = []
		for j in row[2]:
			var pic = Image.create_from_data(
				row[1], row[1], false, Image.FORMAT_RGBA8, pixels.slice(j * stride, (j + 1) * stride)
			)
			pic.generate_mipmaps()
			frames.append(pic)
		var array = Texture2DArray.new()
		var err = array.create_from_images(frames)
		if err != OK:
			push_error("Wave spectrum " + row[0] + " could not be uploaded, " + str(err))
		material.set_shader_parameter(row[0], array)
	wind_fronts = FileAccess.get_file_as_bytes(loader.call("front223.bin"))
	assert(wind_fronts.size() == 2560 * 1536 * 2)
	var frontal_image = Image.create_from_data(2560, 1536, false, Image.FORMAT_RG8, wind_fronts)
	material.set_shader_parameter("wind_front_map", ImageTexture.create_from_image(frontal_image))
	current_map = FileAccess.get_file_as_bytes(loader.call("flow220.bin"))
	assert(current_map.size() == 1633 * 785 * 4)
	var current_image = Image.create_from_data(1633, 785, false, Image.FORMAT_RGBA8, current_map)
	material.set_shader_parameter("current_field", ImageTexture.create_from_image(current_image))
	shelter = FileAccess.get_file_as_bytes(loader.call("fetch132.bin"))
	wind = FileAccess.get_file_as_bytes(loader.call("gust132.bin"))
	var mask = Image.create_from_data(1633, 785, false, Image.FORMAT_RGBA8, shelter)
	var turbulence = Image.create_from_data(512, 512, false, Image.FORMAT_RGBA8, wind)
	mask.generate_mipmaps()
	turbulence.generate_mipmaps()
	material.set_shader_parameter("fetch_map", ImageTexture.create_from_image(mask))
	material.set_shader_parameter("turbulence_map", ImageTexture.create_from_image(turbulence))


func read_channel(data: PackedByteArray, w: int, h: int, at: Vector2, channel: int, layer: int = 0) -> float:
	var x = at.x * w - .5
	var y = at.y * h - .5
	var i = floori(x)
	var j = floori(y)
	var a = (layer * h + posmod(j, h)) * w
	var b = (layer * h + posmod(j + 1, h)) * w
	var l = posmod(i, w)
	var r = posmod(i + 1, w)
	return (
		lerpf(
			lerpf(data[4 * (a + l) + channel], data[4 * (a + r) + channel], x - i),
			lerpf(data[4 * (b + l) + channel], data[4 * (b + r) + channel], x - i),
			y - j
		)
		/ 255.
	)


func band(data: PackedByteArray, w: int, at: Vector2, frames: int, period: float, t: float) -> float:
	var h = fposmod(t / period, 1.) * frames
	var j = floori(h)
	return (
		(
			(
				lerpf(
					read_channel(data, w, w, at, 0, j % frames),
					read_channel(data, w, w, at, 0, (j + 1) % frames),
					h - j
				)
				* 2.
			)
			- 1.
		)
		* 3.85
	)


func state(q: Vector2, t: float) -> Vector4:
	var uv = ((q + Vector2(15714., 9500.)) / Vector2(26116., 12552.)).clamp(
		Vector2(.00054, .00064), Vector2(.99946, .99936)
	)
	var fetch = read_channel(shelter, 1633, 785, uv, 0)
	var outside = read_channel(shelter, 1633, 785, uv, 1)
	var other = read_channel(shelter, 1633, 785, uv, 2)
	var aperture = read_channel(shelter, 1633, 785, uv, 3)
	var run = q + Vector2(4.08, -1.62) * t
	var field = read_channel(
		wind,
		512,
		512,
		Vector2(run.dot(Vector2(.931, -.365)), run.dot(Vector2(.365, .931))) / Vector2(834., 676.),
		0
	)
	var ambient = read_channel(wind, 512, 512, (q + Vector2(2.3, 1.126) * t) / 1123., 1)
	var energy = .39 + 1.19 * smoothstep(.24, .765, .69 * field + .31 * ambient)
	return Vector4(
		.036 + .072 * fetch + .033 * aperture,
		.013 + .082 * outside + .019 * other,
		energy,
		.33 + .47 * fetch + .21 * aperture
	)


func waterway(q: Vector2) -> Vector4:
	var uv = ((q + Vector2(15714., 9500.)) / Vector2(26116., 12552.)).clamp(
		Vector2(.00054, .00064), Vector2(.99946, .99936)
	)
	return Vector4(
		2. * read_channel(current_map, 1633, 785, uv, 0) - 1.,
		2. * read_channel(current_map, 1633, 785, uv, 1) - 1.,
		read_channel(current_map, 1633, 785, uv, 2),
		read_channel(current_map, 1633, 785, uv, 3)
	)


# Displacement uses the identical warp, multiplicative gains and clocks
# as the rendered crest field. This does not push the user's controls.
func redirect(q: Vector2, t: float, reach: Vector4) -> Vector2:
	var velocity = Vector2(reach.x, reach.y)
	var along = 11.93 + 4.93 * sin(q.x * .01196 - q.y * .00913 + t * .0561)
	var turn = 3.74 * sin(q.x * .01814 + q.y * .01345 - t * .069)
	return velocity * along + Vector2(-velocity.y, velocity.x) * turn + Vector2(-1.94, 2.16) * reach.w


# Two-channel wind atlas. Sample both envelopes at once.
func wind_exposure(axis: Vector2) -> Vector2:
	var uv = axis / Vector2(8765., 5379.) * Vector2(2560., 1536.) - Vector2(.5, .5)
	var i = floori(uv.x)
	var j = floori(uv.y)
	var a = posmod(j, 1536) * 5120
	var b = posmod(j + 1, 1536) * 5120
	var l = posmod(i, 2560) * 2
	var r = posmod(i + 1, 2560) * 2
	var u = uv.x - i
	var v = uv.y - j
	return (
		Vector2(
			lerpf(
				lerpf(wind_fronts[a + l], wind_fronts[a + r], u),
				lerpf(wind_fronts[b + l], wind_fronts[b + r], u),
				v
			),
			lerpf(
				lerpf(wind_fronts[a + l + 1], wind_fronts[a + r + 1], u),
				lerpf(wind_fronts[b + l + 1], wind_fronts[b + r + 1], u),
				v
			)
		)
		/ 255.
	)


func roller_packets(q: Vector2, p: Vector2, t: float, s: Vector4) -> float:
	var bend = p - q - Vector2(.189, -.161) * t
	var axis = q + .635 * bend + Vector2(3.42, -1.23) * t
	var effort = wind_exposure(axis)
	var incoming = effort.x
	var crossing = effort.y
	var coord = (q + .764 * bend + Vector2(.194, .053) * t) / 57.43
	var f = fposmod(t / 14.29, 1.) * 96.
	var j = floori(f)
	var u = lerpf(
		read_channel(roller_frames, 208, 208, coord, 0, j % 96),
		read_channel(roller_frames, 208, 208, coord, 0, (j + 1) % 96),
		f - j
	)
	var v = lerpf(
		read_channel(roller_frames, 208, 208, coord, 2, j % 96),
		read_channel(roller_frames, 208, 208, coord, 2, (j + 1) % 96),
		f - j
	)
	var sw = .24 + .76 * s.w
	return (
		((2. * u - 1.) * 4.12 * incoming * .0492 + (2. * v - 1.) * 4.07 * crossing * .0317) * sw * (.68 + .33 * s.z)
	)


func height(q: Vector2, t: float) -> float:
	var s = state(q, t)
	var reach = waterway(q)
	var drift = redirect(q, t, reach)
	var opposing = Vector2(reach.x, reach.y).dot(Vector2(-.931, .365))
	s.x *= clampf(.974 + .31 * reach.z - .185 * opposing - .194 * reach.w, .63, 1.38)
	s.y *= .922 + .412 * reach.w + .216 * absf(opposing)
	s.z *= .956 + .246 * reach.z + .126 * absf(opposing)
	var current = q + Vector2(.189, -.161) * t
	var p = (
		current
		+ Vector2(
			7.2 * sin(current.y * .032 + current.x * .011) + 2.6 * cos(current.x * .052),
			5.3 * cos(current.x * .027 - current.y * .014) + 2.48 * sin(current.y * .049)
		)
	)
	p += Vector2(2.55 * sin(.013 * q.y + .031 * q.x + .074 * t), 2.18 * sin(.021 * q.x - .019 * q.y - .063 * t))
	p -= drift
	var first = band(long_band, 224, p / 176.3, 128, 27.7, t)
	var other = q + Vector2(.115, .233) * t
	# Same ordered shears as the vertex and optical samplers. The second
	# coordinate must see the already displaced first coordinate.
	other.x += 10.42 * sin(other.y * .01973 - t * .0132) + 3.216 * sin(other.y * .04677 + t * .0157)
	other.y += 9.72 * sin(other.x * .02137 + t * .011) + 2.87 * sin(other.x * .04912 - t * .019)
	other -= .67 * drift
	var xp = Vector2(other.dot(Vector2(.724, .69)), other.dot(Vector2(-.69, .724)))
	var second = band(long_band, 224, xp / 264.7 + Vector2(.27, .73), 128, 27.7, t * .807 + 10.72)
	var chop = band(mid_band, 192, (p + q * .412) / 33.35144, 120, 10.79, t)
	var bay = band(estuary_band, 192, (q + Vector2(-.132, .201) * t + (p - current) * .63) / 71.48, 96, 16.93, t)
	var short_crests = bay * (.020 + .027 * s.w) * (.52 + .48 * s.z)
	return (
		(first * s.x + second * s.y) * (.42 + .273 * s.z)
		+ short_crests
		+ (.0258 * s.w * s.z) * chop
		+ roller_packets(q, p, t, s)
	)
