extends RefCounted
## Credited test fixture: exact shader search anchors from anka-ventures-labs/novino
## (commit 8d5a894: game/place/shade.gd, walls.gd, furniture.gd, turf.gd).
##
## Ensures released Novino's runtime shader patchers continue to match character-for-character
## until Novino switches to Atum World's built-in settings.

const FIELD_INC := "res://addons/anka_world/environment/field.gdshaderinc"
const FRONT_INC := "res://addons/anka_world/fronts/front.gdshaderinc"
const CELL_SHADER := "res://addons/anka_world/fronts/cell.gdshader"
const SHELL_SHADER := "res://addons/anka_world/fronts/shell.gdshader"
const POOL_SHADER := "res://addons/anka_world/roadside/pool.gdshader"
const WARE_SHADER := "res://addons/anka_world/roadside/ware.gdshader"
const LAID_SHADER := "res://addons/anka_world/paving/laid.gdshader"
const VEG_INC := "res://addons/anka_world/vegetation/vegetation.gdshaderinc"
const SWAY_INC := "res://addons/anka_world/planting/sway.gdshaderinc"
const LEAF_SHADER := "res://addons/anka_world/planting/leaf.gdshader"
const FAR_INC := "res://addons/anka_world/planting/far.gdshaderinc"
const STEM_SHADER := "res://addons/anka_world/planting/stem.gdshader"
const LAWN_INC := "res://addons/anka_world/planting/lawn.gdshaderinc"

