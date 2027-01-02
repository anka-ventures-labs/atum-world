extends RefCounted
# Two invented games for tests/anka_screens.gd, as unlike as they can be: an errand on a bright beach in French, and a night in the mountains in Vietnamese with large letters. No such place, and
# nobody by these names.

const Look := preload("res://addons/anka_world/interface/look.gd")
const Loc := preload("res://addons/anka_world/interface/loc.gd")
const Keys := preload("res://addons/anka_world/interface/keys.gd")
const Settings := preload("res://addons/anka_world/interface/settings.gd")

const NAMES := {"en": "English", "fr": "Français", "vi": "Tiếng Việt"}
const TABLES := {
	"beach": {
		"en": {"game": "The Ice Cream Errand"},
		"fr": {
			"game": "La Course aux glaces", "line": "Un après-midi au bord de l’eau", "who": "Inès, marchande de glaces",
			"ask": "Le bac part dans une minute et il me manque toujours la caisse de citrons. Tu la portes, ou on laisse filer les clients de l’île ?",
			"a": "Je la porte. Garde-moi une boule à la pistache.", "a.note": "Une course de plus, quatre minutes à pied",
			"b": "Paie le garçon du quai, il court plus vite que moi.", "b.shut": "Il vous faut 4 €, et vous en avez 2",
			"c": "Laisse partir le bac.", "d": "Et si on demandait au passeur d’attendre ?",
			"done": "Course terminée", "done.title": "Douze cornets avant la marée", "done.note": "Inès garde votre nom sur l’ardoise, et le passeur vous salue de loin.",
			"time": "Temps", "money": "Gagné", "melted": "Glaces fondues", "new": "Nouvelle course", "new.title": "Les citrons du dernier bac",
			"act": "Deuxième partie", "act.title": "La grande marée", "act.note": "L’île est coupée du rivage jusqu’au soir, et tout le monde a faim.",
			"paper": "La carte postale d’Inès", "paper.1": "La plage vue de la digue, avec la cabine bleue et le bac.", "paper.2": "Chère amie, cher ami,\n\nLes citrons sont dans la cabine bleue. Ne prenez pas ceux du panier, ils sont pour la tarte de dimanche.\n\nSi la mer monte, passez par la digue.", "sign": "Inès",
			"ticket": "Bac de l’Anse-Claire", "ticket.from": "Départ", "ticket.from.v": "Quai des Mouettes, 15 h 40", "ticket.to": "Arrivée", "ticket.to.v": "L’île aux Genêts", "ticket.price": "Prix", "ticket.price.v": "2,50 €", "ticket.text": "Valable le jour même. Les vélos voyagent sur le pont arrière.",
			"ch1": "Première partie", "ch1.note": "Le matin des cornets", "ch3": "Troisième partie", "ch3.shut": "Terminez d’abord la deuxième partie",
			"slot": "Quai des Mouettes", "slot.note": "Deuxième partie, 15 h 40", "fortune": "Carnet de route",
			"k.walk": "Marcher", "k.look": "Regarder", "k.run": "Courir", "k.use": "Prendre, ouvrir, parler", "k.bell": "Sonner la cloche", "k.map": "Ouvrir le plan", "g.foot": "À pied", "g.more": "Autres",
			"s.all": "Tout", "s.sea": "La mer et le vent", "s.talk": "Les voix", "s.crowd": "Monde sur la plage", "s.crowd.help": "Moins de monde soulage une petite machine.", "few": "Calme", "some": "Vivante", "many": "Bondée"}},
	"mountain": {
		"en": {"game": "Night Pass"},
		"vi": {
			"game": "Đêm trên đèo", "line": "Sương xuống lúc chín giờ", "who": "Ông Sáu, gác trạm khí tượng",
			"ask": "Gió đổi chiều rồi. Cột đo trên đỉnh vừa tắt đèn, mà đoàn xe cuối cùng còn chưa qua khỏi đèo. Cháu định làm gì trước khi sương phủ kín đường?",
			"a": "Cháu lên đỉnh thắp lại đèn ngay bây giờ.", "a.note": "Đường dốc, mất khoảng hai mươi phút",
			"b": "Cháu gọi bộ đàm cho đoàn xe quay lại.", "b.shut": "Bộ đàm đã hết pin từ chiều hôm qua",
			"c": "Ta chờ thêm một lát nữa, biết đâu sương tan.", "d": "Ông đi cùng cháu nhé?",
			"done": "Đã xong nhiệm vụ", "done.title": "Ngọn đèn trên đỉnh lại sáng", "done.note": "Chiếc xe cuối cùng đã qua đèo lúc hai giờ sáng. Dưới thung lũng, có người nháy đèn cảm ơn.",
			"time": "Thời gian", "money": "Pin còn lại", "melted": "Xe qua đèo", "new": "Nhiệm vụ mới", "new.title": "Tìm đường lên trạm",
			"act": "Hồi hai", "act.title": "Sương mù trên đèo", "act.note": "Không ai nhìn thấy quá mười bước chân, và tiếng chuông là thứ duy nhất dẫn đường.",
			"paper": "Trang nhật ký trạm", "paper.1": "Ảnh chụp đỉnh đèo lúc nửa đêm, có ngọn đèn nhỏ ở trạm.", "paper.2": "Ngày mười hai.\n\nKim áp kế tụt nhanh hơn mọi năm. Nếu ai đọc được những dòng này, hãy nhớ kéo chuông ba hồi trước khi xuống núi.\n\nDầu đèn để dưới gầm cầu thang.", "sign": "Ông Sáu",
			"ticket": "Phiếu qua đèo", "ticket.from": "Trạm dưới", "ticket.from.v": "Bến Đá Trắng, 20 giờ 15", "ticket.to": "Trạm trên", "ticket.to.v": "Đỉnh Mây Ngủ", "ticket.price": "Lệ phí", "ticket.price.v": "15.000 đ", "ticket.text": "Chỉ có giá trị trong đêm. Xe phải bật đèn sương mù.",
			"ch1": "Hồi một", "ch1.note": "Chuyến xe muộn", "ch3": "Hồi ba", "ch3.shut": "Hãy chơi xong hồi hai trước đã",
			"slot": "Trạm khí tượng", "slot.note": "Hồi hai, 21 giờ 40", "fortune": "Sổ tay",
			"k.walk": "Đi", "k.look": "Nhìn", "k.run": "Chạy", "k.use": "Nhặt, mở, nói chuyện", "k.bell": "Kéo chuông", "k.map": "Mở bản đồ", "g.foot": "Đi bộ", "g.more": "Khác",
			"s.all": "Tất cả", "s.sea": "Gió và sương", "s.talk": "Giọng nói", "s.crowd": "Độ dày của sương", "s.crowd.help": "Sương mỏng hơn thì máy yếu chạy nhẹ hơn.", "few": "Mỏng", "some": "Vừa", "many": "Dày"}}}
