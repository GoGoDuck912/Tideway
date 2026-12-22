extends RefCounted
## OSM building-relative coordinates. All existing index arrays and
## simplified surfaces refer to exactly the same vertices as before.
var stream: FileAccess
var maps = Texture2DArray.new()


func install(read: Callable):
	var source = FileAccess.open(read.call("panels145.bin"), FileAccess.READ)
	var layers: Array[Image] = []
	for j in 5:
		var bytes = source.get_32()
		var image = Image.create_from_data(2048, 2048, true, Image.FORMAT_ASTC_4x4, source.get_buffer(bytes))
		layers.append(image)
	var err = maps.create_from_images(layers)
	if err != OK:
		push_error("Building material array " + str(err))
	stream = FileAccess.open(read.call("datum145.bin"), FileAccess.READ)


func apply(a, n):
	if stream.get_32() != n:
		push_error("Mismatched building vertex count")
		return
	a[Mesh.ARRAY_TEX_UV] = stream.get_buffer(n * 8).to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2] = stream.get_buffer(n * 8).to_vector2_array()


func check():
	if stream.get_position() != stream.get_length():
		push_error("Incomplete building coordinates")
	stream.close()
