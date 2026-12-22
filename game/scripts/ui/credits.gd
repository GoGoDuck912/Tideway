extends RefCounted
## All acknowledgements are available offline from the home screen.
const Files = preload("res://assets.gd")
var visible = false
var close_button: Rect2
var details_button: Rect2
var mouse = Vector2(-100, -100)


func set_open(r, opened: bool):
	visible = opened
	mouse = Vector2(-100, -100)
	r.club.reset_toolbar()
	r.club.ink.clear()
	r.gamepad.interlock()
	r.ui.queue_redraw()


func handle(r, event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_F1, KEY_BACKSPACE]:
			set_open(r, false)
		elif event.keycode == KEY_O:
			details()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_BACK]:
			set_open(r, false)
	elif event is InputEventMouseMotion:
		mouse = event.position
		r.ui.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if close_button.has_point(event.position):
			set_open(r, false)
		elif details_button.has_point(event.position):
			details()


func details():
	var location = Files.path("Credits")
	if DirAccess.dir_exists_absolute(location):
		OS.shell_open(location)


func draw(h, r, ui):
	var x = roundf((h.w - 934.) * .5)
	var y = roundf((h.h - 574.) * .5)
	ui.rect(h, .0, .0, h.w, h.h, Color("031521a6"))
	h.tag_box(Rect2(x, y, 934., 574.), Color("061c29f9"), 18., 1)
	x += 44.
	y += 50.
	ui.flagship(h, x, y - 12., .87)
	ui.type(
		h,
		"SYDNEY HARBOUR     /     " + ProjectSettings.get_setting("application/config/version"),
		x + 846.,
		y + 4.,
		15,
		ui.accent,
		2,
		ui.mono
	)
	ui.line(h, x, y + 31., x + 846., y + 31., ui.rule)
	ui.type(h, "Credits & data", x, y + 88., 36, ui.pale, 0, ui.head)
	var sections = [
		["GAME", "Peike Li  ·  Created with AI assistance  ·  MIT code  ·  Godot 4.5.1"],
		["MAP", "© OpenStreetMap contributors  ·  ODbL 1.0  ·  openstreetmap.org/copyright"],
		["TERRAIN", "© Department Customer Service  ·  USGS  ·  Copernicus  ·  Microsoft"],
		["WATER & TREES", "Wilson & Power  ·  NSW Fisheries  ·  WRI and Meta"],
		["OPERA HOUSE", "Sydney Opera House by Nick Reinhardt  ·  adapted under CC BY 4.0"],
		["ART & SOUND", "Poly Haven  ·  ambientCG  ·  MakeHuman  ·  VSCO 2 CE  ·  Freesound"]
	]
	for i in sections.size():
		var baseline = y + 136. + i * 40.
		ui.type(h, sections[i][0], x, baseline, 14, ui.accent, 0, ui.head)
		ui.fit(h, sections[i][1], x + 173., baseline, 18, ui.pale, 670., 0, h.regular)
	ui.line(h, x, y + 369., x + 846., y + 369., ui.rule)
	ui.type(
		h,
		"Courses are designed for play. Never use this map for navigation.",
		x,
		y + 407.,
		17,
		ui.soft,
		0,
		h.regular
	)
	ui.type(
		h,
		"Full attributions and licence terms are included with the harbour data.",
		x,
		y + 432.,
		17,
		ui.soft,
		0,
		h.regular
	)
	details_button = Rect2(x, y + 462., 258., 43.)
	close_button = Rect2(x + 670., y + 462., 176., 43.)
	h.tag_box(details_button, Color("2a4c5c") if details_button.has_point(mouse) else Color("153949"), 7., 1)
	h.tag_box(close_button, Color("a3ffea") if close_button.has_point(mouse) else ui.accent, 7.)
	ui.type(h, "O     Open credits folder", x + 129., y + 490., 17, ui.pale, 1, ui.body)
	var back = r.gamepad.layout.position("B") if r.gamepad.active else "Esc"
	ui.type(h, back + "     Back", x + 758., y + 490., 17, ui.dark, 1, ui.head)
