extends SceneTree
# Fronts without a graphics device, from what tests/fronts.py wrote: cells close, face the right way and agree with their strips,
# sections come and go, and nothing in the module names a place.
#   godot --headless --path . --script tests/anka_fronts.gd -- WORK
const DIR := "res://addons/anka_world/fronts/"
const Fronts := preload("res://addons/anka_world/fronts/fronts.gd")
const Cells := preload("res://addons/anka_world/fronts/cells.gd")
const Glow := preload("res://addons/anka_world/fronts/glow.gd")
var failed := false


func check(condition: bool, message: String) -> void:
	if condition: return
	failed = true
	push_error(message)


# Every triangle shows the side to which its normal points, at three sizes of the cell.
func faces(name: String, mesh: ArrayMesh) -> void:
	for size in [Vector3(3.0, 3.2, 1.0), Vector3(2.0, 2.9, 4.0), Vector3(5.5, 4.4, 9.0)]:
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var share: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
			var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var normal: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var real := PackedVector3Array()
			for i in at.size(): real.append(at[i] + Vector3(share[i * 4], share[i * 4 + 1], share[i * 4 + 2]) * size)
			for i in range(0, index.size(), 3):
				var n := (real[index[i + 2]] - real[index[i]]).cross(real[index[i + 1]] - real[index[i]])
				if n.length() < 1e-6: continue
				check(n.normalized().dot(normal[index[i]]) > 0.1, "%s shows its back at %s" % [name, size])
				for k in 3:
					var p := real[index[i + k]]
					check(p.is_finite() and p.x > -0.5 and p.x < size.x + 0.5 and p.y > -0.5 and p.y < size.y + 0.9, "%s leaves its cell: %s" % [name, p])


# Lamps behind the lit panes: which rooms, where, how strong, and that they come and go.
func glows(part: String, fronts) -> void:
	var glow := Glow.new()
	root.add_child(glow)
	glow.setup(fronts)
	var row: Dictionary = {}
	var most := 0
	for one in fronts.index.sections:
		var panes := glow.panes(one)
		if panes.size() > most:
			most = panes.size()
			row = one
		for pane in panes:
			check(absf(pane.out.length() - 1.0) < 1e-3 and pane.out.y == 0.0 and pane.area >= glow.least and pane.dice >= 0.0 and pane.dice < 1.0, "%s: a strange pane %s" % [part, pane])
			check(pane.at.y > row.low[1] and pane.at.y < row.low[1] + 2.0 + 3.0 + glow.high + 3.0, "%s: a pane up at %.1f over %.1f" % [part, pane.at.y, row.low[1]])
	check(most > 3, "%s has %d panes near the ground" % [part, most])
	var there := Vector3((row.low[0] + row.high[0]) / 2.0, row.low[1], (row.low[2] + row.high[2]) / 2.0)
	fronts.light(Vector3.ZERO, Vector3.UP, 0.0)
	glow.follow(there, true)
	check(glow.burning == 0 and glow.get_child_count() == 0, "lamps by day")
	var before := 0
	for lit in [0.3, 0.6, 2.0]:
		fronts.light(Vector3.ZERO, Vector3.UP, lit)
		glow.follow(there, true)
		check(glow.burning >= before, "%s: fewer lamps when more rooms are lit" % part)
		before = glow.burning
	var lamps := 0
	for one in glow._shown.values():
		lamps += one.lamps.size()
		for lamp in one.lamps:
			var light: SpotLight3D = lamp[1]
			var ahead: Vector3 = -light.transform.basis.z
			check(ahead.dot(lamp[0].out) > 0.999 and (light.position - lamp[0].at).dot(lamp[0].out) < 0.0 and not light.shadow_enabled, "a lamp that looks into its room")
			var tone := glow.shine(lamp[0])
			check(absf(light.light_energy * PI / lamp[0].area - maxf(tone.x, maxf(tone.y, tone.z))) < 1e-3, "a lamp of another strength than its pane")
	check(before == lamps and lamps >= most, "%d lamps of %d burn when every room is lit" % [before, lamps])
	# One section each frame, unless it was a cut.
	var step := Glow.new()
	root.add_child(step)
	step.setup(fronts)
	var turns := 0
	while step._shown.size() < glow._shown.size() and turns < 200:
		step.follow(there)
		turns += 1
		check(step._shown.size() == turns, "more than a section in one frame")
	step.follow(there)
	check(step.burning == glow.burning, "%d lamps one by one, %d at once" % [step.burning, glow.burning])
	glow.follow(there + Vector3(5000, 0, 0), true)
	check(glow._shown.is_empty() and glow.burning == 0, "lamps stay")
	# After a night comes a day, in which one drives on, and another night.
	glow.follow(there, true)
	fronts.light(Vector3.ONE, Vector3.UP, 0.0)
	for turn in 3: glow.follow(there + Vector3(turn * 5.0, 0, 0))
	check(glow._shown.is_empty() and glow.get_child_count() == 0 and glow.burning == 0, "lamps are made by day")
	fronts.light(Vector3.ZERO, Vector3.UP, 2.0)
	for turn in turns + 1: glow.follow(there)
	check(glow.burning == before, "%d lamps in the second night, %d in the first" % [glow.burning, before])
	# Whoever changes the rooms while they are lit changes the lamps.
	fronts.rooms(1.0, Vector3(0.5, 0.36, 0.14), 0.0, 0.5)
	glow.follow(there)
	for one in glow._shown.values():
		for lamp in one.lamps:
			var tone := glow.shine(lamp[0])
			check(absf(lamp[1].light_energy * PI / lamp[0].area - maxf(tone.x, maxf(tone.y, tone.z))) < 1e-3, "a lamp keeps the strength it had")
	fronts.rooms(1.0, Vector3(0.5, 0.36, 0.14), 0.0, 1.0)
	# None is forgotten: every cell with glass in it, however high.
	glow.high = 1000.0
	var glass := 0
	for one in fronts.index.sections:
		for i in range(int(one.strips[0]), int(one.strips[0] + one.strips[1])):
			var kind: Dictionary = fronts._styles.kinds[fronts.index.kinds[int(fronts._records[i * 20 + 12])]]
			if kind.get("back", "glass") == "glass" and not kind.has("body") and fronts._records[i * 20 + 16] > 1.7 and fronts._records[i * 20 + 17] > 2.5: glass += int(fronts._records[i * 20 + 14])
	var got: int = fronts.index.sections.reduce(func(sum, one): return sum + glow.panes(one).size(), 0)
	check(glass > 20 and got >= glass, "%s: %d panes of %d" % [part, got, glass])
	fronts.light(Vector3.ONE, Vector3.UP, 0.0)
	step.free()
	glow.free()


