extends RefCounted
## Keep the previous profile intact if the filesystem cannot finish a write.
## Each writer stages its own file on the same volume as the destination.


static func write(path: String, bytes: PackedByteArray) -> bool:
	if path.is_empty():
		return false
	var pending := path + ".part-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(bytes)
	file.flush()
	var complete := file.get_error() == OK and file.get_length() == bytes.size()
	file.close()
	if complete and DirAccess.rename_absolute(pending, path) == OK:
		return true
	DirAccess.remove_absolute(pending)
	return false
