extends SceneTree
## One camera making a survey, another making portraits. Use a test folder.
const Prints := preload("../addons/anka_world/interface/prints.gd")
const Keep := preload("../addons/anka_world/interface/keep.gd")

var ok := true


func check(good: bool, why: String) -> void:
	if good: return
	push_error("PRINTS: " + why)
	ok = false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var folder := args[0].path_join("prints-%d" % Time.get_ticks_usec())
	var name := folder.path_join("survey")
	var survey := Prints.new(name, 3)
	check(survey.pages.is_empty(), "no images in an old save")
	var picture := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
	picture.fill(Color.BLUE)
	check(survey.add(picture, {"title": "East Gate", "stamp": "east", "caption": "Open"}), "first marker")
	check(not survey.add(picture, {"stamp": "east"}) and survey.pages.size() == 1, "one per marker")
	check(picture.get_size() == Vector2i(1920, 1080), "the source remains intact")
	check(not survey.add(null, {}), "no picture")
	picture = Image.create(48, 24, false, Image.FORMAT_RGB8)
	for mark in ["A", "B", "C"]:
		picture.fill(Color.RED if mark == "C" else Color.GREEN)
		check(survey.add(picture, {"title": mark}), mark)
	var resumed := Prints.new(name, 3)
	check(resumed.pages.size() == 3 and resumed.pages[0].caption == "Open" and resumed.pages[1].title == "B" and resumed.pages[2].title == "C", "evict the oldest loose print")
	check(resumed.has("east") and not resumed.has(""), "stamp index")
	check(resumed.image(0).get_size() == Vector2i(960, 540) and resumed.image(0).get_pixel(5, 5).b > 0.95, "fit inside a landscape print")
	check(resumed.image(2).get_pixel(5, 5).r > 0.95 and resumed.image(2).get_width() == 48, "keep small pictures small")
	check(not resumed.pages[0].has("jpg") and resumed.image(-1) == null and resumed.image(3) == null, "only one page to decode")
	var portrait := Prints.new(folder.path_join("portraits"), 1)
	check(portrait.pages.is_empty(), "two saves are separate")
	picture = Image.create(810, 1440, false, Image.FORMAT_RGB8)
	picture.fill(Color.PURPLE)
	check(portrait.add(picture, {"stamp": "iris", "title": "Iris"}), "one portrait")
	check(portrait.image(0).get_size() == Vector2i(304, 540), "same proportions in portrait")
	check(not portrait.add(picture, {"title": "Aster"}), "protect the final marked picture")
	check(Keep.new(name + ".prints", 2).write("2", {"title": "Future"}), "simulate a newer save")
	var unreadable := Prints.new(name, 3)
	check(unreadable.pages.size() == 2 and unreadable.add(picture, {}), "other slots can still be used")
	check(Keep.new(name + ".prints", 2).read("2").title == "Future", "leave a newer slot alone")
	var torn := FileAccess.open(name + ".prints.1", FileAccess.WRITE)
	torn.store_8(0)
	torn.close()
	check(unreadable.image(1) == null and resumed.image(2) != null, "a damaged page cannot switch pictures while the album is open")
	var recovered := Prints.new(name, 3)
	check(recovered.pages.size() == 2 and recovered.has("east"), "a damaged picture cannot block the rest of a trip")
	# High detail should exceed the initial budget even at screen size.
	var noise := PackedByteArray()
	noise.resize(960 * 540 * 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	for i in noise.size() / 4: noise.encode_u32(i * 4, rng.randi())
	var scene := Image.create_from_data(960, 540, false, Image.FORMAT_RGB8, noise)
	var detail := folder.path_join("detail")
	var full := Prints.new(detail)
	check(scene.save_jpg_to_buffer(0.82).size() > Prints.BYTES, "exercise downsampling")
	check(full.add(scene, {"caption": "water"}) and full.image(0).get_width() < 960, "resize high detail")
	check(Keep.new(detail + ".prints").read("0").jpg.size() <= Prints.BYTES, "compressed size cap")
	if ok: print("ANKA PRINTS OK")
	quit(0 if ok else 1)
