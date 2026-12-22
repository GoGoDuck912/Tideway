extends Node
## Check the data before loading any scripts that allocate the world.
## A bare checkout can explain how to install the matching release.
const Assets = preload("res://assets.gd")
const BACKGROUND = Color("071b29")
const MINT = Color("76f7d4")
const PAPER = Color("f3fbff")
const MUTED = Color("c3d6dc")
var setup: Control
var message: Label
var launching := false


func _ready():
	launch()


func launch():
	if launching:
		return
	var data = null
	if FileAccess.file_exists(Assets.MANIFEST):
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(Assets.MANIFEST)) == OK:
			data = parser.data
	var archive := "Tideway-Harbour-%s.zip" % ProjectSettings.get_setting("application/config/version")
	var problem := "Missing or invalid assets.json. Restore the matching game files."
	if data is Dictionary:
		problem = Assets.first_problem(data)
	if not problem.is_empty():
		if DisplayServer.get_name() == "headless":
			printerr(problem + " Extract " + archive + " into game/.")
			get_tree().quit(2)
			return
		if not setup:
			show_setup(archive)
		message.text = problem
		return
	launching = true
	if setup:
		setup.queue_free()
	# Overlap the first map and facade decodes with the scene's script load.
	var textures = preload("res://scripts/scene/textures.gd").new()
	textures.begin()
	var game = load("res://race.tscn").instantiate()
	game.textures = textures
	add_child(game)


func text(parent: Control, value: String, size: int, colour: Color) -> Label:
	var label = Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func action(parent: Control, title: String, execute: Callable, primary: bool = false) -> Button:
	var button = Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(194, 55)
	button.add_theme_font_size_override("font_size", 18)
	for key in ["normal", "hover", "pressed", "focus"]:
		var panel = StyleBoxFlat.new()
		panel.set_corner_radius_all(8)
		panel.bg_color = MINT if primary else Color("1b3947")
		if key == "hover":
			panel.bg_color = panel.bg_color.lightened(.15)
		if key == "focus":
			panel.bg_color = Color.TRANSPARENT
			panel.set_border_width_all(2)
			panel.border_color = PAPER
		button.add_theme_stylebox_override(key, panel)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, BACKGROUND if primary else PAPER)
	button.pressed.connect(execute)
	parent.add_child(button)
	return button


func show_setup(archive: String):
	setup = Control.new()
	add_child(setup)
	setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background = TextureRect.new()
	setup.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cover := Assets.splash_image()
	if cover:
		background.texture = ImageTexture.create_from_image(cover)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var shade = ColorRect.new()
	setup.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("031525d9")
	var centre = CenterContainer.new()
	setup.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box = PanelContainer.new()
	var panel = StyleBoxFlat.new()
	panel.set_corner_radius_all(18)
	panel.bg_color = Color("08212ff7")
	panel.set_content_margin_all(46)
	panel.set_border_width_all(1)
	panel.border_color = Color("345761")
	box.add_theme_stylebox_override("panel", panel)
	centre.add_child(box)
	var rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	box.add_child(rows)
	text(rows, "T I D E W A Y      /      S Y D N E Y    H A R B O U R", 15, MINT)
	text(rows, "Set up Sydney Harbour" if OS.has_feature("editor") else "Harbour data unavailable", 40, PAPER)
	message = text(rows, "", 20, MUTED)
	if OS.has_feature("editor"):
		text(rows, archive, 22, MINT)
		text(
			rows,
			"Download the archive from Releases. Place its Harbour folder next to project.godot.\nThen choose Check again to start the game.",
			19,
			PAPER
		)
	else:
		text(rows, "Restore the complete game from the macOS release archive and relaunch Tideway.", 18, PAPER)
	var actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	rows.add_child(actions)
	var try_again = action(actions, "Check again", launch, true)
	if OS.has_feature("editor"):
		action(actions, "Open game folder", func(): OS.shell_open(Assets.root.get_base_dir()))
	action(actions, "Quit", func(): get_tree().quit())
	try_again.grab_focus()


func _unhandled_key_input(event: InputEvent):
	if not launching and event.is_pressed() and event.keycode == KEY_ESCAPE:
		get_tree().quit()