# Three shops in one wall that climbs, each with a room above its own: the higher ones have their ground floor as well. And glass that does not fill its opening.
func climbs() -> void:
	var fronts := Fronts.new()
	fronts._styles = {"palettes": {"red": {"glass": ["#ffffff", 0.1]}}, "kinds": {"shop": {"left": 0.1, "right": 0.3, "sill": 0.4, "head": 0.6, "deep": 0.5, "door_left": 0.2, "door_right": 0.4, "door_sill": 0.1, "door_head": 0.2, "spandrel": 0.5, "proud": 0.2, "room": 9.0}, "blank": {"back": "blind"}}}
	var records := PackedFloat32Array()
	for k in 3:
		records.append_array([1, 0, 0, k * 5.0, 0, 1, 0, k * 3.0, 0, 0, 1, 7.0, 0, 0, 2, 0, 5.0, 3.5, 0, 0.3 + k * 0.1])
		records.append_array([1, 0, 0, k * 5.0, 0, 1, 0, k * 3.0 - 4.0, 0, 0, 1, 7.0, 1, 0, 1, 0, 5.0, 4.0, 0, 0.5])
	fronts._records = records
	fronts.index = {"kinds": ["shop", "blank"], "palettes": ["red"], "sections": []}
	var glow := Glow.new()
	glow.setup(fronts)
	var panes := glow.panes({"strips": [0, 6]})
	check(panes.size() == 3, "%d ground floors of 3 on a slope" % panes.size())
	for k in panes.size():
		check(panes[k].at.distance_to(Vector3(k * 5.0 + 0.3 + 2.0, k * 3.0 + 0.9 + 0.9, 7.0 + 0.2 - 0.54)) < 1e-4 and absf(panes[k].area - 4.0 * 1.8) < 1e-4, "glass at %s, of %.2f square metres" % [panes[k].at, panes[k].area])
	glow.free()
	fronts.free()


