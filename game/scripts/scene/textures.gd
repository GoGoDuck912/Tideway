extends RefCounted
## Decode independent images just ahead of the scene builder. A worker
## owns one Image. Only the main thread touches textures or scene nodes.
const Files = preload("res://assets.gd")
const WINDOW = 6
const SKY = ["day.hdr", "dusk.hdr", "drift410.hdr"]
const CITY = [
	"chart441.png",
	"west156.jpg",
	"red_brick_03_diff_2k.jpg",
	"roof_tiles_diff_2k.jpg",
	"screen207.png",
	"biome140.png",
	"grovebed506.png",
	"streets140.png",
	"sandstone_blocks_04_diff_1k.jpg",
	"rock_face_03_diff_2k.jpg",
	"rock_face_03_nor_2k.jpg",
	"rooms364.jpg",
	"dining.png",
	"apartments.png",
	"wood_planks_grey_diff_2k.jpg",
	"wood_planks_grey_nor_gl_2k.jpg",
	"wood_planks_grey_rough_2k.jpg",
	"granite_wall_diff_2k.jpg",
	"metal_plate_02_diff_2k.jpg",
	"metal_plate_02_nor_gl_2k.jpg",
	"old_sandstone_02_nor_gl_2k.jpg",
	"old_sandstone_02_diff_2k.jpg",
	"mossy_sandstone_diff_2k.jpg",
	"mossy_sandstone_nor_gl_2k.jpg",
	"pennants.png",
	"granite_wall_nor_gl_2k.jpg",
	"asphalt_02_diff_2k.jpg",
	"herringbone_brick_03_diff_2k.jpg",
	"crown349_0.png",
	"crown349_1.png",
	"crown349_2.png",
	"witsand_private_harbor_4k.hdr",
	"araucaria141.png",
	"shelf149.jpg",
	"shelf149_n.jpg",
	# Decode the first lighting panorama while the shoreline index is read.
	"air.hdr"
]
const RIVER = [
	"riverland.png",
	"roofline.png",
	"atelier.png",
	"signal.png",
	"concrete_wall_009_diff_2k.jpg",
	"concrete_wall_009_nor_gl_2k.jpg",
	"dirty_concrete_diff_2k.jpg",
	"concrete_layers_diff_2k.jpg",
	"rusty_painted_metal_diff_2k.jpg",
	"bedding.png",
	"marquees.png",
	"prints.jpg"
]
const WATER = [
	"lee359.png",
	"lid143.png",
	"lagoon140.png",
	"seabed.png",
	"tide508.png",
	"shallows.png",
	"red_sandstone_tiles_diff_2k.jpg",
	"red_sandstone_tiles_nor_gl_2k.jpg",
	"red_sandstone_tiles_rough_2k.jpg",
	"passengers.png",
	"portrait236.png",
	"squall559.hdr",
	"neap559.hdr"
]


class Decode:
	var source: String
	var image: Image
	var task: int = -1

	func _init(path: String):
		source = path

	func run():
		image = Image.load_from_file(source)
		if image and not image.is_empty():
			image.generate_mipmaps()

	func take() -> Image:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1
		else:
			run()
		return image


var plan: Array = []
var next: int = 0
var active: Dictionary = {}
var cache: Dictionary = {}


func begin():
	if not plan.is_empty() or OS.get_processor_count() < 4:
		return
	plan = CITY.duplicate()
	if DisplayServer.get_name() != "headless":
		plan.append_array(RIVER)
	plan.append_array(SKY)
	plan.append_array(WATER)
	fill()


func fill():
	while active.size() < WINDOW and next < plan.size():
		var key: String = plan[next]
		next += 1
		if cache.has(key) or active.has(key):
			continue
		var work = Decode.new(Files.path(key))
		work.task = WorkerThreadPool.add_task(work.run, true, "Decode " + key)
		active[key] = work


func load_texture(file: String) -> Texture2D:
	if cache.has(file):
		var texture = cache[file].get_ref()
		if texture != null:
			return texture
	var work: Decode = active.get(file)
	if not work:
		work = Decode.new(Files.path(file))
	var image = work.take()
	if active.erase(file):
		fill()
	if image == null or image.is_empty():
		push_error("Unreadable harbour texture " + file)
		return null
	var texture = ImageTexture.create_from_image(image)
	cache[file] = weakref(texture)
	return texture


func finish():
	for job in active.values():
		job.take()
	active.clear()
	plan.clear()
	next = 0
