extends SceneTree
## One bent shell worn by several cars. Run with -- timing for alternating costs.
const Wreck := preload("res://addons/anka_world/vehicles/wreck.gd")
const Bodywork := preload("res://addons/anka_world/dressing/bodywork.gd")
const CARS := ["res://assets/cars/model_y", "res://assets/cars/defender_110"]
# An offset frontal, a rear touch, then rolls over the right shoulder.
# Revisit earlier faces to invalidate their entire dependent sequence.
const HITS := [
	[Vector3(.57,.52,-2.4), Vector3.BACK, 210e3, .42],
	[Vector3(-.3,.62,2.35), Vector3.FORWARD, 49e3, .66],
	[Vector3(1.,.57,-1.67), Vector3.LEFT, 44e3, .36],
	[Vector3(1.,.65,-1.4), Vector3.LEFT, 12e3, .28],
	[Vector3(.55,1.8,-.31), Vector3.DOWN, 30e3, .51],
	[Vector3(.31,1.9,-.55), Vector3.DOWN, 19e3, .42],
	[Vector3(-1.,.65,-.21), Vector3.RIGHT, 32e3, .49],
	[Vector3(.27,.52,-2.37), Vector3.BACK, 69e3, .38],
	[Vector3(-1.,.63,-.1), Vector3.RIGHT, 17e3, .3],
	[Vector3(.12,1.8,.1), Vector3.DOWN, 18e3, .69],
]
var failed := false


func check(ok: bool, label: String) -> void:
	if ok: return
	failed = true
	push_error(label)


func _initialize() -> void: run.call_deferred()


func run() -> void:
	if not "sheet_metal" in Wreck.new():
		push_error("This wreck has no sheet metal option")
		quit(1)
		return
	for folder in CARS:
		var a := Wreck.new(folder)
		var b := Wreck.new(folder)
		check(not a.get("sheet_metal"), "Changed the default wreck")
		b.set("sheet_metal", true)
		for w in [a, b]:
			w.continuous_front = true
			w.fold_corners = true
		if "timing" in OS.get_cmdline_user_args():
			timing(a,b)
			continue
		for batch in [false, true]:
			for i in HITS.size():
				var end: bool = not batch or i % 2 == 1
				var load_a := press(a, HITS[i], batch, end)
				var load_b := press(b, HITS[i], batch, end)
				check(load_a > 0. and load_a == load_b, "Load missed or changed in step %d" % i)
				if end: same(a, b, "step %d" % i)
			for face in 5: check(b.depth[face] > 0., "Missing face %d" % face)
			var snapshot := b.snapshot()
			var old := b._field.duplicate()
			b.restore(bytes_to_var(var_to_bytes(b.state())))
			same(a,b,"reload")
			b.fold_corners = false
			a.fold_corners = false
			for w in [a, b]: press(w,HITS.back(),false,true)
			same(a,b,"changed corner option")
			check(snapshot.get("_field") == old, "Live load spoiled a snapshot")
			finishes(a,b)
			for w in [a,b]:
				w.heal()
				w.fold_corners = true
			check(b.whole() and b.get("_prefix").is_empty(), "Repair retained damage")
	if not failed: print("ANKA METAL10 OK")
	quit(int(failed))


func press(w: Wreck, hit: Array, batch: bool, end: bool) -> float:
	var load := w.press(hit[0], hit[1], hit[2], {"wide":hit[3], "low":.21, "high":.92, "plastic":true, "batch":batch})
	if batch and end: w.flush_batch()
	return load


func same(a: Wreck, b: Wreck, where: String) -> void:
	check(a._field.to_byte_array() == b._field.to_byte_array(), "Displacements changed after " + where)
	check(var_to_bytes(a.state()) == var_to_bytes(b.state()), "Saved wreck changed after " + where)
	for key in a.form.wheels:
		check(a.wheel(key) == b.wheel(key), "Hub moved after " + where)


func finishes(a: Wreck, b: Wreck) -> void:
	var mats := {}
	for shader in [Bodywork.Paint, Bodywork.Trim, Bodywork.Glazing]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mats[shader] = mat
		var flags: Array = shader.get_shader_uniform_list().map(func(u): return str(u.name))
		check("sheet_metal" in flags and "flat_pane" in flags,"Bending shader lost its controls")
	b.set("layered_glass", true)
	b.dress(mats)
	var before := b._picture
	b.dress(mats)
	check(before and b._picture == before, "Duplicated the same surface")
	for shader in [Bodywork.Paint, Bodywork.Trim]:
		check(mats[shader].get_shader_parameter("sheet_metal"), "Finish missed the buckles")
	check(mats[Bodywork.Glazing].get_shader_parameter("flat_pane"), "Laminated glass followed local folds")
	b.set("layered_glass", false)
	a.dress(mats)
	check(not mats[Bodywork.Paint].get_shader_parameter("sheet_metal"), "Fold persisted on a different car")
	check(not mats[Bodywork.Glazing].get_shader_parameter("flat_pane"), "Glass option persisted on a different car")
	press(b,HITS.back(),false,true)
	b.dress(mats)
	check(before != b._picture, "New load kept an old surface")


func timing(a: Wreck, b: Wreck) -> void:
	var front := "front" in OS.get_cmdline_user_args()
	var hits := HITS.slice(0,1) if front else HITS
	for i in 10:
		var w := a if i % 2 == 0 else b
		var start := Time.get_ticks_usec()
		for step in (80 if front else 8):
			w.heal()
			for hit in hits: press(w,hit,false,true)
		var cost := (Time.get_ticks_usec() - start) / 80.
		if i > 1: print(w.folder.get_file(), " sheet_metal=", w.get("sheet_metal"), " ", cost, " us/press")