# A long list of names, and letters that wear two marks.
func names() -> void:
	var street := Fronts.new()
	root.add_child(street)
	street.goods("res://assets/goods/shops")
	var said := range(Fronts.Boards.MOST).map(func(i): return {"say": str(i), "trade": "books" if i % 2 else "cafe"})
	street.signs(said)
	var trades: PackedInt32Array = street._solid.get_shader_parameter("anka_front_trade")
	check(said.size() >= 96 and trades.size() == said.size() and range(said.size()).all(func(i): return trades[i] == street._trades.find(said[i].trade)), "%d names, and %d of them are known" % [said.size(), trades.size()])
	check(("anka_front_trade[%d];" % said.size()) in FileAccess.get_file_as_string("res://addons/anka_world/fronts/front.gdshaderinc"), "the shader has room for another number of them")
	for file in ["front.gdshaderinc", "spill.gdshader"]:
		check("anka_front_trade.length() - 1" in FileAccess.get_file_as_string("res://addons/anka_world/fronts/" + file), file + " has a number of its own for the last one")
	street.free()
	# Each letter is one glyph of its face, or its marks lie on top of each other. And all ink stays in its row, where the next board does not cover it.
	var faces := Fronts.Boards.fonts("res://assets/finish/common/fonts")
	check(faces.size() >= 8, "only %d faces" % faces.size())
	var hard := ["\u1ea4\u1ea6\u1ed0\u1ec6\u1ea2\u1eb6", "\u1ed4NG \u1ee4G", "GQ\u1ea8Y"]
	var row := 40 * Fronts.Boards.HIGH
	for name in faces:
		var line := TextLine.new()
		line.add_string(hard[0], faces[name], 96)
		var glyphs := TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid()).size()
		check(glyphs == hard[0].length(), "%s sets %d letters together from %d pieces" % [name, hard[0].length(), glyphs])
		for look in Fronts.Boards.LOOKS:
			for word in hard:
				var board := Fronts.Boards.new()
				root.add_child(board)
				# With a second sheet letters are cut in a few sizes and made smaller, as for names.
				board._shines = SubViewport.new()
				board.add_child(board._shines)
				board._board({"say": word, "look": look, "font": name, "tones": ["000000", "ffffff"]}, row, faces)
				for one in board.get_children():
					if not one is Label or one.text == "": continue
					var high: int = one.get_theme_font_size("font_size")
					check(high in Fronts.Boards.CUT, "letters are cut in %d, a size of their own" % high)
					var ink: Vector2 = (Fronts.Boards._ink(one.text, faces[name], high, high) + Vector2.ONE * maxf(0.0, one.size.y - faces[name].get_height(high)) * 0.5) * one.scale.y + Vector2.ONE * (one.position.y - row)
					check(ink.x >= 3.9 and ink.y <= Fronts.Boards.HIGH - 3.9 and ink.y - ink.x > 20.0, "%s on a %s board in %s has ink from %.1f to %.1f" % [one.text, look, name, ink.x, ink.y])
				board.free()


# What tools/fronts/beside.py says of a strip reaches its cells, and what it says of other records is refused.
func neighbours(styles: Dictionary, folder: String) -> void:
	var many := FileAccess.get_file_as_bytes(folder.path_join("records.bin")).size() / 4 / Fronts.FIELDS
	for lies in [false, true]:
		var fronts := Fronts.new()
		root.add_child(fronts)
		var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("index.json"))).sections[0]
		var strip := int(row.strips[0])
		var told := "ATBS".to_ascii_buffer()
		told.resize(18)
		told.encode_u32(4, many + int(lies))
		told.encode_u32(8, 1)
		told.encode_u32(12, strip)
		told.encode_u16(16, 3 | 10 << 4 | 5 << 8)
		fronts.beside = told
		check(fronts.setup(styles, folder), "no records")
		# All of its cells have left and right, and the last storey alone what hangs over.
		var words := {}
		for buffer: PackedFloat32Array in fronts.cells(row).values():
			for i in range(15, buffer.size(), Fronts.FIELDS): if buffer[i] != 0.0: words[int(buffer[i])] = words.get(int(buffer[i]), 0) + 1
		var storeys := int(fronts._records[strip * Fronts.FIELDS + 14])
		check(words == ({} if lies else {3 | 10 << 4: storeys - 1, 3 | 10 << 4 | 5 << 8: 1}) or not lies and storeys == 1 and words == {3 | 10 << 4 | 5 << 8: 1}, "%d storeys say %s of their neighbours" % [storeys, words])
		# The invented town has no scans. This one skin is given the third layer of them.
		fronts.carved(1.0, "brick")
		check(fronts._solid.get_shader_parameter("anka_front_uneven").x == -1.0, "a skin without a scan lends its waves")
		fronts.tell("anka_front_means", [Vector4(0.2, 0.3, 0.4, 2.0)])
		fronts.carved(1.0, "brick")
		fronts.homely(1.0, 1.0)
		check(fronts._solid.get_shader_parameter("anka_front_carved") == 1.0 and fronts._shell.get_shader_parameter("anka_front_uneven").is_equal_approx(Vector2(2.0, 0.3)), "walls stay flat")
		fronts.carved(1.0, "a skin that is not there")
		check(fronts._solid.get_shader_parameter("anka_front_uneven").x == -1.0, "a skin that is not there lends its waves")
		fronts.free()
	apart(styles, folder)
	# A plain front has no relief in its programs at all, and every shader that tests for it knows the word.
	var bare := Fronts.new()
	root.add_child(bare)
	bare.plain = true
	check(bare.setup(styles, folder), "no records for a plain front")
	for mat in [bare._solid, bare._clear, bare._shell]: check(mat.shader.code.contains("#define ANKA_PLAIN\n") and not mat.shader.code.contains("ANKA_HOLES\n#define"), "a plain front carries relief")
	check(not bare._solid.shader.get_shader_uniform_list().any(func(one): return one.name == "anka_front_carved"), "relief is asked for at run time")
	bare.free()


