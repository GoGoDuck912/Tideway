extends RefCounted
## Fixed paths for direct access to the harbour's binary tiles, audio and art.
## The editor and exported apps both use the same release archive.
const MANIFEST = "res://assets.json"

static var root: String = directory()


static func directory() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://Harbour")
	var executable_dir = OS.get_executable_path().get_base_dir()
	if OS.has_feature("macos"):
		return executable_dir.get_base_dir().path_join("Resources/Harbour")
	return executable_dir.path_join("Harbour")


static func path(file_name: String) -> String:
	return root.path_join(file_name)


## The native pack carries the raw splash for the engine boot surface.
## A project exported in the editor can provide it as an imported texture.
static func splash_image() -> Image:
	const SPLASH = "res://harbour.png"
	if FileAccess.file_exists(SPLASH):
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(SPLASH)) == OK:
			return image
	if ResourceLoader.exists(SPLASH, "Texture2D"):
		var texture := load(SPLASH) as Texture2D
		if texture:
			return texture.get_image()
	return null


## Full hashes are checked by tools/harbour.py at install time. At launch,
## detect partial extractions without streaming the entire world into memory.
static func first_problem(manifest: Dictionary) -> String:
	if manifest.get("version", "") != ProjectSettings.get_setting("application/config/version"):
		return "The game and its asset list have different versions."
	if not manifest.get("files") is Dictionary or manifest.files.is_empty():
		return "The harbour file list is incomplete. Restore assets.json."
	if not DirAccess.dir_exists_absolute(root):
		return "This edition needs the Sydney Harbour data pack."
	for name in manifest.files:
		if (
			not name is String
			or name != name.get_file()
			or not manifest.files[name] is Dictionary
			or not manifest.files[name].has("size")
		):
			return "The harbour file list is damaged. Restore assets.json."
		var file = FileAccess.open(path(name), FileAccess.READ)
		if not file:
			return "Missing file  ·  " + name
		if file.get_length() != int(manifest.files[name].size):
			return "Incomplete file  ·  " + name
	return ""
