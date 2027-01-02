extends RefCounted
# Two invented games for tests/anka_journal.gd: a rainy harbour on foot with a handful of things in French, and a race through a desert with three hundred of each in Vietnamese and large
# letters. No such place, and nobody by these names. Whatever the player must not know yet has the word SECRET in it.

const Look := preload("res://addons/anka_world/interface/look.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")
const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Line := preload("res://addons/anka_world/journey/line.gd")
const Journal := preload("res://addons/anka_world/interface/journal.gd")
const Others := preload("res://tests/anka_screens_games.gd")

const LANGUAGE := {"harbour": "fr", "desert": "vi"}
const SCALE := {"harbour": 1.0, "desert": 1.5}
const MANY := 300
const COLOURS := {
	"harbour": {"ink": Color("e9f0f2"), "quiet": Color("a3b6bd"), "plate": Color("14242dee"), "edge": Color("ffffff1c"), "accent": Color("6fd0c0"), "danger": Color("ff9a86"), "shade": Color("050c1299"), "paper": Color("ece6d6"), "paper_ink": Color("26323a"), "corner": 10.0},
	"desert": {"ink": Color("33241a"), "quiet": Color("77604f"), "plate": Color("fbf1e0f4"), "edge": Color("33241a26"), "accent": Color("d9572b"), "danger": Color("b02a1c"), "shade": Color("3a200f80"), "paper": Color("fffaf0"), "paper_ink": Color("3d2a1c"), "corner": 18.0}}
const TABLES := {
	"harbour": {"en": {"lamp": "The lamp on the mole"}, "fr": {
		"lamp": "La lanterne du môle", "lamp.note": "Sans elle, aucun bateau ne rentre par ce temps.", "lamp.oil": "Trouver de l’huile chez le gréeur", "lamp.stairs": "Monter les cent douze marches avant la nuit",
		"lamp.light": "Rallumer la lanterne", "lamp.boat": "SECRET prendre la barque du rival",
		"crate": "Une caisse sans destinataire", "crate.note": "Elle attend sous la bâche depuis trois marées, et personne ne veut signer.", "crate.ask": "Demander au bureau du port à qui elle appartient",
		"crate.open": "Ouvrir la caisse derrière la conserverie, à l’abri des regards", "crate.help": "{use} près du couvercle. Le gardien fait sa ronde toutes les dix minutes.", "crate.truth": "SECRET ce que la caisse contient",
		"ferry": "SECRET le dernier ferry", "ferry.go": "SECRET monter à bord",
		"card.kicker": "Mission terminée", "card.note": "Trois bateaux sont rentrés cette nuit.", "time": "Temps",
		"maud": "Maud Kervellanec-Desrosiers", "maud.note": "Gardienne du phare à la retraite", "maud.stands": "Elle vous fait confiance", "maud.1": "Elle a tenu la lanterne pendant trente et un ans.", "maud.2": "Elle ne descend plus au port depuis la tempête.", "maud.3": "SECRET son frère est le contrebandier",
		"yann": "Yann", "yann.note": "Gréeur, quai des Brumes", "yann.1": "Vend l’huile au litre, et les nouvelles au prix fort.",
		"bill": "Connaissement mouillé", "bill.note": "Sous la bâche, quai des Brumes", "bill.1": "Une caisse, bois, soixante kilos.\n\nExpéditeur illisible. À remettre en main propre, et seulement par temps de pluie, à la personne qui demandera l’heure deux fois. Ne rien écrire dans le registre du port, ne rien dire à la conserverie, et surtout ne pas laisser la caisse au sec.", "bill.2": "Signé d’une seule lettre.", "photo": "Photo du môle", "photo.1": "Le môle un jour sans pluie.",
		"wet": "Pavés mouillés", "wet.text": "Marchez près des murs, les pavés y sont secs. Courir sur les pavés mouillés finit presque toujours dans l’eau.", "talk": "Parler", "talk.text": "Tenez {use} pour laisser quelqu’un finir sa phrase.",
		"quay": "Quai des Brumes", "mole": "Le môle", "cannery": "Conserverie Trégastel et fils", "credit": "Plan dessiné pour ce test",
		"knots": "Nœuds", "rope": "Manœuvres", "k.bow": "Nœud de chaise", "k.bow.how": "Une boucle, un passage, un tour derrière, et retour. Il tient sans jamais se bloquer.", "k.bow.say": "Yann le fait les yeux fermés.",
		"k.hitch": "Deux demi-clés", "k.hitch.how": "Pour amarrer vite quand la barque tire déjà.", "k.throw": "Lancer la touline", "k.throw.how": "Tournez, comptez trois, lâchez au plus haut.", "k.later": "Yann ne vous l’a pas encore montré", "k.left": "Gauche", "k.hold": "Tenir"}},
	"desert": {"en": {"race": "Race"}, "vi": {
		"note": "Từ giếng cạn tới cồn cát đỏ, bốn mươi hai cây số không bóng cây.", "start": "Vượt qua cổng xuất phát trước khi mặt trời lên khỏi cồn", "water": "Nhặt bình nước dự phòng ở trạm tiếp tế", "finish": "Cán đích trước đoàn xe của đội Đại Bàng", "help": "Giữ {use} để nhả bớt hơi lốp khi chạy trên cát mềm.",
		"secret": "SECRET chặng sau", "rival.note": "Tay đua, đội Gió Lào", "rival.stands": "Đang dè chừng bạn", "rival.1": "Luôn vượt ở phía trong khúc cua, và luôn phanh quá muộn.", "rival.2": "SECRET gian lận nhiên liệu",
		"slip.1": "Thời gian chính thức đã được ban tổ chức xác nhận và đóng dấu.", "lesson.text": "Nhìn bóng của cồn cát trước khi lên đỉnh: bóng dài nghĩa là bên kia dốc đứng.", "credit": "Bản đồ vẽ riêng cho bài kiểm tra này", "g.sand": "Trên cát mềm và cồn cao", "g.rock": "Trên đá", "m.text": "Giảm ga trước đỉnh cồn, giữ thẳng tay lái rồi mới tăng ga lại khi bánh trước chạm cát.", "m.shut": "Học ở chặng sau"}}}