# The triangles of a mesh by slot, whichever surface they are in.
func count(mesh: ArrayMesh) -> Dictionary:
	var out := {}
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		for i in a[Mesh.ARRAY_INDEX]:
			var slot := int(a[Mesh.ARRAY_CUSTOM0][i * 4 + 3] + 0.5) % 32
			out[slot] = out.get(slot, 0) + 1
	return out


# With `apart` panes and walls are other surfaces and blind strips other draws, each with a program of its own, and nothing is lost or drawn twice.
func apart(styles: Dictionary, folder: String) -> void:
	for name in styles.kinds:
		var whole := Cells.mesh(styles.kinds[name])
		var parted := Cells.mesh(styles.kinds[name], true)
		faces(name + " apart", parted)
		check(count(whole) == count(parted), "%s is not whole: %s and %s" % [name, count(whole), count(parted)])
		for s in parted.get_surface_count():
			var how: PackedFloat32Array = parted.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
			for i in range(3, how.size(), 4):
				if parted.surface_get_name(s) != "clear": check((int(how[i] + 0.5) % 32 in Cells.PANES) == (parted.surface_get_name(s) == "panes"), "%s has slot %d among its %s" % [name, int(how[i]) % 32, parted.surface_get_name(s)])
	var far := []
	for two in [false, true]:
		var fronts := Fronts.new()
		root.add_child(fronts)
		fronts.apart = two
		fronts.fitted = two
		fronts.lived = two
		check(fronts.setup(styles, folder), "no records for walls apart")
		fronts.light(Vector3.ONE, Vector3(0.1, 0.8, 0.2), 0.25)
		far.append(fronts.counted.far_triangles)
		check(fronts.materials().size() == (4 if two else 2), "%d materials" % fronts.materials().size())
		check(fronts._solid.shader.code.contains("#define ANKA_WALLS\n") == two and fronts._solid.shader.code.contains("#define ANKA_FITTED\n") == two, "walls have the wrong program")
		# What people have on their balconies is on far strips too, and curtains near and far are equally light.
		check(fronts._shell.shader.code.contains("#define ANKA_LIVED\n") == two, "far strips have the wrong program")
		for mat in fronts.materials(): check((mat.get_shader_parameter("anka_front_curtains") != null) == two and (mat.get_shader_parameter("anka_front_sorts") != null) == two, "a part of the wall knows nothing of those who live there")
		if two:
			check(fronts._panes.shader.code.contains("#define ANKA_PANES\n") and fronts._blind.shader.code.contains("#define ANKA_BLIND\n") and not fronts._shell.shader.code.contains("#define ANKA_BLIND\n"), "panes or blind strips have the wrong program")
			for mat in [fronts._panes, fronts._blind]: check(mat.get_shader_parameter("anka_front_lit") == 0.25, "a part of the wall is told nothing")
		# A place may have written shaders of its own for its walls, and another program now would be compiled while somebody plays.
		var programs := fronts.materials().map(func(mat): return mat.shader)
		fronts.goods("res://assets/goods/shops")
		check(fronts.materials().map(func(mat): return mat.shader) == programs, "Opening shops gave a wall another program")
		for mat in fronts.materials():
			for key in ["rooms", "guests"]: check(mat.shader.get_shader_uniform_list().any(func(one): return one.name == "anka_front_" + key), "A wall has no place for " + key)
			check(mat.get_shader_parameter("anka_front_lit") == 0.25 and mat.get_shader_parameter("anka_front_paint") != null, "Opening shops lost the light or paint")
		var blind := 0
		for strip: MultiMeshInstance3D in fronts._strips:
			for i in range(12, strip.multimesh.buffer.size(), Fronts.FIELDS):
				var closed: bool = styles.kinds[fronts.index.kinds[int(strip.multimesh.buffer[i])]].get("back", "") == "blind"
				blind += int(closed)
				if two: check(closed == (strip.material_override == fronts._blind), "a strip has the program of the others")
		check(blind > 0, "no blind strips")
		fronts.free()
	check(far[0] == far[1], "far strips: %s" % [far])


