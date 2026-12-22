extends RefCounted
## The keys in this guide are also the buttons. Send the same event as
## the keyboard, so that changing craft, film and course still perform
## the normal handover. New profiles start in English.
const ProfileStore = preload("res://scripts/events/profile_store.gd")
var buttons = []
var pointer = Vector2(-999., -999.)
var page = 0
var board_preview = false
var preference = "user://interface.cfg"
var caption = {
	"Manual steering": "手动转向",
	"Finish the rig change": "请先完成换舷",
	"Obstacle   /   Turn or press Backspace": "前方有障碍　转向或按 Backspace 返回航标",
	"Ferry contact": "碰到轮渡",
	"Yacht contact": "碰到游艇",
	"Clear": "晴天",
	"Overcast": "阴天",
	"Rain squall": "阵雨",
	"Jet ski": "水上摩托",
	"Jet ski    /    Quay": "水上摩托　/　环形码头",
	"Windsurf    /    Quay": "帆板　/　环形码头",
	"Audio    /    Live": "声音　/　开",
	"Audio    /    Muted": "声音　/　静音",
	"Lens    /    On": "镜头效果　/　开",
	"Lens    /    Off": "镜头效果　/　关",
	"Shoreline filter    /    On": "远岸抗闪烁　/　开",
	"Shoreline filter    /    Off": "远岸抗闪烁　/　关",
	"Rider motion   /   Natural": "骑手动态　/　自然",
	"Rider motion   /   Rigid": "骑手动态　/　固定",
	"Tack    /    A or D for manual steering": "迎风换舷　按 A 或 D 接管转向",
	"Gybe    /    A or D for manual steering": "顺风换舷　按 A 或 D 接管转向",
	"Hold Tab to look down      •      Drag to look around": "按住 Tab 低头　拖动鼠标环顾四周",
	"Orbit    /    Drag to turn    •    Scroll to zoom": "环绕视角　拖动旋转　滚轮缩放",
	"Cockle Bay    /    Guided tour": "科克湾　/　自动领航",
	"Windsurf    W / S   Trim sail   •   A / D   Turn": "帆板　W / S 调帆　A / D 转向",
	"Ride camera": "驾驶视角",
	"Rider   /   Golden waves": "骑手　/　金色卷发",
	"Rider   /   Surf helmet": "骑手　/　冲浪头盔",
	"Rider   /   Helmet and shield": "骑手　/　头盔与面罩",
	"Rider   /   Ponytail": "骑手　/　马尾",
	"Drag to turn    •    Scroll to zoom    •    U for style    •    J to exit": "拖动旋转　滚轮缩放　U 换装备　J 退出",
	"Rider    •    Drag or zoom    •    Shift M to compare    •    Esc to return": "拖动或缩放　Shift M 切换动态　Esc 返回",
	"Aerial    /    Shift V for overhead": "航拍　/　Shift V 俯视",
	"Overhead    /    Shift V to return": "俯视　/　Shift V 返回",
	"Quality   /   2x MSAA + SMAA": "抗锯齿　/　2× MSAA + SMAA",
	"Performance   /   SMAA": "抗锯齿　/　SMAA"
}
var skies = ["海港蓝", "积云", "晨光", "日出", "金色时刻", "午后", "薄暮"]
var quality = ["流畅", "均衡", "电影"]


func message(h, s):
	if not h.cn:
		return s
	if caption.has(s):
		return caption[s]
	if s.begins_with("Wind   "):
		return s.replace("Wind   ", "风力  ")
	if s.begins_with("Light    "):
		var index = (
			["Harbour blue", "Cumulus", "East light", "Sunrise", "Golden hour", "Afternoon", "Last light"]
			. find(s.trim_prefix("Light    /    "))
		)
		if index >= 0:
			return "日光　/　" + skies[index]
		return s.replace("Light    ", "日光  ")
	if s.begins_with("Picture"):
		return s.replace("Picture", "画质").replace("Sport", quality[0]).replace("Balanced", quality[1]).replace(
			"Cinema", quality[2]
		)
	if s.ends_with("Free ride"):
		return s.replace("Free ride", "自由驾驶")
	return s