# What the screens hold that a game fills from its own data: a counter with many wares, what one got, a phone, a pass, a list of accounts, and somebody to dress.
const MORE := {
	"beach": {
		"order": "Un cornet pour le monsieur au chapeau de paille, et vite, la glace n’attend pas.", "o1": "Pistache", "o2": "Citron de l’île", "o3": "Fraise", "o4": "Caramel au beurre salé", "o5": "Chocolat noir et fleur de sel", "o6": "Vanille",
		"o.leave": "Laisser le comptoir", "got.coin": "+ {n} €", "got.paper": "Le plan des marées",
		"chat": "Le téléphone d’Inès", "chat.about": "Oublié sur le comptoir, encore allumé", "chat.thought": "Le passeur savait donc pour les citrons. Il faudra lui en parler.",
		"me": "Inès", "other": "Passeur", "c1": "Tu as vu la caisse sur mon pont ?", "c2": "Oui, elle est à moi. Garde-la au frais.", "c3": "Trop tard, les mouettes l’ont trouvée avant nous. Il reste onze citrons et beaucoup de plumes.", "c4": "Onze, ça suffira.", "c5": "Départ avancé à 15 h 20, la mer monte.",
		"form": "Déclaration de perte", "form.stamp": "Reçu", "f1": "Objet", "f1.v": "Une caisse de citrons, bois clair", "f2": "Lieu", "f2.v": "Cabine bleue, sous la digue", "f3": "Valeur", "f3.v": "18 €", "form.sign": "Le garde de la plage",
		"bill": "Compte de la journée", "b.a": "Poste", "b.b": "Montant", "b.c": "Où l’argent est vraiment allé", "b1": "Lait et crème", "b1.v": "24,00 €", "b1.w": "À la laiterie, comme toujours", "b2": "Location du parasol", "b2.v": "1 250,00 €", "b2.w": "Dans le bateau du passeur", "b3": "Cornets", "b3.v": "9,60 €", "b3.w": "Mangés par les mouettes",
		"pass": "Laissez-passer", "pass.role": "Porteuse de citrons", "pass.no": "N° 0417",
		"hero": "Votre porteuse", "hero.name": "Son nom", "hero.taken": "Inès porte déjà ce nom. Choisissez-en un autre.", "coat": "Sa tenue", "coat.1": "Marinière", "coat.2": "Ciré jaune", "coat.3": "Robe d’été", "coat.3.shut": "Après la grande marée", "hat": "Coiffure", "hat.1": "Courte", "hat.2": "Tresse", "start": "Commencer la journée",
		"train": "S’entraîner", "t1": "Porter trois cornets", "t1.note": "Sans rien renverser, sur la digue", "t2": "Courir sur le sable", "t2.note": "La vague revient toutes les sept secondes", "t3": "Ramer contre le courant", "t3.shut": "Terminez d’abord la première partie",
		"over": "Un après-midi à l’Anse-Claire", "under": "Une petite histoire de citrons, de mouettes et de marée", "first": "Ada"},
	"mountain": {
		"order": "Đài gọi về trạm: gửi lên ca đêm món nào trước khi đường đóng?", "o1": "Dầu đèn", "o2": "Chăn len dày", "o3": "Pin bộ đàm loại lớn", "o4": "Trà gừng", "o5": "Dây thừng ba mươi mét và móc sắt", "o6": "Bản đồ đèo", "o7": "Kim áp kế dự phòng", "o8": "Còi báo sương", "o9": "Ủng cao su", "o10": "Thuốc nhỏ mắt",
		"o.leave": "Rời máy bộ đàm", "got.coin": "+ {n} viên pin", "got.paper": "Sơ đồ đường dây điện của trạm",
		"chat": "Bộ đàm của trạm", "chat.about": "Ghi lại từ cuộn băng đêm mười hai", "chat.thought": "Vậy là có người đã tắt đèn từ trước khi sương xuống.",
		"me": "Trạm trên", "other": "Đoàn xe", "c1": "Trạm nghe rõ không? Sương dày quá.", "c2": "Nghe rõ. Dừng ở khúc cua thứ ba.", "c3": "Không thấy khúc cua nào cả, chỉ thấy một ngọn đèn đang đi về phía vực. Ai cầm đèn vậy?", "c4": "Trạm không cử ai xuống.", "c5": "Nó vừa tắt rồi.",
		"form": "Phiếu bàn giao ca", "form.stamp": "Đã kiểm tra", "f1": "Người trực", "f1.v": "Ông Sáu và một người không ghi tên", "f2": "Áp suất", "f2.v": "842 hPa, tụt nhanh từ nửa đêm", "f3": "Đèn đỉnh", "f3.v": "Tắt lúc 21 giờ 05", "form.sign": "Ký nháy, không đọc được",
		"bill": "Sổ kho của trạm", "b.a": "Vật dụng", "b.b": "Số lượng", "b.c": "Người mang đi thật sự", "b1": "Dầu đèn", "b1.v": "12 lít", "b1.w": "Ca trực trước", "b2": "Pin bộ đàm", "b2.v": "48 viên", "b2.w": "Không ai ký nhận", "b3": "Chăn len", "b3.v": "6 cái", "b3.w": "Đoàn xe cuối cùng",
		"pass": "Thẻ ra vào trạm", "pass.role": "Người gác đèn tạm thời", "pass.no": "Số 0093",
		"hero": "Người gác đèn", "hero.name": "Tên", "hero.taken": "Trạm đã có người tên này. Hãy chọn tên khác.", "coat": "Quần áo", "coat.1": "Áo mưa dài", "coat.2": "Áo len cổ cao", "coat.3": "Đồng phục trạm khí tượng", "coat.3.shut": "Có sau hồi hai", "hat": "Mái tóc", "hat.1": "Ngắn", "hat.2": "Buộc cao", "start": "Bắt đầu ca trực",
		"train": "Tập trước ca trực", "t1": "Kéo chuông đúng nhịp", "t1.note": "Ba hồi, mỗi hồi cách nhau năm giây", "t2": "Đi trong sương", "t2.note": "Chỉ nghe tiếng chuông để tìm đường", "t3": "Leo cột đo gió", "t3.shut": "Hãy chơi xong hồi một trước đã",
		"over": "Trạm khí tượng Đỉnh Mây Ngủ", "under": "Một đêm, một ngọn đèn và con đường không ai nhìn thấy", "first": "Hạnh"}}
