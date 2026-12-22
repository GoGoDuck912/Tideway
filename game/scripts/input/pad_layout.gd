extends RefCounted
## SDL 3 describes positions. The game describes printed letters, everywhere
## from the club to the film. Keep remapping local to this one game's events.
enum Mode { AUTO, SWITCH, LABELS, STANDARD, SOLO, CUSTOM }
const FACE = [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y]
const BAYX = [JOY_BUTTON_B, JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_X]
const NINTENDO = 0x057e
var devices = {}
var prefs = {}
var selected = -1
var mode = Mode.AUTO
var kind = Mode.STANDARD
var face = FACE
var name = ""
var key = ""
var is_nintendo = false
var solo = false


func identify(label: String, guid: String, info: Dictionary) -> Dictionary:
	var raw = str(info.get("raw_name", ""))
	var vendor = str(info.get("vendor_id", 0)).to_int()
	var product = str(info.get("product_id", 0)).to_int()
	var id = guid.to_lower().strip_edges()
	var has_id = id.length() == 32 and id != "00000000000000000000000000000000"
	var n_vendor = vendor == NINTENDO or (has_id and id.substr(8, 4) == "7e05")
	var short_name = label.strip_edges().to_lower()
	var text = (short_name + " " + raw.to_lower()).replace("_", " ").replace("‑", "-")
	var compact = text.replace("-", "").replace(" ", "")
	var joy = compact.contains("joycon")
	var n = (
		joy
		or n_vendor
		or text.contains("nintendo")
		or short_name == "pro controller"
		or raw.to_lower() == "pro controller"
		or compact.contains("switchpro")
		or text.contains("switch controller")
		or text.contains("switch 2")
	)
	var pair = (
		text.contains("pair")
		or text.contains("combined")
		or text.contains("(l/r)")
		or text.contains("l+r")
		or (text.contains("(l)") and text.contains("(r)"))
		or (n_vendor and product == 0x200e)
	)
	var side = text.contains("(l)") or text.contains("(r)") or text.contains("left") or text.contains("right")
	var one = not pair and ((joy and side) or (n_vendor and product in [0x2006, 0x2007]))
	var chosen = Mode.SOLO if one else (Mode.SWITCH if n else Mode.STANDARD)
	# A model key, never the device path or serial number.
	var identity = "guid-" + id if has_id else "%d-%d-%s" % [vendor, product, short_name.left(80)]
	return {
		"id": identity,
		"name": (label if label != "" else raw).replace("\n", " ").strip_edges().left(80),
		"kind": chosen
	}


func add(id: int):
	if id not in Input.get_connected_joypads():
		return
	devices[id] = identify(Input.get_joy_name(id), Input.get_joy_guid(id), Input.get_joy_info(id))
	if selected < 0 or selected == id:
		select(id)


func remove(id: int):
	devices.erase(id)
	if selected == id:
		select(-1)


func select(id: int):
	if id < 0 and devices.size() == 1:
		id = devices.keys()[0]
	selected = id
	var desc = devices.get(id, {"name": "", "id": "", "kind": Mode.STANDARD})
	name = desc.name
	key = desc.id
	var opt = prefs.get(key, {})
	mode = opt.get("mode", Mode.AUTO)
	kind = desc.kind if mode == Mode.AUTO else mode
	solo = kind == Mode.SOLO
	is_nintendo = kind != Mode.STANDARD
	face = BAYX if kind == Mode.SWITCH else (opt["map"] if mode == Mode.CUSTOM else FACE)


func valid_map(mapping):
	if not (mapping is Array and mapping.size() == 4):
		return false
	for i in FACE:
		if i not in mapping or not mapping[i] is int:
			return false
	return true


func restore(raw):
	prefs.clear()
	if raw is Dictionary:
		for id in raw:
			if not id is String or id.length() > 128 or id.is_empty() or prefs.size() >= 64:
				continue
			var entry = raw[id]
			if not entry is Dictionary or not entry.get("mode") is int:
				continue
			var layout = entry.mode
			if layout == Mode.CUSTOM and valid_map(entry.get("map")):
				prefs[id] = {"mode": layout, "map": entry["map"].duplicate()}
			elif layout in [Mode.SWITCH, Mode.LABELS, Mode.STANDARD, Mode.SOLO]:
				prefs[id] = {"mode": layout}
	select(selected)


func change(next: int, custom = []):
	if key == "" or next < Mode.AUTO or next > Mode.CUSTOM:
		return false
	if next == Mode.CUSTOM and not valid_map(custom):
		return false
	if next == Mode.AUTO:
		prefs.erase(key)
	elif next == Mode.CUSTOM:
		prefs[key] = {"mode": next, "map": custom.duplicate()}
	else:
		prefs[key] = {"mode": next}
	select(selected)
	return true


func cycle():
	return change((mode + 1) % Mode.CUSTOM if mode != Mode.CUSTOM else Mode.AUTO)


func profile(h):
	var t = [
		h.l("Auto", "自动"),
		"Switch",
		h.l("Switch · native letters", "Switch · 已按字母"),
		h.l("Standard", "通用"),
		"Joy-Con · " + h.l("solo", "单只"),
		h.l("Custom", "自定义")
	][kind]
	if mode == Mode.AUTO:
		t = h.l("Auto  /  ", "自动　/　") + t
	return t


func button(raw: int) -> int:
	if raw in FACE:
		return face[raw]
	if solo and raw in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP]:
		return [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP].find(raw)
	if solo:
		if raw == JOY_BUTTON_BACK:
			return JOY_BUTTON_START
		if raw == JOY_BUTTON_RIGHT_STICK:
			return JOY_BUTTON_LEFT_STICK
	return raw


func label(standard: String) -> String:
	if not is_nintendo:
		return standard
	if solo:
		if standard in ["LT", "RT"]:
			return "SL" if standard == "LT" else "SR"
		if standard == "LB":
			return "SL"
		if standard == "RB":
			return "SR"
		if standard == "Start":
			return "±"
		if standard == "Back":
			return "L3"
	return {"RT": "ZR", "LT": "ZL", "LB": "L", "RB": "R", "Start": "+", "Back": "−"}.get(standard, standard)


func position(text: String) -> String:
	if not solo:
		return text
	var hits = letters.search_all(text)
	for i in range(hits.size() - 1, -1, -1):
		var m = hits[i]
		text = (
			text.left(m.get_start())
			+ {"A": "↓", "B": "→", "X": "←", "Y": "↑"}[m.get_string()]
			+ text.substr(m.get_end())
		)
	return text


var letters = RegEx.new()
var tokens = RegEx.new()


func _init():
	letters.compile("(?<![A-Za-z0-9_])(A|B|X|Y)(?![A-Za-z0-9_])")
	tokens.compile("(?<![A-Za-z0-9_])(RT|LT|LB|RB|Start|Back)(?![A-Za-z0-9_])")


func prompts(s: String) -> String:
	# Only replace button tokens, never letters within words such as CHART.
	if not is_nintendo:
		return s
	var hits = tokens.search_all(s)
	for i in range(hits.size() - 1, -1, -1):
		var m = hits[i]
		s = s.left(m.get_start()) + label(m.get_string()) + s.substr(m.get_end())
	return position(s)