func init(h, r):
	preference = r.save_root.path_join("interface.cfg")
	if FileAccess.file_exists(preference):
		var spec = ConfigFile.new()
		if spec.load(preference) == OK:
			var language = spec.get_value("interface", "chinese", false)
			h.cn = language is bool and language


func flag(spec, k, fallback):
	var v = spec.get_value("ride", k, fallback)
	return v if v is bool else fallback


func restore(h, r):
	if not FileAccess.file_exists(preference):
		return
	var prefs = ConfigFile.new()
	if prefs.load(preference) != OK:
		return
	var tier = prefs.get_value("ride", "picture", r.render_settings.tier)
	if tier is int and tier >= 0 and tier <= 2 and r.render_settings.tier != tier:
		r.render_settings.set_preset(r, tier)
	var wear = prefs.get_value("ride", "gear", r.rider_outfit)
	if wear is int and wear >= 0 and wear <= 3:
		r.rider_outfit = wear
	h.simple = flag(prefs, "minimal", h.simple)
	r.lens_effects.optics = flag(prefs, "optics", r.lens_effects.optics)
	r.render_settings.coast_filter(flag(prefs, "calm", r.render_settings.calm))
	var vp = r.get_viewport()
	vp.msaa_3d = (
		Viewport.MSAA_2X if flag(prefs, "msaa", vp.msaa_3d != Viewport.MSAA_DISABLED) else Viewport.MSAA_DISABLED
	)
	r.gamepad.rumble = flag(prefs, "haptics", true)
	r.gamepad.layout.restore(prefs.get_value("gamepad", "profiles", {}))
	r.audio.stream_paused = flag(prefs, "quiet", r.audio.stream_paused)
	r.soundscape.silence(r.audio.stream_paused)


func store(h, r):
	if r.film_active or r.backgrounded or r.ferry_tour or r.flight:
		return
	var spec = ConfigFile.new()
	if FileAccess.file_exists(preference):
		spec.load(preference)
	spec.set_value("interface", "chinese", h.cn)
	spec.set_value("ride", "picture", r.render_settings.tier)
	spec.set_value("ride", "calm", r.render_settings.calm)
	spec.set_value("ride", "msaa", r.get_viewport().msaa_3d != Viewport.MSAA_DISABLED)
	spec.set_value("ride", "optics", r.lens_effects.optics)
	spec.set_value("ride", "minimal", h.simple)
	spec.set_value("ride", "quiet", r.audio.stream_paused)
	spec.set_value("ride", "gear", r.rider_outfit)
	spec.set_value("ride", "haptics", r.gamepad.rumble)
	spec.set_value("gamepad", "profiles", r.gamepad.layout.prefs)
	if not ProfileStore.write(preference, spec.encode_to_text().to_utf8_buffer()):
		push_warning("Could not save Tideway ride preferences")


func set_language(h, r):
	h.cn = not h.cn
	store(h, r)


func press(h, r, key, shift):
	var action = InputEventKey.new()
	action.keycode = key
	action.pressed = true
	action.shift_pressed = shift
	r._input(action)


func handle(h, r, event):
	var paused = r.paused or r.finished
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed)
	):
		if event.keycode == KEY_SLASH:
			set_language(h, r)
			r.say(h.l("Language   /   English", "语言　/　简体中文"))
			r.ui.queue_redraw()
			return true
		if paused and (not r.finished or r.club.enabled) and event.keycode in [KEY_TAB, KEY_PERIOD, KEY_COMMA]:
			if event.keycode == KEY_TAB:
				page = 1 if page == 0 else 0
			elif event.keycode == KEY_PERIOD:
				page = 2 if page != 2 else 0
			else:
				r.gamepad.rumble = not r.gamepad.rumble
				if not r.gamepad.rumble:
					r.gamepad.stop()
				store(h, r)
			buttons.clear()
			r.ui.queue_redraw()
			return true
	if not paused:
		return false
	if event is InputEventMouseMotion:
		pointer = event.position
		r.ui.queue_redraw()
		return true
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for item in buttons:
				if item[0].has_point(event.position):
					var key = item[1]
					var shift = item[2]
					buttons.clear()
					press(h, r, key, shift)
					r.ui.queue_redraw()
					return true
		return true
	return false


