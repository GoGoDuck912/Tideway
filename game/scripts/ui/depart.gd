extends RefCounted
## Keep progress visible while the 3D scene and main canvas are being built.
## Two short sets of pre-rendered labels share one copy of the harbour.
const WIDTH = 1920
const HEIGHT = 1200
const STRIP = 251
const ROW = 118
const COUNT = 10
const INK = Color(.011765, .078431, .129412)
var plate: Image
var labels: Image
var active = false
var first = 0


func open(r):
	if DisplayServer.get_name() == "headless":
		return
	plate = preload("res://assets.gd").splash_image()
	labels = Image.load_from_file(r.asset_path("boarding.png"))
	if not plate or not labels:
		return
	if plate.get_size() != Vector2i(WIDTH, HEIGHT):
		return
	if labels.get_size() != Vector2i(WIDTH, STRIP + 2 * COUNT * ROW):
		return
	if plate.get_format() != labels.get_format():
		labels.convert(plate.get_format())
	var path = r.save_root.path_join("interface.cfg")
	var prefs = ConfigFile.new()
	var chinese = false
	if FileAccess.file_exists(path) and prefs.load(path) == OK:
		var language = prefs.get_value("interface", "chinese", false)
		chinese = language is bool and language
	if chinese:
		first = COUNT
		plate.blit_rect(labels, Rect2i(0, 0, WIDTH, STRIP), Vector2i(0, HEIGHT - STRIP))
	active = true
	show(1)


func show(index: int):
	if not active:
		return
	var strip = Rect2i(0, STRIP + (first + index) * ROW, WIDTH, ROW)
	plate.blit_rect(labels, strip, Vector2i(0, HEIGHT - ROW))
	RenderingServer.set_boot_image(plate, INK, true, true)


func done():
	show(COUNT - 1)
	labels = null
	plate = null
	active = false