const ANCHORS := {
	FIELD_INC: [
		"uniform sampler2D anka_field_near :",
		"// How much of the answer at this place comes from each level.",
		"		field = mix(field, near, reach.x);\n	}\n	return field;",
		"	field.x = mix(field.x, min(field.x / anka_field_foot, 1.0), side);\n	float over = mix(max(field.z, 0.5), mix(2.5, 0.6, smoothstep(0.2, 0.6, field.x)), side);\n	float lift = clamp((world.y - field.w) / over, 0.0, 1.0);\n	return vec2(mix(field.x, 1.0, lift * lift), mix(field.y, 1.0, lift));\n}\n\n// The same for a tall plain wall",
	],
	FRONT_INC: [
		"vec3(u, v, float(scene * 2 + i / 2 + 2 * anka_front_guests_kinds * (((beside >> (i / 2)) & 1) % anka_front_guests_sets)))",
		"clamp(who, 0.01, 0.99)) / vec2(6.0, 2.0)",
		"	return lamp.rgb * lamp.a * anka_front_show * step(d, w) * wide / w;",
	],
	CELL_SHADER: [
		"AO *= anka_field_wall(v_world, (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz).x;",
		"METALLIC = 1.0;",
		"EMISSION = lamp.rgb * lamp.a * anka_front_show;",
	],
	SHELL_SHADER: [
		"AO *= anka_field_wall(world, wall_out).x;",
		"metal = 1.0 - frame;",
	],
	POOL_SHADER: [
		"MODEL_MATRIX[3].xyz, eye)); }",
	],
	WARE_SHADER: [
		"varying vec3 at;",
		"	if (a < 0.02) {\n		ALBEDO = vec3(0.6);",
		"		ROUGHNESS = clamp(a + 0.15 * low, 0.2, 1.0);",
	],
	LAID_SHADER: [
		"uniform vec4 grain[ROWS];",
		"	if (r > 254) {",
		"float inner = min(lie.g * 6.4 - split.x, lie.b * 8.0 - split.y);",
		"		anka_wet_look(water, colour, rough, shine);",
		"	float bearing = texture(land, where).g * PI;",
		"	float shine = 0.35;",
		"	vec2 slope;\n",
		"AO = anka_field(at).x;",
		"		vec3 n = normalize(vec3(slope.x * show, 1.0, slope.y * show));",
		"	float rough = mix(look[r].x, look[r].y, t);",
	],
	VEG_INC: [
		"float anka_dither(vec2 pixel) {",
		"return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));",
	],
	SWAY_INC: [
		"	float d = anka_dither(pixel);\n	return share.x",
	],
	LEAF_SHADER: [
		"tint = mix(vec3(0.86, 0.9, 0.84), vec3(1.14, 1.08, 1.02), dice.x) * mix(0.9, 1.08, dice.y);",
		"SPECULAR = shine * open * open *",
		"	BACKLIGHT = colour * through * mix(0.4, 1.5, open) * thin;",
		"	EMISSION += anka_through_leaves(colour,",
		"	AO = open * street;",
		"	ALPHA_SCISSOR_THRESHOLD = cutoff;",
		"	vec4 leaf = texture(map, UV);",
		"	vec3 colour = leaf.rgb * tint * mix(0.72, 1.1, open);",
		"	AO_LIGHT_AFFECT = 0.15;",
		"	float smaller = max(ANKA_SMALLER(map, UV), 0.0);",
		"	// NORMAL is already that of the crown.",
		"	float thin = 1.0;",
		"		vec2 lean = (slope.rg * 2.0 - 1.0) * tilt;",
		"	ROUGHNESS = rough;",
		"varying vec3 at;",
		"	VERTEX = anka_bend(VERTEX,",
		"	float open = clamp(sky, 0.0, 1.0);",
		"	ALBEDO = colour;\n	// A smaller copy",
		"	SPECULAR = shine",
		"	tint *= hue;",
	],
	FAR_INC: [
		"varying float street;",
		"		picture = abs(dot(own, right)) > 0.7071 ? 0.0 : 1.0;\n		if (dot(own, right) + dot(vec3(to_z.x, 0.0, to_z.z) / broad, right) < 0.0) { at.x = 1.0 - at.x; right = -right; }",
		"		picture = 2.0;",
		"	vec4 dice = anka_plant_dice(root);",
		"tint = mix(vec3(0.86, 0.9, 0.84), vec3(1.14, 1.08, 1.02), dice.x) * mix(0.9, 1.08, dice.y);",
		"	BACKLIGHT = ALBEDO * passes;",
		"	EMISSION += anka_through_leaves(ALBEDO,",
		"	ALPHA_SCISSOR_THRESHOLD = 0.4;",
		"	vec4 leaf = texture(map, UV);",
		"texture(faces, UV)",
		"right * n.x + up * n.y + out_ * (n.z",
		"	ALBEDO = leaf.rgb * mix(vec3(1.0), tint, green);",
		"	AO = street;",
		"	tint *= hue;",
	],
	STEM_SHADER: [
		"	vec3 colour = tone * (0.35 + 1.3 * got.b);",
		"colour *= 1.0 - 0.38 * near *",
	],
	LAWN_INC: [
		"uniform float spacing = 0.14;",
		"	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + vec3(0.0, 1e-4, 1e-4));\n	BACKLIGHT = green",
		"vec3 green = colour * tips * got.rgb / max(mean, vec3(0.01));",
		"	NORMAL = normalize(vec3(blade.x * 0.5, 1.0, blade.z * 0.5));",
		"colour = mix(colour, colour * vec3(1.5, 1.2, 1.1), dry * dry * left);",
		"0.24 * (k.y - 0.5)",
		"	colour *= anka_lawn_tint(root, tinge,",
		"	AO = sees;",
		"	ROUGHNESS = 0.9;",
	],
}


static func verify_anchors(override_path := "", override_text := "") -> Array[String]:
	var errors: Array[String] = []
	for path: String in ANCHORS:
		var text: String = override_text if path == override_path else FileAccess.get_file_as_string(path)
		for needle: String in ANCHORS[path]:
			if not text.contains(needle):
				errors.append("%s missing anchor: %s" % [path, needle.left(80)])
	return errors


static func pool_patched() -> Shader:
	var src := FileAccess.get_file_as_string(POOL_SHADER)
	var line := "MODEL_MATRIX[3].xyz, eye)); }"
	if not src.contains(line):
		return null
	var out := Shader.new()
	out.code = src.replace(line, "MODEL_MATRIX[3].xyz, eye)); if (share <= 0.0) VERTEX = vec3(0.0); }")
	return out
