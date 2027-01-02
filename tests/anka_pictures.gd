extends SceneTree
# Pictures packed for the card: the same picture in a quarter of the bytes, never shown for another one, and nothing changes where nobody packs.
# godot --script tests/anka_pictures.gd -- WORK
const Pictures := preload("res://addons/anka_world/pictures.gd")
const Memory := preload("res://addons/anka_world/lab/memory.gd")
var failed := false


func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failed = true


func _initialize() -> void:
	var work: String = OS.get_cmdline_user_args()[0]
	Pictures.folder = work.path_join("pictures")
	for old in DirAccess.get_files_at(Pictures.folder) if DirAccess.dir_exists_absolute(Pictures.folder) else PackedStringArray(): DirAccess.remove_absolute(Pictures.folder.path_join(old))
	if DirAccess.dir_exists_absolute(Pictures.folder): DirAccess.remove_absolute(Pictures.folder)
	var source := work.path_join("scan.png")
	var draw := func(tone: Color) -> void:
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for x in 64:
			for y in 64: image.set_pixel(x, y, tone * (0.6 + 0.4 * sin(x * 0.4) * cos(y * 0.3)))
		image.save_png(source)
	var asked := [0]
	var make := func():
		asked[0] += 1
		var image := Image.load_from_file(source)
		image.generate_mipmaps()
		return image
	draw.call(Color(0.8, 0.5, 0.3, 1.0))
	var plain := Pictures.one([source], make)
	check(asked[0] == 1 and not plain.get_image().is_compressed() and not DirAccess.dir_exists_absolute(Pictures.folder), "a picture is packed though nobody asked")
	# Whoever asks for the same while it is held gets the same, and nobody keeps it after that.
	var again := Pictures.one([source], make)
	check(again == plain and asked[0] == 1, "the same picture lies on the card twice")
	var gone: WeakRef = weakref(again)
	var pixels := plain.get_image()
	again = null
	plain = null
	check(gone.get_ref() == null, "a picture that nobody holds stays")
	Pictures.packing = true
	var packed := Pictures.one([source], make)
	var both := Pictures.layers([source, source], func(): return [make.call(), make.call()])
	check(DirAccess.get_files_at(Pictures.folder).size() == 2 and packed.get_image().get_format() == Image.FORMAT_BPTC_RGBA and both.get_layers() == 2, "it was not packed")
	Pictures.packing = false
	asked[0] = 0
	packed = null
	both = null
	var read := Pictures.one([source], make)
	check(asked[0] == 0 and Pictures.layers([source, source], make).get_layers() == 2 and asked[0] == 0, "it is made again though it lies there")
	plain = ImageTexture.create_from_image(pixels)
	check(Memory.weight(read) * 4 == Memory.weight(plain), "%d bytes in place of %d" % [Memory.weight(read), Memory.weight(plain)])
	var a := pixels
	var b := read.get_image()
	check(b.has_mipmaps() and b.get_size() == a.get_size(), "it has lost its mipmaps or its size")
	b.decompress()
	b.convert(a.get_format())
	var worst := 0.0
	for x in 64:
		for y in 64:
			var off := a.get_pixel(x, y) - b.get_pixel(x, y)
			worst = maxf(worst, maxf(absf(off.r), maxf(absf(off.g), absf(off.b))))
	check(worst < 0.03, "a colour is off by %.3f" % worst)
	# Another scan under the same name is another picture.
	draw.call(Color(0.2, 0.7, 0.9, 1.0))
	check(Pictures.one([source], make).get_image().get_pixel(0, 0).b > 0.4 and asked[0] == 1, "an old file shows for a new scan")
	Pictures._asked.clear()
	Pictures.packing = true
	Pictures.one([source], make)
	check(Pictures.tidy() == 1 and Array(DirAccess.get_files_at(Pictures.folder)).filter(func(f): return f.ends_with(".bin")).size() == 1, "old files stay")
	check(JSON.parse_string(FileAccess.get_file_as_string(Pictures.folder.path_join("packed.json"))).from == {source: FileAccess.get_md5(source)}, "nobody knows what it was made from")
	# When raw source files are stripped from a Web export, packed.json supplies the recorded MD5 so the packed .bin still loads.
	var raw_backup := FileAccess.get_file_as_bytes(source)
	DirAccess.remove_absolute(source)
	Pictures.packing = false
	asked[0] = 0
	var Grove := preload("res://addons/anka_world/planting/grove.gd")
	check(Grove.picture(source) != null, "stripped leaf bypassed the picture manifest")
	var stripped := Pictures.one([source], make)
	check(stripped != null and asked[0] == 0 and stripped.get_image().get_format() == Image.FORMAT_BPTC_RGBA, "packed.json MD5 fallback did not find packed .bin when raw source was stripped")
	# Switching Pictures.folder must invalidate the cached manifest rather than reusing the previous folder's hashes.
	var other_folder := work.path_join("pictures_empty")
	DirAccess.make_dir_recursive_absolute(other_folder)
	var prev_folder := Pictures.folder
	Pictures.folder = other_folder
	check(Pictures._source_md5(source) == "", "stale packed.json manifest survived folder switch")
	check(Pictures.one([source], func(): return null) == null, "held texture escaped its packed folder")
	var loose := Pictures.one([source + ".first"], func(): return pixels)
	check(loose != null and Pictures.one([source + ".other"], func(): return null) == null, "missing sources shared one empty digest")
	stripped = null
	for bad in ['{"from":{', JSON.stringify({"from": {source: 12}}), JSON.stringify({"from": {source: "wrong"}})]:
		Pictures.folder = prev_folder
		Pictures._source_md5(source)
		Pictures.folder = other_folder
		FileAccess.open(other_folder.path_join("packed.json"), FileAccess.WRITE).store_string(bad)
		check(Pictures._source_md5(source) == "", "invalid packed digest accepted")
	DirAccess.remove_absolute(other_folder.path_join("packed.json"))
	Pictures.folder = prev_folder
	check(Pictures._source_md5(source) != "", "valid manifest no longer found")
	check(Pictures.tidy() == 1 and Pictures._source_md5(source) != "", "tidy destroyed the only recorded source digest")
	var restore_f := FileAccess.open(source, FileAccess.WRITE)
	restore_f.store_buffer(raw_backup)
	restore_f.close()
	draw.call(Color.RED)
	check(Pictures._source_md5(source) == FileAccess.get_md5(source), "manifest overrode a changed raw source")
	Pictures.tidy()
	var changed := FileAccess.get_md5(source)
	DirAccess.remove_absolute(source)
	check(Pictures._source_md5(source) == changed, "tidy kept stale hashes")
	var readers: Array[Thread] = []
	for i in 4:
		var reader := Thread.new()
		reader.start(func():
			for j in 32:
				if Pictures._source_md5(source) != changed: return false
			return true)
		readers.append(reader)
	Pictures.tidy()
	for reader in readers: check(reader.wait_to_finish() == true, "parallel manifest lookup lost a source during tidy")
	draw.call(Color.RED)
	# A page puts a pack away as soon as all in it is read. Whoever asks again gets what is held, and nobody looks for the file.
	var packer := PCKPacker.new()
	packer.pck_start(work.path_join("leaves.pck"))
	packer.add_file("res://in_a_pack/scan.png", source)
	packer.flush()
	Pictures.packing = false
	check(ProjectSettings.load_resource_pack(work.path_join("leaves.pck")), "no pack")
	var from_pack := func():
		var image := Image.new()
		image.load_png_from_buffer(FileAccess.get_file_as_bytes("res://in_a_pack/scan.png"))
		return image
	var held := Pictures.one(["res://in_a_pack/scan.png"], from_pack)
	DirAccess.remove_absolute(work.path_join("leaves.pck"))
	check(held != null and Pictures.one(["res://in_a_pack/scan.png"], from_pack) == held, "it is read again though its pack is gone")
	# ATEX BC7 without mipmaps (for baked lightmaps) + Furnished._page() reading ATEX lightmaps cleanly.
	var lm_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	lm_img.fill(Color(0.6, 0.5, 0.4, 0.9))
	var lm_atex := Pictures.encode_image(lm_img, Image.COMPRESS_BPTC, false, false, "", false, false)
	check(not lm_atex.is_empty() and lm_atex[6] == 0 and lm_atex.decode_u32(12) == 64 * 64, "ATEX BC7 no-mipmap encoding wrong size/header")
	var lm_path := work.path_join("light0.png")
	var lf := FileAccess.open(lm_path, FileAccess.WRITE)
	lf.store_buffer(lm_atex)
	lf.close()
	var Furnished := preload("res://addons/anka_world/interior/furnished.gd")
	var furn := Furnished.new()
	var lm_tex: Texture2D = furn._page(lm_path)
	check(lm_tex != null and lm_tex.get_image() != null and not lm_tex.get_image().has_mipmaps() and lm_tex.get_image().get_format() == Image.FORMAT_BPTC_RGBA, "Furnished._page() did not load ATEX BC7 no-mipmap lightmap")
	furn.free()
	# A build packs the pictures of plants too, under the same names.
	var leaf_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	leaf_img.fill(Color(0.2, 0.5, 0.1, 1.0))
	leaf_img.generate_mipmaps()
	var leaf_path := work.path_join("leaf.bin")
	lf = FileAccess.open(leaf_path, FileAccess.WRITE)
	lf.store_buffer(Pictures.encode_image(leaf_img, Image.COMPRESS_BPTC))
	lf.close()
	var leaf: Texture2D = Grove.picture(leaf_path)
	check(leaf != null and leaf.get_image().get_format() == Image.FORMAT_BPTC_RGBA and leaf.get_image().has_mipmaps(), "a grove does not read a packed picture")
	lf = FileAccess.open(leaf_path, FileAccess.WRITE)
	lf.store_buffer(leaf_img.save_webp_to_buffer())
	lf.close()
	leaf = Grove.picture(leaf_path)
	check(leaf != null and leaf.get_image().has_mipmaps(), "a grove does not read a plain picture")
	if not failed: print("ANKA PICTURES OK")
	quit(int(failed))