func button(h, x, y, w, txt, key, shift = false, bold = false):
	var box = Rect2(x, y - 23, w, 35)
	buttons.append([box, key, shift])
	var hover = box.has_point(pointer)
	var tint = h.green if bold else (Color("315764") if hover else Color("173541"))
	if hover and bold:
		tint = Color("b4ffe9")
	h.tag_box(box, tint, 8, 0 if bold else 1)
	h.words(txt, x + w * .5, y, 15, h.corners if bold else h.white, 1, h.f, .0)


func item(h, p, desc):
	var box = Rect2(p + Vector2(-9, -23), Vector2(385, 32))
	var can = desc.size() > 2 and desc[2] != 0
	if can:
		buttons.append([box, desc[2], bool(desc[3]) if desc.size() > 3 else false])
		if box.has_point(pointer):
			h.tag_box(box, Color("224550"), 6)
	h.words(desc[0], p.x, p.y, 15, h.green)
	var width = h.regular.get_string_size(desc[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var size = clampi(floori(17. * 250. / maxf(width, 1.)), 13, 17)
	h.words(desc[1], p.x + 134., p.y, size, h.white, 0, h.regular)


func paint(h, r):
	if r.gamepad.testing(r):
		r.gamepad.tester.paint(h, r, r.gamepad)
		return
	var done = r.finished and not r.club.enabled
	var menu = r.club.enabled and r.club.previous_screen == "home"
	var tint = Color("06182393")
	h.ui.draw_rect(Rect2(.0, .0, h.w, h.h), tint)
	var tall = 399. if done else 583.
	var a = Vector2(roundf(h.w * .5 - 450.), roundf((h.h - tall) * .5))
	h.tag_box(Rect2(a, Vector2(900, tall)), Color("071b26f5"), 20, 1)
	var x = a.x + 40.
	var y = a.y + 44.
	var right = x + 820.
	var light = h.green
	h.mark(Vector2(x, y - 11), .93, light)
	h.words("T I D E W A Y", x + 39., y, 16, h.white)
	var place = "Circular Quay" if r.quay_route else "Manly"
	var label = "4.22 km" if r.quay_route else "14.4 km"
	if r.club.enabled:
		var c = r.club
		var line = c.route_data if c.live else c.selected_route()
		place = c.text(h, c.MODE[c.current if c.live else c.choice])
		label = (
			"%.2f km" % (line.metres * .001)
			if (c.current if c.live else c.choice) not in [c.FREE, c.STYLE]
			else "Sydney"
		)
	h.words(place + "    /    " + label, x + 194., y, 16, h.chalk, 0, h.regular)
	button(h, right - 109., y, 109., h.l("/    EN  ·  ZH", "/    English"), KEY_SLASH)
	if not done:
		var next = h.l("Tab    Settings", "Tab    画面与声音") if page == 0 else h.l("Tab    Controls", "Tab    操作说明")
		button(
			h,
			right - 411.,
			y,
			112.,
			h.l(".   Pad", ".    手柄") if page != 2 else h.l(".   Return", ".    返回"),
			KEY_PERIOD
		)
		button(h, right - 286., y, 164., next, KEY_TAB)
	var title = place if done else (h.l("Ride paused", "已暂停") if page == 0 else h.l("Picture & sound", "画面与声音"))
	if menu and page == 0:
		title = h.l("Controls", "操作说明")
	if not done and page == 2:
		title = h.l("Gamepad", "手柄操作")
		if r.gamepad.layout.is_nintendo:
			title = "Switch    /    " + h.l("Controls", "手柄操作")
		if r.gamepad.detached:
			title = h.l("Controller disconnected", "手柄已断开")
	var mode = h.l("Windsurf", "帆板") if r.sail else h.l("Jet ski", "水上摩托")
	if r.autopilot:
		mode = h.l("Guided tour", "自动领航")
	if page == 2 and menu:
		mode = h.l("Windsurf", "帆板") if board_preview else h.l("Jet ski", "水上摩托")
	h.words(title, x - 1, y + 63., 39, h.white)
	h.words(mode if menu else mode + "     " + r.stamp(r.elapsed), right, y + 62., 21, light, 2)
	h.line(Vector2(x, y + 87), Vector2(right, y + 87), h.border)
	if done:
		var best = r.quay_best if r.quay_route else r.best
		var display = [
			["%02d  /  %02d" % [r.gate, r.route.size() - 1], h.l("GATES", "通过航标")],
			[r.stamp(best) if best > 0. else "—", h.l("JET SKI BEST", "水上摩托最佳成绩")],
			[str(r.count), h.l("CONTACTS", "接触次数")]
		]
		for j in 3:
			var tx = x + [0., 322., 640.][j]
			h.words(display[j][1], tx, y + 130., 14, light)
			h.words(display[j][0], tx, y + 187., 47, h.white, 0, h.digits)
		var notice = (
			h.l("Time trial", "计时赛")
			if r.course_ok and not r.free and not r.sail
			else h.l("Practice run   /   Personal best unchanged", "练习航程　/　不计入个人最佳成绩")
		)
		if r.split_times.eligible(r) and r.split_times.index == r.route.size() - 1:
			if r.split_times.achieved:
				notice = h.l("New personal best", "刷新个人最佳成绩")
			if r.split_times.compare:
				notice += h.l("    /    Difference    ", "　/　与此前最佳相差　") + r.split_times.label()
		h.words(notice, x, y + 236., 16, h.chalk)
		var pad = r.gamepad.active
		button(h, x, y + 293., 148., ("A" if pad else "R") + h.l("    Restart", "    重开"), KEY_R, false, true)
		button(h, x + 164., y + 293., 142., ("B" if pad else "F") + h.l("    Free ride", "    自由驾驶"), KEY_F)
		button(
			h,
			x + 322.,
			y + 293.,
			245.,
			("X" if pad else "Shift Return") + h.l("    Course", "    切换路线"),
			KEY_ENTER,
			true
		)
		button(
			h,
			x + 583.,
			y + 293.,
			124.,
			(r.gamepad.layout.label("Back") if pad else "Shift P") + h.l("    Film", "    短片"),
			KEY_P,
			true
		)
		button(h, x + 723., y + 293., 97., h.l("Q    Quit", "Q    退出"), KEY_Q)
		return
	var left = []
	var other = []
	if page == 0:
		left = [
			["W   S", h.l("Sheet in / Ease out", "收帆 / 放帆") if r.sail else h.l("Throttle / Reverse", "加速 / 倒车")],
			["A   D", h.l("Steer", "转向")],
			["Space", h.l("Depower", "卸风") if r.sail else h.l("Brake", "刹车")],
			(
				["Z   X", h.l("Tack / Gybe", "迎风换舷 / 顺风换舷")]
				if r.sail
				else ["G", h.l("Jump above 25 km/h", "时速超过 25 公里后起跳")]
			),
			["B", h.l("Switch craft", "切换载具"), KEY_B],
			["T", h.l("Guided tour / Take over", "自动领航 / 接管"), KEY_T],
			["R", h.l("Restart", "重新出发"), KEY_R],
			["F", h.l("Free ride / Course", "自由驾驶 / 赛道"), KEY_F],
			(
				["Return", h.l("Choose mode", "模式选择"), KEY_ENTER, false]
				if r.club.enabled
				else ["Shift  Return", h.l("Switch course", "切换路线"), KEY_ENTER, true]
			)
		]
		if r.club.enabled:
			var c = r.club
			if menu:
				left[4] = ["B", h.l("Choose craft", "选择载具")]
				left[5] = ["T", h.l("Cruise", "巡航游览"), KEY_T]
				left[6] = ["1   2", h.l("Manly / Olympic Park", "曼利 / 奥林匹克公园")]
				left[7] = ["N", h.l("Career & liveries", "生涯与涂装"), KEY_N]
			else:
				left[4] = ["B", h.l("Change craft & explore", "切换载具，转为自由探索"), KEY_B]
				left[5] = [
					"T",
					(
						h.l("Take over / Cruise", "接管 / 继续巡航")
						if c.current == c.CRUISE or c.tour_again
						else h.l("Choose a cruise", "选择巡航线路")
					),
					KEY_T
				]
				left[7] = ["F", h.l("Explore / Menu", "自由探索 / 菜单"), KEY_F]
				if c.current == c.TRIAL:
					left[8] = ["N", h.l("Personal ghost", "开关个人最佳回放"), KEY_N]
				elif c.current == c.FREE:
					left[8] = ["N", h.l("Map & fast travel", "地图与快速移动"), KEY_N]
				elif c.current == c.CRUISE:
					left[8] = ["Shift  T", h.l("Tour cameras", "巡航运镜"), KEY_T, true]
		other = [
			["C", h.l("Camera", "切换视角"), KEY_C],
			["Shift  C", h.l("Sport camera", "运动视角"), KEY_C, true],
			["U", h.l("Rider gear", "骑手装备"), KEY_U],
			["H   /   Shift  H", h.l("Hide / Minimal HUD", "隐藏界面 / 精简界面")],
			["L   K   V", h.l("Dusk / Weather / Wind", "黄昏 / 天气 / 风力")],
			["M", h.l("Mute / Unmute", "静音 / 恢复声音"), KEY_M],
			["Shift  V", h.l("Aerial / Overhead", "航拍 / 俯视"), KEY_V, true],
			["J   /   O", h.l("Rider / Orbit camera", "骑手 / 环绕视角")],
			["Tab   /   Drag", h.l("Look down / around at helm", "第一人称低头 / 环顾四周")]
		]
	elif page == 2:
		var layout = r.gamepad.layout
		var board = board_preview if menu else r.sail
		var vibe = h.l("On", "开") if r.gamepad.rumble else h.l("Off", "关")
		var style = h.l(r.render_settings.NAMES[r.render_settings.tier], quality[r.render_settings.tier])
		left = [
			["RT   LT", h.l("Sheet in / Ease out", "收帆 / 放帆") if board else h.l("Throttle / Reverse", "加速 / 倒车")],
			[h.l("Left stick", "左摇杆"), h.l("Steer", "转向")],
			[h.l("Right stick", "右摇杆"), h.l("Look around", "跟拍 / 第一人称环顾")],
			["A    /    B", h.l("Gybe / Depower", "顺风换舷 / 卸风") if board else h.l("Jump / Brake", "腾空 / 刹车")],
			["X    /    Y", h.l("Craft / Camera", "切换载具 / 视角")],
			[
				"LB    /    RB",
				h.l("Tack / Gybe", "迎风换舷 / 顺风换舷") if board else h.l("Gear / Sport camera", "装备 / 运动视角")
			],
			["↑    /    ↓", h.l("Tour / Last gate", "自动领航 / 返回航标")],
			["←    /    →", h.l("Weather / Daylight", "天气 / 日光")],
			["Start    /    Back", h.l("Pause / Film", "暂停 / 观看短片")]
		]
		if r.club.enabled:
			left[8] = ["Start    /    Back", h.l("Pause / Chart or menu", "暂停 / 地图或菜单")]
		other = [
			[h.l("PAUSED", "暂停时"), h.l("Button shortcuts", "可直接按键操作")],
			["A    /    B", h.l("Resume", "继续"), KEY_P],
			["X    /    Y", h.l("Course / Language", "路线 / 语言")],
			["LB    /    RB", h.l("Restart / Free ride", "重开 / 自由驾驶")],
			[
				"↑    /    ↓",
				h.l("Gear / Sound ", "装备 / 声音 ") + (h.l("off", "关") if r.audio.stream_paused else h.l("on", "开"))
			],
			["←    /    →", (h.l("Minimal", "精简") if h.simple else h.l("Full HUD", "完整界面")) + " / " + style],
			[h.l("R3   or   ,", "R3    或    ,"), h.l("Impact feedback    ", "触水震动    ") + vibe, KEY_COMMA],
			[h.l("FILM", "短片中"), h.l("LB / RB    Change shot", "LB / RB    切换镜头")],
			["A    /    B", h.l("Take over / Exit film", "接管驾驶 / 返回")]
		]
		if r.club.enabled:
			other[0] = (
				[h.l("HOME", "主菜单"), h.l("A   Start   /   X   Options", "A  出发　/　X  选项")]
				if menu
				else [h.l("PAUSED", "暂停时"), h.l("A / B    Resume", "A / B    继续")]
			)
			other[1] = [
				"X    /    Y", h.l("Back / Language", "返回 / 语言") if menu else h.l("Menu / Language", "主菜单 / 语言")
			]
			other[2] = [
				"LB    /    RB",
				(
					h.l("Preview both craft", "查看两种载具按键")
					if menu
					else (
						h.l("Restart / Menu", "重开 / 主菜单")
						if r.club.current == r.club.FREE
						else h.l("Restart / Free ride", "重开 / 自由驾驶")
					)
				)
			]
			other[3] = ["L3    /    G", h.l("Controller test", "检测手柄与校正"), KEY_G]
			other[7] = [h.l("CHART", "地图中"), h.l("Y    Bays / Landmarks", "Y    沿岸 / 地标")]
			other[8] = ["A    /    X", h.l("Mark / Travel", "标记 / 传送")]
		if layout.is_nintendo:
			left[1][1] = (
				h.l("Steer / Fine trim", "转向 / 微调帆角") if board else h.l("Steer / Fine throttle", "转向 / 微调油门")
			)
			if layout.solo:
				left[0][0] = h.l("Stick ↑ ↓", "摇杆 ↑ ↓") if board else "SR   SL"
				left[2] = ["±", h.l("Pause / Controls", "暂停 / 操作说明")]
				left[3][0] = h.l("South / East", "下键 / 右键")
				left[4][0] = h.l("West / North", "左键 / 上键")
				if not board:
					left[5] = [h.l("Stick ↑ ↓", "摇杆 ↑ ↓"), h.l("Precise input", "精细调节")]
				left[6] = [h.l("Stick click", "按下摇杆"), h.l("Map or menu", "地图或菜单")]
				left[7] = ["SL  /  SR", h.l("Home · Locker / Film", "主菜单 · 档案 / 短片")]
				left[8] = [h.l("Stick press", "按下摇杆"), h.l("Home · Controller test", "主菜单 · 手柄检测")]
				other[5][0] = h.l("Stick ← →", "摇杆 ← →")
				other[4][0] = h.l("Stick ↑ ↓", "摇杆 ↑ ↓")
				other[6] = [h.l("Solo", "单只"), h.l("SL / SR on top", "SL / SR 朝上")]
			for row in left:
				row[0] = layout.prompts(row[0])
			for row in other:
				row[0] = layout.prompts(row[0])
				if layout.solo:
					row[1] = layout.position(row[1])
			if not r.club.enabled:
				other[7][1] = layout.prompts(other[7][1])
	else:
		var preset = r.render_settings.tier
		var supersample = r.get_viewport().msaa_3d != Viewport.MSAA_DISABLED
		var art = h.l(r.render_settings.NAMES[preset], quality[preset])
		var size = "   %d%%" % roundi(100. * r.render_settings.scale)
		var sky = h.l(r.SKY_LABELS[r.sky_index], skies[r.sky_index])
		var on = h.l("On", "开")
		var off = h.l("Off", "关")
		var fog = h.l(["Clear", "Overcast", "Rain squall"][r.weather], ["晴天", "阴天", "阵雨"][r.weather])
		var ui = h.l("Hidden", "隐藏") if r.photo else (h.l("Minimal", "精简") if h.simple else h.l("Full", "完整"))
		left = [
			["]", h.l("Graphics", "画质") + "    " + art + size, KEY_BRACKETRIGHT],
			["\\", "2× MSAA    " + (on if supersample else off), KEY_BACKSLASH],
			[
				"Shift  ]",
				h.l("Lens effects", "镜头效果") + "    " + (on if r.lens_effects.optics else off),
				KEY_BRACKETRIGHT,
				true
			],
			["[", h.l("Sky", "日光") + "    " + sky, KEY_BRACKETLEFT],
			["Shift  [", h.l("Previous sky", "上一种日光"), KEY_BRACKETLEFT, true],
			["L", h.l("Dusk", "黄昏") + "    " + (on if r.dusk else off), KEY_L],
			["K", h.l("Weather", "天气") + "    " + fog, KEY_K],
			["V", h.l("Wind", "风力") + "    %d%%" % int(100 * r.wind), KEY_V],
			[
				"Shift  \\",
				h.l("Shoreline filter", "远岸抗闪烁") + "    " + (on if r.render_settings.calm else off),
				KEY_BACKSLASH,
				true
			]
		]
		other = [
			["M", h.l("Sound", "声音") + "    " + (off if r.audio.stream_paused else on), KEY_M],
			["Shift  M", h.l("Rider motion", "骑手动态") + "    " + (on if r.follow_motion else off), KEY_M, true],
			["H", h.l("HUD", "界面") + "    " + ui, KEY_H],
			["Shift  H", h.l("Minimal HUD", "精简界面"), KEY_H, true],
			["Shift  C", h.l("Sport camera", "运动视角"), KEY_C, true],
			["O", h.l("Orbit camera", "环绕视角"), KEY_O],
			["U", h.l("Rider gear", "骑手装备"), KEY_U],
			["Shift  P", h.l("Watch   /   Return to drive", "观看短片　/　回车接管"), KEY_P, true]
		]
	for col in 2:
		var data = left if col == 0 else other
		for i in data.size():
			item(h, Vector2(x + 431. * col, y + 122. + 34. * i), data[i])
	var help = h.l(
		"Drag to drive. Up for throttle, left / right to turn. Hold Shift first in the cockpit.",
		"拖动鼠标或触控板驾驶。上推加速，左右转向，松手滑行。第一人称驾驶时先按住 Shift。"
	)
	if r.sail and page == 0:
		help = h.l(
			"Drag to steer and trim. Aim for the triangle. Bear away from the amber arc.",
			"拖动鼠标转向、调帆。三角形标出建议帆角。驶出橙色扇区，让帆重新吃风。"
		)
	elif page == 1:
		help = h.l(
			"Sport prioritises speed. Cinema adds finer reflections and more detailed shadows.",
			"流畅优先帧率。电影档增加倒影分辨率和阴影细节。"
		)
	elif page == 2:
		help = h.l(
			"Push the sticks in to click L3 and R3. Press G to check your layout and button labels.",
			"L3、R3 表示按下左、右摇杆。按 G 或 L3 检查手柄输入并校正按键。"
		)
		if r.gamepad.layout.is_nintendo:
			help = h.l(
				"Move the left stick up or down for fine control. Release the sticks and triggers before resuming.",
				"左摇杆前后轻推可细调。按下左摇杆检测输入。继续前松开摇杆和扳机。"
			)
		if r.gamepad.layout.solo:
			help = h.l(
				"Hold horizontally with SL / SR on top. The four arrows refer to face button positions.",
				"横握手柄，SL 和 SR 朝上。四向箭头代表面键位置，按下摇杆可检测手柄。"
			)
		if r.gamepad.detached:
			help = h.l(
				"Reconnect and press + or Start to resume, or press P to use the keyboard.",
				"重新连接后按 + 或 Start 继续。也可以按 P 使用键盘。"
			)
	h.words(help, x, y + 431., 16, h.chalk, 0, h.regular)
	h.line(Vector2(x, y + 451), Vector2(right, y + 451), h.border)
	button(
		h,
		x,
		y + 495.,
		154.,
		(
			(r.gamepad.layout.label("Start") if r.gamepad.active else "P")
			+ (h.l("    Back", "    返回") if menu else h.l("    Resume", "    继续"))
		),
		KEY_P,
		false,
		true
	)
	if page == 2 and r.club.enabled:
		button(h, x + 172., y + 495., 239., h.l("L3 / G    Controller test", "L3 / G    手柄检测"), KEY_G)
	elif menu:
		button(h, x + 172., y + 495., 239., h.l("N    Career & liveries", "N    生涯与涂装"), KEY_N)
	else:
		button(h, x + 172., y + 495., 239., h.l("Backspace    Last gate", "Backspace    返回航标"), KEY_BACKSPACE)
	if menu:
		button(h, x + 429., y + 495., 226., h.l("Shift  P    Film", "Shift  P    观看短片"), KEY_P, true)
	elif r.club.enabled:
		button(
			h,
			x + 429.,
			y + 495.,
			226.,
			(r.gamepad.layout.position("X") if r.gamepad.active else "Return") + h.l("    Choose mode", "    模式选择"),
			KEY_ENTER
		)
	else:
		button(h, x + 429., y + 495., 194., h.l("Shift  P    Film", "Shift  P    观看短片"), KEY_P, true)
	button(h, right - 112., y + 495., 112., h.l("Q    Quit", "Q    退出"), KEY_Q)
