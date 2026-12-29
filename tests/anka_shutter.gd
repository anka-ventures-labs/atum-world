extends SceneTree
## Run once headless, or with a renderer, also with --disable-render-loop.
const Shutter := preload("../addons/anka_world/interface/shutter.gd")

var received := 0
var frame: Image
var ok := true


func check(good: bool, why: String) -> void:
	if good: return
	push_error("SHUTTER: " + why)
	ok = false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var camera := Shutter.new()
	root.add_child(camera)
	var field := ColorRect.new()
	field.color = Color.GREEN
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(field)
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	var words := ColorRect.new()
	words.color = Color.MAGENTA
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(words)
	var other := CanvasLayer.new()
	other.visible = false
	root.add_child(other)
	camera.taken.connect(func(image): received += 1; frame = image)
	var began := camera.take([overlay, other])
	check(not camera.take([]), "one shutter at a time")
	for i in 5: await process_frame
	check(not camera.busy and overlay.visible and not other.visible, "all layers restored")
	check(received == int(began), "one answer even if rendering stopped")
	if DisplayServer.get_name() == "headless" or "--dark" in OS.get_cmdline_user_args():
		check(not frame, "no phantom picture")
	else:
		check(frame != null and frame.get_pixel(8, 8).g > 0.9, "the field behind the overlay")
		check(camera.take([overlay]) and not overlay.visible, "a second exposure")
		camera.free()
		check(overlay.visible, "leaving during a shot")
	if ok: print("ANKA SHUTTER OK")
	quit(0 if ok else 1)
