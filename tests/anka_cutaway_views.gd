extends SceneTree
## Renders 7-step cutaway sequences (eyes -> 0.18 -> 0.45 -> 0.75 -> oblique plan -> top plan -> back to eyes,
## plus storey 1 on the 2-floor house) for both invented buildings via `tools/play/draw.py`.
##
##   GODOT=... python3 tools/play/draw.py --draw-screen 720x420 --path . --resolution 720x420 \
##       --quit-after 300 --script tests/anka_cutaway_views.gd -- --pictures OUT --building flat_4 --tag fwd_lying
##   GODOT=... python3 tools/play/draw.py --draw-screen 420x720 --path . --rendering-method gl_compatibility \
##       --resolution 420x720 --quit-after 300 --script tests/anka_cutaway_views.gd -- --pictures OUT --building house_2f --tag compat_upright

const Cutaway := preload("res://addons/anka_world/camera/cutaway.gd")
const Buildings := preload("res://tests/fixtures/cutaway_buildings.gd")

var out_dir := ""
var building_kind := "flat_4"
var tag := "view"
var wrong := 0


func _initialize() -> void:
	_run.call_deferred()


func _parse() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--pictures" and i + 1 < args.size(): out_dir = args[i + 1]
		elif args[i] == "--building" and i + 1 < args.size(): building_kind = args[i + 1]
		elif args[i] == "--tag" and i + 1 < args.size(): tag = args[i + 1]


func _settle(frames := 8) -> void:
	for _i in frames:
		await process_frame
	RenderingServer.force_draw(false)
	await process_frame


func _grab(name: String) -> Image:
	await _settle(6)
	var img := root.get_texture().get_image()
	if not out_dir.is_empty():
		var path := out_dir.path_join("%s_%s_%s.png" % [building_kind, tag, name])
		var err := img.save_png(path)
		if err != OK:
			push_error("Failed to save %s: %s" % [path, error_string(err)])
			wrong += 1
	return img


func _mean_diff(a: Image, b: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			sum += absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)
			n += 3
	return sum / maxf(float(n), 1.0)


func _room_luma(img: Image, cam: Camera3D, p: Vector3) -> float:
	var px := cam.unproject_position(p)
	var w := img.get_width()
	var h := img.get_height()
	var cx := clampi(int(roundf(px.x)), 4, w - 5)
	var cy := clampi(int(roundf(px.y)), 4, h - 5)
	var lum := 0.0
	var n := 0
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var c := img.get_pixel(cx + dx, cy + dy)
			lum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return lum / maxf(float(n), 1.0)


func _run() -> void:
	_parse()
	if not out_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(out_dir)
	await _settle(4)

	var b: Dictionary = Buildings.build_flat_4(root) if building_kind == "flat_4" else Buildings.build_house_2f(root)
	var cam: Camera3D = b.camera
	cam.current = true
	var cut := Cutaway.new()
	root.add_child(cut)
	cut.setup(b.spec)

	# 1. Closed eye view (before)
	await _settle(10)
	var img_before := await _grab("01_eyes")

	# 2-4. Three intermediate lift frames
	cut.show_still(0.18, false, 0)
	var _img18 := await _grab("02_lift18")

	cut.show_still(0.45, false, 0)
	var _img45 := await _grab("03_lift45")

	cut.show_still(0.75, false, 0)
	var _img75 := await _grab("04_lift75")

	# 5. Oblique architectural cutaway (storey 0)
	cut.show_still(1.0, false, 0)
	var img_oblique := await _grab("05_oblique")

	# 6. Top-down plan view (storey 0)
	cut.show_still(1.0, true, 0)
	var img_top := await _grab("06_plan_top")

	# Check every storey-0 room is visibly lit (never black from above).
	for f in cut.storeys[0].floors:
		var center := Vector3((f.min_x + f.max_x) * 0.5, f.y, (f.min_z + f.max_z) * 0.5)
		var luma := _room_luma(img_top, cam, center)
		print("ROOM_LUMA %s %s %s = %.3f" % [building_kind, tag, f.id, luma])
		if luma < 0.05:
			push_error("Black room from above: %s %s (luma=%.3f)" % [building_kind, f.id, luma])
			wrong += 1

	# Optional 6b: Upper storey cutaway for the 2-floor house with steep roof
	if cut.storeys.size() > 1:
		cut.show_still(1.0, false, 1)
		var img_upper := await _grab("06b_upper")
		for f in cut.storeys[1].floors:
			var center := Vector3((f.min_x + f.max_x) * 0.5, f.y, (f.min_z + f.max_z) * 0.5)
			var luma := _room_luma(img_upper, cam, center)
			print("ROOM_LUMA %s %s upper/%s = %.3f" % [building_kind, tag, f.id, luma])
			if luma < 0.05:
				push_error("Black upper room from above: %s %s (luma=%.3f)" % [building_kind, f.id, luma])
				wrong += 1

	# 7. Back to eye level (after) — must match 01_eyes!
	cut.show_still(0.0)
	await _settle(8)
	var img_after := await _grab("07_back")
	var diff := _mean_diff(img_before, img_after)
	print("BEFORE_AFTER_DIFF %s %s = %.5f" % [building_kind, tag, diff])
	if diff > 0.005:
		push_error("Before/after mismatch in %s %s: %.5f" % [building_kind, tag, diff])
		wrong += 1

	var _keep := [_img18, _img45, _img75, img_oblique]
	cut.free()
	b.scene.free()
	print("CUTAWAY_VIEWS_%s %s %s" % ["PASS" if wrong == 0 else "FAIL", building_kind, tag])
	quit(1 if wrong else 0)
