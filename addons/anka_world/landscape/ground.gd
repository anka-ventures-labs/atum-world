extends RefCounted
## The material of open ground: ground.gdshader with the scans of environment/scanned.gd and the photograph of tools/landscape/colour.py.
##
##   land.material = Ground.surface(scans, load("res://data/ground.webp"), Rect2(-1100, -2400, 3500, 4800), {"plants": "grass_ground", "soil": "dry_ground_rocks", "rock": "rock_face_03", "cliff": "aerial_rocks_02"})
##
## A fifth, "litter", is what lies below trees, where below() says that they stand and in the colour that its picture has there: {"litter": "forest_leaves_04"}. Without it the ground there is like that around.

const Look := preload("ground.gdshader")
const Pictures := preload("../pictures.gd")
static var _means := {}


static func _scan_textures(scans: RefCounted, name: String) -> Array:
	if scans.has_method("picture"):
		return [scans.picture(name, "diff"), scans.picture(name, "nor_gl")]
	var scan: StandardMaterial3D = scans.surface(name)
	return [scan.albedo_texture, scan.normal_texture]


static func surface(scans: RefCounted, photo: Texture2D, frame: Rect2, names: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Look
	mat.set_shader_parameter("photo", photo)
	mat.set_shader_parameter("photo_frame", Vector4(frame.position.x, frame.position.y, 1.0 / frame.size.x, 1.0 / frame.size.y))
	var sizes := Vector4.ZERO
	var part := 0
	for kind in ["plants", "soil", "rock", "cliff"]:
		var pair := _scan_textures(scans, names[kind])
		mat.set_shader_parameter(kind, pair[0])
		mat.set_shader_parameter(kind + "_relief", pair[1])
		mat.set_shader_parameter(kind + "_mean", mean(pair[0]))
		sizes[part] = scans.rows[names[kind]].metres[0]
		part += 1
	mat.set_shader_parameter("sizes", sizes)
	if names.has("litter"):
		var pair := _scan_textures(scans, names.litter)
		mat.set_shader_parameter("litter", pair[0])
		mat.set_shader_parameter("litter_relief", pair[1])
		mat.set_shader_parameter("litter_mean", mean(pair[0]))
		mat.set_shader_parameter("litter_size", scans.rows[names.litter].metres[0])
	return mat


## What the ground is like under trees, floor.webp of tools/landscape/growth.py, on the ground `frame`. `shade`: metres to which the sun's shade is drawn.
static func below(mat: ShaderMaterial, picture: Texture2D, frame: Rect2, shade := 100.0) -> void:
	mat.set_shader_parameter("below", picture)
	mat.set_shader_parameter("below_frame", Vector4(frame.position.x, frame.position.y, 1.0 / frame.size.x, 1.0 / frame.size.y))
	mat.set_shader_parameter("below_to", shade)


## A picture made by the tools: as Godot has imported it, a GPU-packed ATEX beside or in place of it, or straight from its file.
static func picture(path: String) -> Texture2D:
	if ResourceLoader.exists(path) and _imported(path):
		var kept: Texture2D = load(path)
		# There may be one for other graphics cards only.
		if kept: return kept
	var packed_path := path.get_basename() + ".atex"
	if FileAccess.file_exists(packed_path) and Pictures.supported_packed_file(packed_path):
		var packed := Pictures.load_texture(packed_path)
		if packed: return packed
	return Pictures.load_texture(path)


# Word beside a picture tells how Godot is to keep it, and where once it has. Only the word goes into Git, so in a fresh copy nothing lies there yet.
static func _imported(path: String) -> bool:
	var told := ConfigFile.new()
	if told.load(path + ".import") != OK: return true
	return Array(told.get_section_keys("remap")).any(func(key): return key.begins_with("path") and FileAccess.file_exists(told.get_value("remap", key)))


## The mean colour of a picture, linear.
static func mean(picture: Texture2D) -> Vector3:
	if picture == null: return Vector3(0.18, 0.18, 0.18)
	# Every stretch of a road has a ground of the same scans.
	if _means.has(picture.get_rid()): return _means[picture.get_rid()]
	_means[picture.get_rid()] = _mean(picture)
	return _means[picture.get_rid()]


static func _mean(picture: Texture2D) -> Vector3:
	var image := picture.get_image()
	if image.is_compressed(): image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGB8)
	image.srgb_to_linear()
	image.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	var c := image.get_pixel(0, 0)
	return Vector3(c.r, c.g, c.b).max(Vector3.ONE * 0.003)
