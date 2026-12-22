extends SceneTree
## Headless integration check for an installed copy. Use a fresh save namespace
## to keep the checks independent of the player's settings and personal bests.

const Assets = preload("res://assets.gd")
const Layout = preload("res://scripts/input/pad_layout.gd")
var problems: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func expect(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		problems.append(description)
		printerr("Failed check ", description)


func test_layouts() -> void:
	var layout := Layout.new()
	var pro = layout.identify("Pro Controller", "", {"vendor_id": 0x057e, "product_id": 0x2009})
	var left = layout.identify("Joy-Con (L)", "", {"vendor_id": 0x057e, "product_id": 0x2006})
	var standard = layout.identify("Gamepad", "", {})
	expect(pro.kind == Layout.Mode.SWITCH, "Switch Pro identification")
	expect(left.kind == Layout.Mode.SOLO, "single Joy-Con identification")
	expect(standard.kind == Layout.Mode.STANDARD, "standard controller identification")


func test_tour(game) -> void:
	var player = game.ferry_player
	game.club.menu_key(game, KEY_F3, false)
	expect(game.ferry_tour and game.flight and game.tour_overlay.visible, "open ferry tour")
	if not game.ferry_tour:
		return
	expect(player.CHAPTERS.size() == 19, "ferry chapters")
	for index in player.CHAPTERS.size():
		if index > 0:
			player.command(game, KEY_DOWN)
		expect(player.chapter(game.flight_t) == index, "next ferry stop %d" % index)
		expect(game.cam.position.is_finite() and game.cam.basis.is_finite(), "tour camera %d" % index)
	player.command(game, KEY_ESCAPE)
	expect(not game.ferry_tour and game.club.screen == "home", "return from tour")
	expect(game.tour_audio.stream == null, "release tour soundtrack")


func test_launches(game) -> void:
	var club = game.club
	for mode in [club.FREE, club.STYLE]:
		club.choice = mode
		var places = club.bases if mode == club.FREE else club.arenas
		for craft in [0, 1]:
			club.settings[mode] = craft
			for index in places.size():
				if mode == club.FREE:
					club.district = index
				else:
					club.arena = index
				club.prepare(game)
				var label := "%s launch %d, craft %d" % [club.MODE[mode][0], index, craft]
				expect(game.sail == (craft == 1) and game.cam.position.is_finite(), label)
				expect(game.safe(game.pos) and not game.near_hull(game.pos), label + " in open water")


func test_profile(game) -> void:
	var book = game.club.book
	var folder: String = game.save_root
	var time_path := folder.path_join("test.txt")
	game.write_time("test.txt", 28.5)
	game.write_time("test.txt", 25.25)
	expect(is_equal_approx(game.read_time("test.txt"), 25.25), "replace a personal best")
	game.write_time("test.txt", NAN)
	expect(is_equal_approx(game.read_time("test.txt"), 25.25), "retain previous time")
	book.write_bytes("test.txt", "12broken".to_utf8_buffer())
	expect(game.read_time("test.txt") == 0.0, "reject incomplete time")
	DirAccess.remove_absolute(time_path)

	var samples := PackedFloat32Array()
	for step in 5:
		samples.append_array(PackedFloat32Array([step * 0.1, -320.0 + step, 250.0, 0.1, 10.0, 0, 0, 0, 0]))
	var name := "trial_east_%s.trace" % book.signature("east")
	book.write_track("east", samples, 0.4)
	expect(book.load_track("east", 0.4) == samples, "load a saved ghost")
	expect(book.load_track("east", 0.8).is_empty(), "reject a ghost from a different run")
	var data := FileAccess.get_file_as_bytes(folder.path_join(name))
	if data.size() >= 48:
		data[-1] ^= 1
		book.write_bytes(name, data)
		expect(book.load_track("east", 0.4).is_empty(), "reject damaged ghost samples")
		data[-1] ^= 1
		data.encode_float(4, NAN)
		book.write_bytes(name, data)
		expect(book.load_track("east", 0.4).is_empty(), "reject an invalid time in the ghost header")
	DirAccess.remove_absolute(folder.path_join(name))


func run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Assets.MANIFEST))
	var issue := Assets.first_problem(manifest)
	if not issue.is_empty():
		printerr(issue)
		quit(2)
		return

	test_layouts()
	var game = load("res://race.tscn").instantiate()
	var folder := OS.get_user_data_dir().path_join("test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(folder) != OK:
		printerr("Could not create the test save folder.")
		quit(1)
		return
	game.save_root = folder + "/"
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	var club = game.club
	expect(club.screen == "home" and not game.instruments.cn, "English home")
	expect(club.sites.size() == 60 and club.bases.size() == 60, "exploration locations")
	expect(club.arenas.size() == 10, "freestyle arenas")
	expect(club.routes.size() == 15, "course catalogue")
	expect(game.film_shots.size() == 28 and absf(game.shot_times.back() - 60.0) < 0.001, "film timeline")
	club.credits.set_open(game, true)
	expect(club.credits.visible, "open credits")
	club.credits.set_open(game, false)
	test_profile(game)
	test_tour(game)
	test_launches(game)

	club.choice = club.RACE
	for index in club.COURSES.size():
		var key = club.COURSES[index]
		club.course = index
		club.prepare(game)
		game.advance_frame(1.0 / 60)
		expect(club.route_key == key and game.route.size() > 1, "course " + key)
		expect(game.pos.is_finite() and game.cam.position.is_finite(), "spawn " + key)
		expect(game.safe(game.pos) and not game.near_hull(game.pos), "starting grid " + key)
		expect(club.pack.riders.size() == 3, "opponents " + key)
	for mode in [club.TRIAL, club.CRUISE, club.STYLE, club.FREE, club.SERIES]:
		club.choice = mode
		if mode in [club.FREE, club.STYLE]:
			club.settings[mode] = 1
		club.prepare(game)
		expect(club.live and club.screen == "ride", club.MODE[mode][0])
		if mode == club.CRUISE:
			expect(club.is_tour(game), "cruise autopilot")
		if mode in [club.FREE, club.STYLE]:
			expect(game.sail, "windsurf board")
		if mode == club.SERIES:
			expect(club.series.live and club.current == club.RACE, "cup heat")

	for legs in club.series.LEGS:
		expect(legs.size() == 3, "three heats per cup")
		for key in legs:
			expect(club.routes.has(key), "cup route " + key)
	print("Completed ", checks, " checks with ", problems.size(), " failures.")
	game.set_process(false)
	root.remove_child(game)
	game.free()
	# The checks never commit a score or a preference. Only remove an empty directory.
	DirAccess.remove_absolute(folder)
	quit(0 if problems.is_empty() else 1)