var name := ""
var loc
var keys
var line
var people = []
var papers = []
var lessons = []
var moves = []
var map := {}
var world := {}


func _init(which: String, photo: Texture2D = null) -> void:
	name = which
	for key in COLOURS[which]: Others._colour(key, COLOURS[which][key])
	Look.set_type(Look.TITLE, Look.PLAIN)
	Look.text_scale = SCALE[which]
	Look.calm = false
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/anka_screens_words.json"))
	var own: String = LANGUAGE[which]
	loc = Loc.new({"languages": ["en", own], "language": own, "tables": {"en": TABLES[which].en, own: TABLES[which][own].merged(words[own])}})
	keys = Keys.new([
		{"id": "use", "keys": [KEY_E], "pad": [JOY_BUTTON_X], "says": "Use", "in": ["foot"]},
		{"id": "book", "keys": [KEY_J], "pad": [JOY_BUTTON_BACK], "says": "Journal", "in": ["foot"]}])
	if which == "harbour": _harbour(photo)
	else: _desert(photo)
	# Not through this object, which holds the line: the two would never go.
	var there := world
	line.ask = func(asked: PackedStringArray) -> bool: return there.has(" ".join(asked))


func journal() -> Journal:
	var out := Journal.new()
	out.loc = loc
	out.keys = keys
	out.line = line
	out.people = people
	out.papers = papers
	out.lessons = lessons
	out.moves = moves
	out.map = map
	out.closes = "book"
	return out


# What happens in the world, and the line that looks at it.
func happens(what: String) -> void:
	world[what] = true
	line.tick(0.1)
	while line.blocked(): line.finish(line.presentation().token)
	line.tick(0.1)