# What each of them makes of look.gd. What is not here is as it was.
const COLOURS := {
	"beach": {"ink": Color("1d2b3a"), "quiet": Color("56687a"), "plate": Color("fffaf0f5"), "edge": Color("1d2b3a26"), "accent": Color("ff7a59"), "danger": Color("c33a2c"), "shade": Color("0f2a3a80"), "paper": Color("fffdf6"), "paper_ink": Color("24405c"), "corner": 20.0},
	"mountain": {"ink": Color("eef1ea"), "quiet": Color("a9b7b4"), "plate": Color("101a1ee6"), "edge": Color("ffffff1f"), "accent": Color("f2b65a"), "danger": Color("ff8a7a"), "shade": Color("02060899"), "paper": Color("e9dfc8"), "paper_ink": Color("33291c"), "corner": 6.0}}
const SCALE := {"beach": 1.0, "mountain": 1.5}
const LANGUAGE := {"beach": "fr", "mountain": "vi"}

var name := ""
var loc
var keys
var settings


func _init(which: String, work := "") -> void:
	name = which
	for key in COLOURS[which]: _colour(key, COLOURS[which][key])
	Look.set_type(Look.LOGO if which == "beach" else preload("res://addons/anka_world/interface/fonts/barlow/barlow-latin-700-normal.res"), Look.PLAIN)
	Look.text_scale = SCALE[which]
	Look.calm = false
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/anka_screens_words.json"))
	var own: String = LANGUAGE[which]
	loc = Loc.new({"languages": ["en", own], "language": own, "tables": {"en": TABLES[which].en, own: TABLES[which][own].merged(words[own]).merged(MORE[which])}, "variables": ["n"], "name_pattern": "\\A[\\p{L}\\p{M} '-]{1,24}\\z"})
	keys = Keys.new([
		{"id": "walk", "keys": [KEY_W, KEY_A, KEY_S, KEY_D], "stick": "left", "says": "k.walk", "group": "g.foot", "in": ["foot"]},
		{"id": "look", "keys": [], "stick": "right", "says": "k.look", "group": "g.foot", "in": ["foot"], "locked": true},
		{"id": "run", "keys": [KEY_SHIFT], "pad": [JOY_BUTTON_LEFT_STICK], "says": "k.run", "group": "g.foot", "in": ["foot"]},
		{"id": "use", "keys": [KEY_E], "mouse": [MOUSE_BUTTON_LEFT], "pad": [JOY_BUTTON_X], "says": "k.use", "group": "g.foot", "in": ["foot"]},
		{"id": "bell", "keys": [KEY_B], "pad": [JOY_BUTTON_Y], "says": "k.bell", "group": "g.foot", "in": ["foot"]},
		{"id": "map", "keys": [KEY_M], "pad": [JOY_BUTTON_BACK], "says": "k.map", "group": "g.more"}])
	settings = Settings.new(Settings.standard({"loc": loc, "names": NAMES, "buses": {"Master": "s.all", "Sea": "s.sea", "Talk": "s.talk"}}) + [
		{"id": "crowd", "page": "picture", "kind": "pick", "of": [0, 1, 2], "names": ["few", "some", "many"], "value": 1, "says": "s.crowd", "help": "s.crowd.help"},
		{"id": "odd_screen", "page": "picture", "kind": "switch", "value": false, "risky": true, "says": "ui.set.fullscreen"}], keys)
	if work: DirAccess.make_dir_recursive_absolute(work)


