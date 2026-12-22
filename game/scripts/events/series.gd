extends RefCounted
## Three heats with persistent, difficulty-specific standings. Order is
## frozen at player finish. Competitors still on the water are classified
## by gates reached and distance along the open leg. No invented times.
const REWARD = [9, 6, 4, 2]
const YOU = 3
const TITLES = [
	["City Cup", "城市杯"],
	["Pacific Cup", "太平洋杯"],
	["River Cup", "河湾杯"],
	["Endurance Cup", "耐力杯"],
	["Inlets Cup", "内湾杯"],
	["Bridges Cup", "群桥杯"]
]
const LEGS = [
	["blitz", "sprint", "loop"],
	["quay", "sound", "east"],
	["sprint", "iron", "olympic"],
	["east", "olympic", "classic"],
	["majors", "canada", "bayrun"],
	["flypast", "wrecks", "riverbend"]
]
var cup = 0
var entered = 0
var ticket = ""
var round_no = 0
var live = false
var complete = false
var wins = 0
var points = [0, 0, 0, 0]
var order_ = []
var standings = []
var position = 0
var record = false
var seconds = .0
var result = []


func code(id_, grade):
	return "cup%s-%s" % [id_, grade]


func rules(book, id_):
	var mark = "regatta1"
	for key in LEGS[id_]:
		mark += book.signature(key)
	return mark.sha256_text().substr(0, 24)


func card_valid(book, a, cup_):
	if not a is Dictionary or a.get("rules", "") != rules(book, cup_):
		return false
	if not a.get("scores") is Array or a.scores.size() >= 3:
		return false
	for row in a.scores:
		if not row is Array or row.size() != 4:
			return false
		var seen = 0
		for v in row:
			if not book.valid_num(v) or v < 0 or v >= 4 or float(v) != floorf(v):
				return false
			seen |= (1 << int(v))
		if seen != 15:
			return false
	for label in ["elapsed", "best", "trophies", "champion", "attempts"]:
		if not book.valid_num(a.get(label)) or a[label] < .0 or a[label] > 1.e8:
			return false
	if a.best > 27 or a.champion > 4.:
		return false
	return true


func load_data(book, raw):
	if not raw is Dictionary:
		return
	for id_ in LEGS.size():
		for grade in 3:
			var k = code(id_, grade)
			if card_valid(book, raw.get(k), id_):
				book.data.cups[k] = raw[k]


func read(book, id_, lvl):
	var k = code(id_, lvl)
	if book.data.cups.has(k):
		return book.data.cups[k]
	return {
		"rules": rules(book, id_),
		"scores": [],
		"elapsed": .0,
		"best": 0,
		"trophies": 0,
		"champion": 0,
		"attempts": 0
	}


func current(c):
	var k = code(cup, c.settings[c.SERIES])
	return c.book.data.cups.get(k, {"scores": [], "best": 0, "trophies": 0, "champion": 0})


func next_key(c):
	return LEGS[cup][current(c).scores.size()]


func stop():
	live = false
	complete = false
	standings = []
	order_ = []
	result = []


func begin(c):
	stop()
	live = true
	entered = cup
	ticket = code(cup, c.settings[c.SERIES])
	var prev = read(c.book, entered, c.settings[c.SERIES])
	result = prev.scores.duplicate(true)
	seconds = prev.elapsed
	round_no = result.size() + 1
	record = false
	compute(result)


func compute(rows):
	points = [0, 0, 0, 0]
	wins = 0
	var firsts = [0, 0, 0, 0]
	var tickets = [0, 0, 0, 0]
	for row in rows:
		for i in 4:
			var who = int(row[i])
			points[who] += REWARD[i]
			firsts[who] += int(i == 0)
			tickets[who] = i
	wins = firsts[YOU]
	standings = [0, 1, 2, 3]
	standings.sort_custom(
		func(a, b):
			if points[a] != points[b]:
				return points[a] > points[b]
			if firsts[a] != firsts[b]:
				return firsts[a] > firsts[b]
			if tickets[a] != tickets[b]:
				return tickets[a] < tickets[b]
			return a > b
	)
	position = standings.find(YOU) + 1


func race_order(c):
	var row = []
	for id_ in c.pack.podium:
		row.append(id_)
	row.append(YOU)
	var rest = []
	for b in c.pack.riders:
		if b.time <= 0.:
			rest.append(b)
	rest.sort_custom(
		func(a, b):
			if a.gate != b.gate:
				return a.gate > b.gate
			if a.meter != b.meter:
				return a.meter > b.meter
			return a.id < b.id
	)
	for b in rest:
		row.append(b.id)
	return row


func close(c):
	if not live or complete or result.size() >= round_no:
		return
	order_ = race_order(c)
	result.append(order_.duplicate())
	compute(result)
	complete = round_no == LEGS[entered].size()
	seconds += c.value
	var a = read(c.book, entered, c.level)
	a.scores = [] if complete else result.duplicate(true)
	a.elapsed = .0 if complete else seconds
	if complete:
		record = points[YOU] > a.best
		a.best = maxi(points[YOU], int(a.best))
		a.attempts += 1
		a.trophies += int(position == 1)
		a.champion = mini(position, int(a.champion)) if a.champion > 0 else position
	c.book.data.cups[ticket] = a


func heat_title(h, c, n):
	return c.text(h, c.routes[LEGS[entered][n]].title)


func name_for(h, c, id_):
	return h.l("YOU", "你") if id_ == YOU else c.pack.NAME[id_]
