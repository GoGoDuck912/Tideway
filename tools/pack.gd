extends SceneTree
## Assemble the game from an explicit list of source files. External assets
## remain seekable and the editor's local caches stay outside the pack.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("Use tools/build_macos.py to supply the pack and source list.")
		quit(1)
		return

	var pack := PCKPacker.new()
	var error := pack.pck_start(args[0])
	if error != OK:
		printerr(error_string(error))
		quit(1)
		return

	var names := FileAccess.get_file_as_string(args[1]).split("\n", false)
	for name in names:
		var url := "res://" + name
		error = pack.add_file(url, url)
		if error != OK:
			printerr("Cannot pack ", url, " (", error_string(error), ")")
			quit(1)
			return

	# All scripts use explicit preloads. The runtime expects a class list
	# even for a project with no globally registered GDScript classes.
	error = pack.add_file("res://.godot/global_script_class_cache.cfg", args[2])
	if error == OK:
		error = pack.flush()
	if error != OK:
		printerr(error_string(error))
		quit(1)
		return
	print("Packed ", names.size(), " project files.")
	quit(0)