static func _colour(key: String, to) -> void:
	match key:
		"ink": Look.ink = to
		"quiet": Look.quiet = to
		"plate": Look.plate = to
		"edge": Look.edge = to
		"accent": Look.accent = to
		"danger": Look.danger = to
		"shade": Look.shade = to
		"paper": Look.paper = to
		"paper_ink": Look.paper_ink = to
		"corner": Look.corner = to


func question(seconds := 0.0) -> Dictionary:
	var out := {"over": "who", "ask": "ask", "options": [{"id": "a", "text": "a", "note": "a.note"}, {"id": "b", "text": "b", "shut": "b.shut"}, {"id": "c", "text": "c"}, {"id": "d", "text": "d"}]}
	if seconds > 0.0: out.merge({"seconds": seconds, "otherwise": "c"})
	return out


func card(kind := "done") -> Dictionary:
	match kind:
		"new": return {"kicker": "new", "title": "new.title", "short": true}
		"act": return {"kicker": "act", "title": "act.title", "note": "act.note", "grand": true}
	return {"kicker": "done", "title": "done.title", "note": "done.note", "accent": Color("2fa37c"), "rows": [["time", "4:10"], ["money", "12 €" if name == "beach" else "35%"], ["melted", "1"]]}


# One to four answers was all that anybody had tried. This has six or ten, a row that is none of them, and nobody answers when time is over.
func order(seconds := 0.0) -> Dictionary:
	var out := {"over": "who", "ask": "order", "way_out": "o.leave", "options": []}
	for i in 6 if name == "beach" else 10: out.options.append({"id": "o%d" % (i + 1), "text": "o%d" % (i + 1)})
	if seconds > 0.0: out.merge({"seconds": seconds, "otherwise": ""})
	return out