func _harbour(photo: Texture2D) -> void:
	line = Line.new({"stops": [
		{"id": "lamp", "name": "lamp", "note": "lamp.note", "steps": [
			{"id": "oil", "text": "lamp.oil", "done": ["oil"]}, {"id": "stairs", "text": "lamp.stairs", "done": ["stairs"], "lost": ["night"], "else": ["fact late"]},
			{"id": "light", "text": "lamp.light", "done": ["light"]}, {"id": "boat", "text": "lamp.boat", "requires": ["fact rival"], "done": ["boat"]}],
			"beats": [{"at": "end", "kind": "card", "id": "lit", "data": {"kicker": "card.kicker", "title": "lamp", "note": "card.note", "rows": [["time", "1:12"]]}}]},
		{"id": "crate", "name": "crate", "note": "crate.note", "steps": [
			{"id": "ask", "text": "crate.ask", "done": ["asked"]}, {"id": "open", "text": "crate.open", "help": "crate.help", "done": ["opened"]}, {"id": "truth", "text": "crate.truth", "done": ["truth"]}],
			"beats": [{"after": "ask", "kind": "paper", "id": "bill", "data": {"title": "bill", "note": "bill.note", "pages": [{"text": "bill.1", "sign": "bill.2"}]}},
				{"at": "end", "kind": "paper", "id": "never", "data": {"title": "ferry", "pages": [{"text": "ferry"}]}}]},
		{"id": "ferry", "name": "ferry", "steps": [{"id": "go", "text": "ferry.go", "done": ["aboard"]}]}],
		"lessons": [{"id": "wet", "title": "wet", "text": "wet.text"}, {"id": "talk", "title": "talk", "text": "talk.text", "action": "use"}, {"id": "swim", "title": "SECRET", "text": "SECRET"}]})
	people = [{"id": "maud", "name": "maud", "note": "maud.note", "picture": photo, "stands": "maud.stands", "knows": ["maud.1", "maud.2", {"text": "maud.3", "when": ["fact brother"]}]},
		{"id": "yann", "name": "yann", "note": "yann.note", "knows": ["yann.1"]}, {"id": "nobody", "name": "SECRET", "when": ["done ferry"]}]
	var of = line
	papers = func() -> Array: return Journal.found(of) + ([{"id": "photo", "title": "photo", "pages": [{"picture": photo, "text": "photo.1"}]}] if photo else [])
	lessons = func() -> Array: return Journal.learnt(of)
	line.known_lessons = {"wet": true, "talk": true}
	# As a game has them that keeps its lists itself: all there are, and which are known.
	var all := [{"id": "bow", "nom": "k.bow", "how": "k.bow.how", "note": "k.bow.say", "of": "knots", "actions": ["k.left", "k.left", "use"], "picture": photo}, {"id": "throw", "nom": "k.throw", "how": "k.throw.how", "of": "rope", "actions": ["k.hold", "use"]}, {"id": "hitch", "nom": "k.hitch", "how": "k.hitch.how", "of": "knots", "actions": ["use", "use"]}]
	moves = func() -> Array: return Journal.taken(all, {"bow": true, "throw": false, "hitch": true}, {"title": "nom", "text": "how", "group": "of"}, "k.later")
	var roads := []
	for i in 7: roads.append([7.0, PackedVector2Array([Vector2(-260, i * 70 - 200), Vector2(180, i * 60 - 190)])])
	for i in 6: roads.append([5.0, PackedVector2Array([Vector2(i * 80 - 240, -220), Vector2(i * 66 - 210, 240)])])
	var blocks := []
	for i in 60: blocks.append(PackedVector2Array([Vector2(0, 0), Vector2(34, 2), Vector2(33, 24), Vector2(1, 22)]) * Transform2D(0, -Vector2(i % 10 * 42 - 245, int(i / 10.0) * 62 - 180)))
	map = {"ground": {"roads": roads, "blocks": blocks, "water": [PackedVector2Array([Vector2(200, -900), Vector2(900, -900), Vector2(900, 900), Vector2(150, 900), Vector2(230, 200)])]}, "credit": "credit", "zoom": 0.8,
		"at": func() -> Dictionary: return {"at": Vector2(20, 30), "yaw": 0.9},
		"pins": [{"id": "crate", "at": Vector2(150, -60), "letter": "A", "says": "quay", "colour": Color("b5542c")}, {"id": "mole", "at": Vector2(240, 190), "letter": "B", "says": "mole"}, {"id": "cannery", "at": Vector2(-180, 90), "letter": "C", "says": "cannery", "colour": Color("3d6b35")},
			{"id": "hide", "at": Vector2(0, 0), "letter": "X", "says": "SECRET", "when": ["done ferry"]}]}