func _initialize():
	climbs()
	var work: String = OS.get_cmdline_user_args()[0]
	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work.path_join("fronts-styles.json")))
	for name in styles.kinds: faces(name, Cells.mesh(styles.kinds[name]))
	check(Cells.numbers({}).size() == Cells.TABLE.size() * 4, "the table is not in fours")
	check(Fronts.palette_of(styles.palettes, "cold").glass == ["#ffffff", 0.7], "a palette does not take over")
	# What differs in looks and habits wears one mesh, which has room for all of it. What has another shape does not.
	var shared := Cells.shared([{"out": 1.0, "rail": "bars"}, {"out": 1.0, "rail": "bars", "washing": 0.4, "signs": 0.2}, {"out": 0.8, "rail": "bars"}])
	check(Array(shared[0]) == [0, 0, 1] and shared[1].size() == 2 and shared[1][0].surface_get_array_len(0) > shared[1][1].surface_get_array_len(0), "Kinds share meshes wrongly: %s" % [shared[0]])
	# Sails of two tones, and a recess behind pillars that runs on: it has no walls at its sides.
	var sail := Cells.mesh({"back": "blind", "pleat": 1.75, "accent": 1})
	faces("sail", sail)
	var slots := {}
	var how: PackedFloat32Array = sail.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	for i in range(3, how.size(), 4): slots[int(how[i])] = true
	check(slots.size() == 2, "a sail of one tone")
	var recess := {"deep": 2.0, "sill": 0.1, "head": 1.0}
	# Two lights across and three up are one bar and two, and each is seen from the front only.
	var bars := Cells.mesh(recess.merged({"lights": 2, "lights_up": 3}))
	check(bars.surface_get_array_index_len(0) - Cells.mesh(recess).surface_get_array_index_len(0) == 3 * 6, "a window has other bars than it was asked for")
	var open_ := Cells.mesh(recess.merged({"cheeks": 0}))
	faces("recess", open_)
	check(Cells.mesh(recess).surface_get_array_index_len(0) - open_.surface_get_array_index_len(0) == 12, "a recess keeps its cheeks")
	# What a mason cut is drawn by the shader and costs no mesh. Every word has its place in the table.
	check(Cells.shared([{}, {"courses": 0.5, "flutes": 0.3, "panel": 0.6, "panel_over": 0.7}])[1].size() == 1, "grooves want a mesh of their own")
	for key in Cells.DEFAULTS: check(Cells.TABLE.any(func(row): return key in row) or key == "body", "the table has no " + key)
	var houses := 0
	# A floodlight has the colour of the strips, or its own.
	var lamps := Fronts.new()
	root.add_child(lamps)
	var dyed: Dictionary = styles.duplicate(true)
	var first: String = dyed.palettes.keys()[0]
	dyed.palettes[first].flood_tone = "#0000ff"
	dyed.palettes[first].curtains = 0.25
	lamps._tables(dyed, null)
	var paint: Image = lamps._solid.get_shader_parameter("anka_front_paint").get_image()
	check(paint.get_pixel(22, 0).is_equal_approx(Color(0, 0, 1, 1)), "the floodlight has another colour: %s" % paint.get_pixel(22, 0))
	lamps._tables(styles, null)
	var silent: Image = lamps._solid.get_shader_parameter("anka_front_paint").get_image()
	check(is_equal_approx(paint.get_pixel(15, 0).a, 0.75) and silent.get_pixel(15, 0).a == 0.0, "windows without curtains: %s where a palette asks for three in four, %s where it says nothing" % [paint.get_pixel(15, 0).a, silent.get_pixel(15, 0).a])
	# In a town a sign and the room behind it agree, so every sign of a pack names a trade that has been drawn.
	var drawn := Array(DirAccess.get_files_at("res://assets/goods/shops")).filter(func(file): return file.ends_with(".shelves.bin")).map(func(file): return file.trim_suffix(".shelves.bin"))
	drawn += JSON.parse_string(FileAccess.get_file_as_string("res://assets/goods/shops/rooms/rooms.json")).kinds
	for file in DirAccess.get_files_at("res://addons/anka_world/finish/packs"):
		if not file.ends_with(".json"): continue
		var said: Array = JSON.parse_string(FileAccess.get_file_as_string("res://addons/anka_world/finish/packs/" + file)).get("walls", {}).get("signs", [])
		for sign in said: check(sign is Dictionary and sign.get("trade", "") in drawn, "%s: nobody knows what this sign sells: %s" % [file, sign])
	# Trades with whole rooms, and who stands in for them where a plain look has none.
	for plain in [false, true]:
		var street := Fronts.new()
		root.add_child(street)
		street.plain = plain
		street._tables(styles, null)
		street.goods("res://assets/goods/shops")
		street.signs([{"say": "A", "trade": "restaurant"}, {"say": "B", "trade": "clinic"}, {"say": "C", "trade": "books"}, {"say": "D"}])
		var trades: PackedInt32Array = street._solid.get_shader_parameter("anka_front_trade")
		var told = street._solid.get_shader_parameter("anka_front_rooms_at")
		check((told == null) == plain and trades[2] == street._trades.find("books") and trades[3] == -1, "Rooms %s, trades %s" % [told, trades.slice(0, 4)])
		check(trades[0] == street._trades.find("cafe" if plain else "restaurant") and trades[1] == street._trades.find("pharmacy" if plain else "clinic") and trades[0] >= 0, "Nobody stands in for a trade: %s of %s" % [trades.slice(0, 2), street._trades])
		if not plain:
			var scenes: PackedInt32Array = street._solid.get_shader_parameter("anka_front_scene")
			check(scenes[trades[0]] == 1 and scenes[trades[2]] == -1 and scenes[street._trades.find("cafe")] == 0, "The wrong rooms: %s" % scenes)
			check((int(street._solid.get_shader_parameter("anka_front_eats")) >> 15) & 1 == 1 and scenes[15] == -1 and street._trades.size() < 16, "A sign that names no trade has goods behind it")
			# Guests come only when all their pictures are there.
			var guests := ProjectSettings.globalize_path("user://guests")
			DirAccess.make_dir_recursive_absolute(guests)
			for file in DirAccess.get_files_at(guests): DirAccess.remove_absolute(guests.path_join(file))
			var kinds: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/goods/shops/rooms/rooms.json")).kinds
			check(not street.guests(guests) and street._solid.get_shader_parameter("anka_front_guests_kinds") == null, "Guests without a picture")
			for i in kinds.size() * 2:
				var one := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
				FileAccess.open(guests.path_join("%s.%s.bin" % [kinds[i / 2], ["near", "mid"][i % 2]]), FileAccess.WRITE).store_buffer(one.save_webp_to_buffer())
				if i < kinds.size() * 2 - 1: check(not street.guests(guests), "Guests though some are missing")
			check(street.guests(guests), "No guests though all are there")
			for mat in [street._solid, street._clear]:
				var drawn_: Texture2DArray = mat.get_shader_parameter("anka_front_guests")
				check(mat.get_shader_parameter("anka_front_guests_kinds") == kinds.size() and drawn_ and drawn_.get_layers() == kinds.size() * 2, "A wall has not heard of the guests")
			check(street._solid.get_shader_parameter("anka_front_guests_sets") == 1 and street._solid.get_shader_parameter("anka_front_guests_counter") == -1, "A second company or somebody at the counter out of nowhere")
			# A second company for the shop next door, all of it or none, and who stands at the back wall.
			for i in kinds.size() * 2:
				check(street.guests(guests) and street._solid.get_shader_parameter("anka_front_guests_sets") == 1, "Half a second company")
				FileAccess.open(guests.path_join("%s.%s.2.bin" % [kinds[i / 2], ["near", "mid"][i % 2]]), FileAccess.WRITE).store_buffer(Image.create_empty(64, 32, false, Image.FORMAT_RGBA8).save_webp_to_buffer())
			FileAccess.open(guests.path_join("counter.json"), FileAccess.WRITE).store_string(JSON.stringify({kinds[1]: [0.5, 0.25, 4, 3]}))
			check(street.guests(guests) and street._solid.get_shader_parameter("anka_front_guests_sets") == 2 and street._solid.get_shader_parameter("anka_front_guests_counter") == -1, "Somebody at a counter without a picture")
			FileAccess.open(guests.path_join("counter.bin"), FileAccess.WRITE).store_buffer(Image.create_empty(64, 32, false, Image.FORMAT_RGBA8).save_webp_to_buffer())
			check(street.guests(guests), "Nobody at the counter though all are there")
			for mat in [street._solid, street._shell]:
				var at: PackedVector4Array = mat.get_shader_parameter("anka_front_counters")
				check(mat.get_shader_parameter("anka_front_guests").get_layers() == kinds.size() * 4 + 1 and mat.get_shader_parameter("anka_front_guests_counter") == kinds.size() * 4, "The counter's picture is not the last")
				check(at[0] == Vector4.ZERO and at[1] == Vector4(0.5, 0.25, 4, 3) and at.size() == 4, "Who stands at which counter: %s" % at)
			# Where no sign has words, a lot is drawn among those that have shelves.
			check(int(street._solid.get_shader_parameter("anka_front_goods_kinds")) == street._trades.find("restaurant"), "Rooms among the shelves")
		else: check(not street.guests("user://guests"), "Guests on a plain look")
		street.free()
	names()
	neighbours(styles, work.path_join("fronts-a"))
	for part in ["a", "b"]:
		var fronts := Fronts.new()
		root.add_child(fronts)
		check(fronts.setup(styles, work.path_join("fronts-" + part)), "no records")
		fronts.near = 80.0
		var all := 0
		var cells := 0
		for row in fronts.index.sections:
			var made := fronts.cells(row)
			for i in range(int(row.strips[0]), int(row.strips[0] + row.strips[1])): all += int(fronts._records[i * 20 + 14])
			for kind in made:
				cells += made[kind].size() / 20
				for i in range(0, made[kind].size(), 20):
					check(fronts._worn[int(made[kind][i + 12])] == kind and made[kind][i + 7] + made[kind][i + 17] < row.high[1], "a cell of another kind, or over the roof")
		check(all == cells and cells > 20, "%d cells of %d" % [cells, all])
		glows(part, fronts)
		var there := Vector3(fronts.index.sections[0].low[0], 0, fronts.index.sections[0].low[2])
		var children: int = fronts.get_child_count()
		await fronts.rehearse(there)
		await process_frame
		check(fronts.get_child_count() == children, "%s: a rehearsal leaves things behind" % part)
		fronts.fill(there)
		var due: Array = fronts.index.sections.filter(func(row): return fronts._away(row, there) < fronts.near)
		# Only near sections throw shadows cell by cell.
		fronts.shade = 10.0
		fronts.follow(there + Vector3(4, 0, 0))
		for id in fronts.shown:
			var throws: bool = fronts.shown[id].node.get_child(0).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			check(throws == (fronts._away(fronts.shown[id].row, there + Vector3(4, 0, 0)) < 14.0), "Shadows of a section in the wrong place")
		# The same cells in one draw for each shape and way of throwing shadows, through sections that come and go.
		var one := Fronts.new()
		root.add_child(one)
		one.together = true
		one.setup(styles, work.path_join("fronts-" + part))
		# And the same again a bit at a time.
		var slow := Fronts.new()
		root.add_child(slow)
		slow.together = true
		var bits := Fronts.Bits.new()
		check(slow.begin(styles, work.path_join("fronts-" + part), null, bits) and slow.get_child_count() == 0, "it does not wait for its turn")
		var frames := 1
		while bits.more(0.0): frames += 1
		check(frames > 4 and slow.counted == one.counted and slow.get_child_count() == one.get_child_count() and slow._worn == one._worn and slow._kinds.size() == one._kinds.size(), "bit by bit it is another town: %s, %s" % [slow.counted, one.counted])
		slow.begin_boxes(bits)
		while bits.more(0.0): pass
		one.boxes()
		check(slow._boxes.size() == one._boxes.size() and range(slow._boxes.size()).all(func(k): return slow._boxes[k].mesh.surface_get_arrays(0) == one._boxes[k].mesh.surface_get_arrays(0)), "and other boxes")
		slow.free()
		one.free()
		one = Fronts.new()
		root.add_child(one)
		one.together = true
		one.setup(styles, work.path_join("fronts-" + part))
		one.near = 60.0
		one.shade = 20.0
		for at in [there, there + Vector3(50, 0, 0), there + Vector3(400, 0, 0), there]:
			one.fill(at)
			var kept := 0
			for node: MultiMeshInstance3D in one._all.values(): kept += node.multimesh.visible_instance_count if node.visible and node.multimesh.visible_instance_count >= 0 else node.multimesh.instance_count if node.visible else 0
			var wanted := 0
			for row in one.shown.values():
				for mesh in row.parts: wanted += row.parts[mesh].size() / 20
			check(kept == wanted and (wanted > 0) == (one._away(one.index.sections[0], at) < 60.0 or not one.shown.is_empty()), "%d cells are drawn of %d" % [kept, wanted])
			check(one._all.size() <= one._kinds.size() * 2, "More draws than shapes")
		# With boxes, what is high up leaves its shadow to them: the rest of each wall begins where its cells end.
		one.tall = 6.0
		var row: Dictionary = one.index.sections.reduce(func(a, b): return b if b.high[1] - b.low[1] > a.high[1] - a.low[1] else a)
		there = Vector3(row.low[0], 0, row.low[2])
		var wall := PackedFloat32Array([row.low[0], row.low[2], row.high[0], row.low[2], row.high[1]])
		check(one._walls.size() % 6 == 0 and one._walls.size() > 0, "the records bring no boxes")
		one._walls = PackedFloat32Array()
		one.boxes(wall)
		one.fill(there + Vector3(5000, 0, 0))
		one.fill(there)
		var over := 0
		for id in one.shown:
			var parts: Dictionary = one.shown[id].parts
			for key in parts:
				for k in range(0, parts[key].size(), 20): check((parts[key][k + 7] > one.shown[id].row.low[1] + 6.0) == (key >= one.HIGH), "a cell on the wrong side of the line")
				if key >= one.HIGH: over += parts[key].size() / 20
		check(over > 0, "nothing is high up")
		# Whoever throws has none of them.
		var thrown := 0
		for key in one._all:
			if key.y == 1 and one._all[key].visible: thrown += one._all[key].multimesh.visible_instance_count if one._all[key].multimesh.visible_instance_count >= 0 else one._all[key].multimesh.instance_count
		var low := 0
		for one_ in one.shown.values():
			for key in one_.parts: low += one_.parts[key].size() / 20 if one_.throws and key < one.HIGH else 0
		check(thrown == low, "%d cells throw a shadow of their own in place of %d" % [thrown, low])
		var box: MeshInstance3D = one.get_children().filter(func(n): return n is MeshInstance3D and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)[0]
		check(box.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2][0].x <= row.low[1] + 6.01, "the box begins over the cells that leave it their shadow")
		one.free()
		check(fronts.shown.size() == due.size() and fronts.counted.near_triangles > 0, "%d near sections of %d" % [fronts.shown.size(), due.size()])
		fronts.fill(there + Vector3(5000, 0, 0))
		check(fronts.shown.is_empty() and fronts.counted.near_triangles == 0 and fronts.counted.near_nodes == 0, "far sections stay")
		fronts.light(Vector3.ONE, Vector3.UP, 0.5)
		houses += int(fronts.index.made_from.buildings)
		# Other styles do not fit these records.
		fronts.queue_free()
	for file in DirAccess.get_files_at(DIR):
		if not file.get_extension() in ["gd", "gdshader", "gdshaderinc"]: continue
		var text := FileAccess.get_file_as_string(DIR + file).to_lower()
		for word in ["hanoi", "ocean park", "sapphire", "vinhomes", "malibu"]:
			check(not text.contains(word), "%s knows a place: %s" % [file, word])
		if file.ends_with("gdshader"): check(load(DIR + file) is Shader, file + " does not load")
	if not failed: print("ANKA FRONTS OK, %d houses, %d kinds" % [houses, styles.kinds.size()])
	quit(1 if failed else 0)
