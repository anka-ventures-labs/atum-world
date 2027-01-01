extends SceneTree
## The names over shops as one picture. It is put together on the card, and where there is no RenderingDevice in main memory: both have to look the same in all sizes, and letters have to be there.
##   godot --audio-driver Dummy --path . --script res://tests/anka_boards_views.gd [-- FOLDER for the picture]        with a screen

const Boards := preload("res://addons/anka_world/fronts/boards.gd")
const NAMES := [{"say": "CAFE", "under": "since 1998", "look": "box"}, {"say": "BAKERY", "look": "letters"}, {"say": "BOOKS", "look": "painted"}, {"say": "TAILOR", "look": "split"}, {"say": "NOODLES", "look": "banner"}]
var wrong := 0


func check(ok: bool, said: String) -> void:
	if ok: return
	wrong += 1
	push_error(said)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var faces := Boards.fonts("res://assets/finish/common/fonts")
	var made: Array[Image] = []
	var card := RenderingServer.get_rendering_device()
	check(card != null, "this test wants a screen, and Forward+ or Mobile")
	if not card: return quit(1)
	for by_hand in [false, true]:
		var boards := Boards.new()
		boards.by_hand = by_hand
		root.add_child(boards)
		var picture: Texture2D = await boards.draw(NAMES, faces)
		boards.queue_free()
		check(picture.get_size() == Vector2(Boards.WIDE, Boards.HIGH * NAMES.size()), "a picture of %s" % picture.get_size())
		# Taken as a shader finds it, so asked back from the card in both cases.
		var rid := RenderingServer.texture_get_rd_texture(picture.get_rid())
		check(card.texture_get_format(rid).mipmaps > Boards.SMALLER, "%d sizes" % card.texture_get_format(rid).mipmaps)
		made.append(picture.get_image() if by_hand else Image.create_from_data(Boards.WIDE, Boards.HIGH * NAMES.size(), false, Image.FORMAT_RGBA8, card.texture_get_data(rid, 0).slice(0, Boards.WIDE * Boards.HIGH * NAMES.size() * 4)))
		if not by_hand: smaller(card.texture_get_data(rid, 0), made[0])
	Boards.forget()
	made[1].clear_mipmaps()
	made[1].convert(Image.FORMAT_RGBA8)
	var a := made[0].get_data()
	var b := made[1].get_data()
	var most := 0
	for i in a.size(): most = maxi(most, absi(a[i] - b[i]))
	check(most <= 1, "the two pictures differ by %d of 255" % most)
	for i in NAMES.size():
		var ground := made[0].get_pixel(3, i * Boards.HIGH + 60)
		var ink := 0
		for x in range(200, 824, 2): for y in range(20, 108, 2):
			var c := made[0].get_pixel(x, i * Boards.HIGH + y)
			ink += int(absf(c.r - ground.r) + absf(c.g - ground.g) + absf(c.b - ground.b) > 0.5)
		check(ink > 300, "%s has %d spots of ink" % [NAMES[i].say, ink])
	if OS.get_cmdline_user_args():
		made[0].convert(Image.FORMAT_RGB8)
		made[0].save_png(OS.get_cmdline_user_args()[0].path_join("boards.png"))
	print("BOARDS %s" % ("OK" if not wrong else "WRONG"))
	quit(mini(wrong, 1))


# Each size is the mean of the one before, right to the last.
func smaller(data: PackedByteArray, whole: Image) -> void:
	var large := whole.get_size()
	var from := 0
	var before := PackedByteArray()
	for k in Boards.SMALLER + 1:
		var small := Vector2i(large.x >> k, large.y >> k)
		var here := data.slice(from, from + small.x * small.y * 4)
		from += here.size()
		if k:
			var most := 0
			for y in small.y: for x in small.x: for c in 4:
				var sum := 0
				for d in [0, 4, small.x * 8, small.x * 8 + 4]: sum += before[y * small.x * 16 + x * 8 + c + d]
				most = maxi(most, absi(here[(y * small.x + x) * 4 + c] - roundi(sum / 4.0)))
			check(most <= 1, "size %d is off by %d of 255" % [k, most])
		before = here