# A full card that goes by itself, with what one got and a picture, and the act that follows it.
func prize(photo: Texture2D) -> Dictionary:
	return card().merged({"passes": true, "picture": photo, "gains": [{"icon": "coin", "says": "got.coin", "vars": {"n": 12}}, {"icon": "text", "says": "got.paper"}], "then": card("act")})


# What is written from data while the game runs.
func sheets(photo: Texture2D) -> Dictionary:
	var accent := Color("c2452f") if name == "beach" else Color("2f6b57")
	return {"id": "sheets", "title": "chat", "about": "chat.about", "thought": "chat.thought", "pages": [
		{"chat": [{"who": "other", "when": "14:52", "text": "c1"}, {"who": "me", "when": "14:53", "text": "c2", "own": true}, {"who": "other", "text": "c3"}, {"who": "other", "text": "c5", "mark": true}, {"who": "me", "text": "c4", "own": true}]},
		{"heading": "form", "stamp": "form.stamp", "accent": accent, "bar": true, "fields": [{"label": "f1", "value": "f1.v"}, {"label": "f2", "value": "f2.v"}, {"label": "f3", "value": "f3.v", "mark": true}], "sign": "form.sign"},
		{"heading": "bill", "accent": accent, "wide": 760, "table": {"columns": ["b.a", "b.b", "b.c"], "right": [1], "rows": [["b1", "b1.v", "b1.w"], {"cells": ["b2", "b2.v", "b2.w"], "mark": true}, ["b3", "b3.v", "b3.w"]]}},
		{"hole": true, "heading": "pass", "accent": accent, "edge": accent, "badge": {"picture": photo, "name": "first", "role": "pass.role", "number": "pass.no"}},
		{"heading": "paper", "image": photo, "image_says": "paper.1", "ruled": true, "text": "paper.2", "sign": "sign"}]}