func _desert(photo: Texture2D) -> void:
	var stops := []
	for i in MANY + 1: stops.append({"id": "s%d" % i, "name": "Chặng %d: %s" % [i + 1, ["Cồn Đỏ", "Giếng Cạn và con đường muối phủ trắng", "Hẻm Gió", "Đồng Bằng Những Hòn Đá Biết Đi"][i % 4]], "note": "note", "steps": [
		{"id": "start", "text": "start", "done": ["start %d" % i]}, {"id": "water", "text": "water", "done": ["water %d" % i], "lost": ["dry %d" % i]}, {"id": "finish", "text": "finish", "help": "help", "done": ["finish %d" % i]}, {"id": "after", "text": "secret", "requires": ["fact detour%d" % i], "done": ["after %d" % i]}]})
	stops.append({"id": "end", "name": "SECRET", "steps": [{"id": "x", "text": "SECRET", "done": ["x"]}]})
	line = Line.new({"stops": stops})
	var first := ["Nguyễn", "Trần", "Đặng", "Võ", "Huỳnh", "Lý"]
	var last := ["Khánh", "Ánh Tuyết", "Đình Phùng", "Quỳnh Trang Thiên Kim", "Ổn", "Vỹ"]
	people = range(MANY).map(func(i): return {"id": "r%d" % i, "name": "%s %s" % [first[i % 6], last[int(i / 6.0) % 6]], "note": "rival.note", "stands": "rival.stands", "picture": (func(): return photo) if i % 3 == 0 and photo else null, "knows": ["rival.1", {"text": "rival.2", "when": ["fact cheat"]}]})
	papers = range(MANY).map(func(i): return {"id": "p%d" % i, "title": "Phiếu giờ chặng %d" % (i + 1), "pages": [{"heading": "Chặng %d" % (i + 1), "rows": [["Giờ", "%d:%02d" % [i / 60, i % 60]]], "text": "slip.1"}]})
	lessons = range(MANY).map(func(i): return {"id": "l%d" % i, "title": "Bài %d" % (i + 1), "text": "lesson.text", "action": "use"})
	moves = range(MANY).map(func(i): return {"id": "m%d" % i, "title": "Kỹ thuật %d" % (i + 1), "text": "m.text", "group": "g.sand" if i % 2 else "g.rock", "actions": ["use", "Giữ thẳng tay lái"], "shut": "m.shut" if i > 200 else ""})
	var way := PackedVector2Array()
	for i in 200: way.append(Vector2(sin(i * 0.11) * 900, -i * 60.0))
	map = {"ground": {"route": way}, "credit": "credit", "zoom": 0.08, "at": func() -> Dictionary: return {"at": way[40], "yaw": -0.4, "along": 40.0},
		"pins": range(40).map(func(i): return {"id": "s%d" % i, "at": way[i * 5], "letter": str(i + 1), "says": "Chặng %d" % (i + 1)})}


# The race up to its last day: three hundred stages over, every seventh of them without water.
func played() -> void:
	for i in MANY:
		for what in ["start", "dry" if i % 7 == 3 else "water", "finish"]: world["%s %d" % [what, i]] = true
	# Each stop needs its turn.
	while line.done_stop_count() < MANY: line.tick(0.1)
	line.tick(0.1)