# A page to make somebody, one to practise, and a title that the game composes.
func own_pages(figure, photo: Texture2D) -> Dictionary:
	var taken: String = "Inès" if name == "beach" else "Sáu"
	return {
		"title": {"rows": ["continue", "new", {"id": "train", "says": "train"}, "settings", "quit"], "compose": {"side": "right", "stand": "bottom", "size": 76, "over": "over", "note": "under", "plates": true, "ground": 0.7} if name == "beach" else
			{"side": "middle", "stand": "middle", "size": 64, "note": "under", "ground": 0.5, "shade": 0.3}},
		"new": {"says": "hero", "figure": figure, "figure_says": "first", "turns": true, "rows": [
			{"id": "name", "write": true, "says": "hero.name", "value": "Ada" if name == "beach" else "Hạnh", "most": 12, "check": func(said: String) -> String: return "hero.taken" if said == taken else "", "offers": ["Ada", "Billie", "Noor"] if name == "beach" else ["Hạnh", "Quỳnh", "Bảo"]},
			{"id": "coat", "says": "coat", "value": "one", "pick": [{"id": "one", "says": "coat.1", "colours": [Color("f4f6fa"), Color("27457c")]}, {"id": "two", "says": "coat.2", "colours": [Color("f2c230")]}, {"id": "three", "says": "coat.3", "colours": [Color("e06a8c"), Color("ffe1a8")], "shut": "coat.3.shut"}]},
			{"id": "hat", "says": "hat", "value": "a", "pick": [{"id": "a", "says": "hat.1", "picture": photo}, {"id": "b", "says": "hat.2", "picture": photo}]},
			{"id": "start", "says": "start", "main": true, "needs": ["name"]}]},
		"train": {"says": "train", "rows": [{"id": "t1", "says": "t1", "note": "t1.note", "icon": "star"}, {"id": "t2", "says": "t2", "note": "t2.note", "icon": "fist" if Look.icons.has("fist") else "wheel"}, {"id": "t3", "says": "t3", "icon": "water", "shut": "t3.shut"}]}}


func paper(photo: Texture2D) -> Dictionary:
	return {"id": "post", "title": "paper", "pages": [{"picture": photo, "text": "paper.1"}, {"text": "paper.2", "sign": "sign"},
		{"heading": "ticket", "rows": [["ticket.from", "ticket.from.v"], ["ticket.to", "ticket.to.v"], ["ticket.price", "ticket.price.v"]], "text": "ticket.text"}]}


func pages(keep, photo: Texture2D, settings_screen) -> Dictionary:
	var tells := func(_data) -> Dictionary: return {"says": "slot", "note": "slot.note", "picture": photo}
	return {
		"title": {"rows": ["continue", "new", "chapters", "settings", "credits", "quit"]},
		"pause": {"rows": ["resume", "save", "load", "settings", {"id": "to_title", "loses": true}]},
		"chapters": {"rows": [{"id": "ch1", "says": "ch1", "note": "ch1.note", "picture": photo}, {"id": "ch2", "says": "act", "note": "act.title", "picture": photo}, {"id": "ch3", "says": "ch3", "shut": "ch3.shut", "picture": photo}]},
		"load": {"slots": ["auto", "1", "2", "3"], "keep": keep, "tells": tells},
		"save": {"slots": ["auto", "1", "2", "3"], "keep": keep, "tells": tells, "writes": true, "own": ["auto"]},
		"settings": {"screen": settings_screen},
		"credits": {"parts": [{"head": "s.sea", "rows": [["Shore waltz", "A. Nobody", "CC BY 4.0"], ["Bell at night", "B. Nobody", "CC0"]]}, {"head": "s.talk", "rows": [["C. Nobody"], ["D. Nobody"]], "text": "done.note"}]}}
