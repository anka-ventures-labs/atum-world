extends RefCounted
## Credited test fixture: exact shader text replacement pairs from anka-ventures-labs/novino
## (commit 8d5a894: game/place/shops.gd, walls.gd, mirror.gd, turf.gd, furniture.gd).
##
## Used for two checks:
## 1. Compatibility check: applying Novino's pairs to our current engine shaders must keep succeeding
##    until Novino switches to the new module settings.
## 2. Pixel-by-pixel reference comparison: renders produced by these runtime patches match renders
##    produced by the new engine settings.

const FRONTS_DIR := "res://addons/anka_world/fronts/"
const PAVING_SHADER := "res://addons/anka_world/paving/laid.gdshader"
const POOL_SHADER := "res://addons/anka_world/roadside/pool.gdshader"
const FAR_INC := "res://addons/anka_world/planting/far.gdshaderinc"

# From novino game/place/shops.gd (commit 8d5a894)
const SHOPS_CHANGES := [
	["#include \"../", "#include \"res://addons/anka_world/"],
	["	float joint = anka_wall_line(min(p.y, size.y - p.y), 0.014, pixel);", """	float on = world.x * 0.8 + world.z * 0.6;
	float field = anka_soft(vec2(on * 0.049, world.y * 0.083) + 19.0) * 0.55 + anka_soft(vec2(on * 0.23 + world.y * 0.05, world.y * 0.17) + 3.0) * 0.45;
	float bleached = smoothstep(0.5, 0.78, field), damp = smoothstep(0.5, 0.22, field) * mix(0.6, 1.0, age);
	color = mix(color, mix(vec3(dot(color, vec3(0.3, 0.6, 0.1))), color, 0.72) * 1.1 + 0.02, bleached * 0.25);
	color *= mix(vec3(1.0), vec3(0.93, 0.936, 0.925), damp);
	float joint = anka_wall_line(min(p.y, size.y - p.y), 0.014, pixel);"""],
	["mix(vec3(0.58, 0.57, 0.55), vec3(0.84, 0.82, 0.78), c / 0.6) : vec3(1.2, 1.19, 1.16)", "mix(vec3(0.76, 0.76, 0.74), vec3(0.93, 0.92, 0.89), c / 0.6) : vec3(1.1, 1.09, 1.07)"],
	["// Shop floors are deep, bright and full of shelves.", """
uniform float anka_front_trading = 0.0;
uniform float anka_front_shop_lamp = 0.0;

vec3 anka_shop_glass(vec4 tint) {
	float most = max(max(tint.r, tint.g), max(tint.b, 1e-3));
	return mix(vec3(1.0), tint.rgb / most, 0.12) * 0.86 * (1.0 - tint.a);
}

float anka_shop_tube(vec3 at, vec3 size, float seed, float wide) {
	float rows = max(floor(size.x / 1.9), 1.0), x = abs(fract(at.x / size.x * rows) - 0.5) * size.x / rows;
	float along = fract((at.z - 0.5) / 2.1);
	return smoothstep(wide + 0.02, wide, x) * step(along, 0.57) * step(0.5, at.z);
}

vec3 anka_shop_floor(vec3 at, vec3 d, vec3 size, vec3 light, vec3 lamp, float seed) {
	float slope = max(-d.y, 0.02), flat_ = max(length(d), 1e-3);
	float back = 0.035 + 0.5 * pow(1.0 - clamp(slope / flat_, 0.0, 1.0), 4.0);
	vec3 up = at + vec3(d.x, slope, d.z) * (size.y - 0.05) / slope;
	vec3 seen = up.z < size.z ? lamp * (0.45 + 9.0 * anka_shop_tube(up, size, seed, 0.09)) : light * 0.34;
	return seen * back;
}

// Shop floors are deep, bright and full of shelves."""],
	["(on ? anka_shop_lamp(int(kind), seed) * anka_front_lamp *", "(on ? anka_shop_lamp(int(kind), seed) * max(anka_front_lamp, anka_front_shop_lamp) *"],
	["on ? anka_shop_lamp(int(kind), seed) * anka_front_lamp : vec3(0.0)", "on ? anka_shop_lamp(int(kind), seed) * max(anka_front_lamp, anka_front_shop_lamp) : vec3(0.0)"],
	["size.y >= 2.9) return vec3(0.5) * light *", "size.y >= 2.9) return lamp_ * 7.0 * anka_shop_tube(at, size, seed, 0.06) + vec3(0.5) * light *"],
	["min(fract(at.x / 0.4), fract(at.z / 0.4)))) * light * under;", "min(fract(at.x / 0.4), fract(at.z / 0.4)))) * light * under + anka_shop_floor(at, d, size, light, lamp_, seed) * under;"],
	["tone = mix(tone, vec3(0.06), hole * 0.6);", "tone = mix(tone, vec3(0.06), hole * 0.22);"],
	["max((t == tz ? level : aside) + 0.7, 0.0)", "max((t == tz ? level : aside) - 0.4, 0.0)"],
	["max(level + 0.5, 0.0)", "max(level - 0.5, 0.0)"],
	["max(level - 1.0, 0.0)", "max(level - 1.7, 0.0)"],
]

const SHOPS_DULL := ["40.0) * f * 0.25 +", "40.0) * f * 0.25 * step(0.001, SPECULAR_AMOUNT) +"]

const SHOPS_PANES := {
	"cell": [
		["room * anka_through(tint)", "room * (t4.w > 7.0 ? anka_shop_glass(tint) : anka_through(tint))"],
		["vec3 room = t4.w", "if (t6.z > 1.35) share = max(share, anka_front_trading);\n		vec3 room = t4.w"],
		SHOPS_DULL,
	],
	"shell": [
		["room * anka_through(tint)", "room * (t[4].w > 7.0 ? anka_shop_glass(tint) : anka_through(tint))"],
		["vec3 room = t[4].w", "if (t[6].z > 1.35) share = max(share, anka_front_trading);\n					vec3 room = t[4].w"],
		SHOPS_DULL,
	],
}

# From novino game/place/walls.gd (commit 8d5a894)
const WALLS_RULE := "distance(foot.xz, MAIN_CAM_INV_VIEW_MATRIX[3].xz) <= (shade ? anka_front_shade : anka_front_near)"

const WALLS_OCCLUSION := {
	"cell": [
		["METALLIC = 1.0;", "METALLIC = 1.0;\n		AO = clamp(mirror / max(tint.a, 1e-3), 0.0, 1.0);"],
	],
	"shell": [
		["metal = 1.0 - frame;", "metal = 1.0 - frame;\n					shade *= mix(clamp(mirror / max(tint.a, 1e-3), 0.0, 1.0), 1.0, frame);"],
	],
}

const WALLS_SHADE_ANCHORS := {
	"cell": ["AO *= anka_field_wall(v_world, (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz).x;"],
	"shell": ["AO *= anka_field_wall(world, wall_out).x;"],
}

const WALLS_FLAT := [
	["void vertex() {", "uniform bool novino_flat = false;\nvoid vertex() {"],
	[WALLS_RULE, "(" + WALLS_RULE + ") != novino_flat"],
	["if (HAS_ROOMS && back != 3 && pixel < 2.6)", "if (!novino_flat && HAS_ROOMS && back != 3 && pixel < 2.6)"],
	["if (!glass && !inside) color *=", "if (!novino_flat && !glass && !inside) color *="],
]

# From novino game/place/mirror.gd wet_street() (commit 8d5a894), with optional novino_cars omitted when cars == 0.
const MIRROR_WET_STREET_HEAD := [
	["#include \"../", "#include \"res://addons/anka_world/"],
	["#include \"wear.gdshaderinc\"", "#include \"res://addons/anka_world/paving/wear.gdshaderinc\"\n#include \"res://tests/fixtures/novino_mirror.gdshaderinc\""],
	["	float shine = 0.35;", "	float shine = 0.35;\n	vec2 water = vec2(0.0);"],
	["		vec2 water = anka_wet_water(", "		water = anka_wet_water("],
]

const MIRROR_WET_STREET_BODY := [
	["	SPECULAR = shine;", """	SPECULAR = shine;
	if (mirror_on > 0.5 && !upright && water.x > 0.01) {
		vec3 way = normalize(CAMERA_POSITION_WORLD - at);
		float still_ = smoothstep(0.1, 0.8, water.y);
		vec3 lies = normalize(vec3(slope.x * 0.06, 1.0, slope.y * 0.06));
		float dice_ = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		float back = 0.02 + 0.98 * pow(1.0 - clamp(dot(lies, way), 0.0, 1.0), 5.0);
		back = mix(min(back, 0.45) * 0.8, back, still_) * smoothstep(0.05, 0.3, water.x);
		EMISSION = mirror_seen(lies, way, mix(0.13, 0.012, still_), dice_, VIEW_MATRIX, PROJECTION_MATRIX) * back;
		ALBEDO *= 1.0 - back;
		SPECULAR = shine * 0.25;
		ROUGHNESS = max(ROUGHNESS, 0.3);
	}"""],
]

# Anchors checked by novino game/place/turf.gd GROUND and furniture.gd pool() (commit 8d5a894)
const TURF_PAVING_ANCHORS := [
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
]

const POOL_ANCHOR := "MODEL_MATRIX[3].xyz, eye)); }"

# Anchors checked by novino game/place/turf.gd ROUND (commit 445a1a4)
const TURF_FAR_ROUND_ANCHORS := [
	"varying float street;",
	"		picture = abs(dot(own, right)) > 0.7071 ? 0.0 : 1.0;\n		if (dot(own, right) + dot(vec3(to_z.x, 0.0, to_z.z) / broad, right) < 0.0) { at.x = 1.0 - at.x; right = -right; }",
	"		picture = 2.0;",
	"	vec4 dice = anka_plant_dice(root);",
	"	vec4 leaf = texture(map, UV);",
	"texture(faces, UV)",
	"right * n.x + up * n.y + out_ * (n.z",
]


static func change(code: String, pairs: Array) -> String:
	for pair in pairs:
		if not code.contains(pair[0]):
			return ""
		code = code.replace(pair[0], pair[1])
	return code


## Build a patched Fronts shader (cell or shell) using Novino's exact shops.gd + walls.gd replacements.
static func fronts_shader(name: String, more := []) -> Shader:
	var shared := change(FileAccess.get_file_as_string(FRONTS_DIR + "front.gdshaderinc"), SHOPS_CHANGES)
	if shared.is_empty():
		return null
	var pairs: Array = SHOPS_PANES[name] + [["#include \"front.gdshaderinc\"", shared], ["#include \"../", "#include \"res://addons/anka_world/"]] + more
	var code := change(FileAccess.get_file_as_string(FRONTS_DIR + name + ".gdshader"), pairs)
	if code.is_empty():
		return null
	var out := Shader.new()
	out.code = code
	return out


## Build a patched Paving shader using Novino's exact mirror.gd wet_street() replacements.
static func wet_street_shader(from: Shader) -> Shader:
	var code := change(from.code, MIRROR_WET_STREET_HEAD + MIRROR_WET_STREET_BODY)
	if code.is_empty():
		return null
	var out := Shader.new()
	out.code = code
	return out


## Verify that every single replacement anchor Novino relies on still matches our current engine shaders.
## Returns an empty Array when all anchors match, or a list of failure strings.
static func verify_anchors() -> Array[String]:
	var errors: Array[String] = []
	var front_inc := FileAccess.get_file_as_string(FRONTS_DIR + "front.gdshaderinc")
	for pair in SHOPS_CHANGES:
		if not front_inc.contains(pair[0]):
			errors.append("front.gdshaderinc missing: " + str(pair[0]).left(80))
	for name in ["cell", "shell"]:
		var text := FileAccess.get_file_as_string(FRONTS_DIR + name + ".gdshader")
		for pair in SHOPS_PANES[name]:
			if not text.contains(pair[0]):
				errors.append("%s.gdshader missing: %s" % [name, str(pair[0]).left(80)])
		for pair in WALLS_OCCLUSION[name]:
			if not text.contains(pair[0]):
				errors.append("%s.gdshader missing: %s" % [name, str(pair[0]).left(80)])
		for anchor in WALLS_SHADE_ANCHORS[name]:
			if not text.contains(anchor):
				errors.append("%s.gdshader missing shade anchor: %s" % [name, anchor])
		if not text.contains("shader_type spatial;") or not text.contains("render_mode"):
			errors.append("%s.gdshader missing header anchor" % name)
	var shell_text := FileAccess.get_file_as_string(FRONTS_DIR + "shell.gdshader")
	for pair in WALLS_FLAT:
		if not shell_text.contains(pair[0]):
			errors.append("shell.gdshader missing flat anchor: " + str(pair[0]).left(80))
	var laid_text := FileAccess.get_file_as_string(PAVING_SHADER)
	for pair in MIRROR_WET_STREET_HEAD + MIRROR_WET_STREET_BODY:
		if not laid_text.contains(pair[0]):
			errors.append("laid.gdshader missing mirror anchor: " + str(pair[0]).left(80))
	for anchor in TURF_PAVING_ANCHORS:
		if not laid_text.contains(anchor):
			errors.append("laid.gdshader missing turf anchor: " + anchor.left(80))
	var pool_text := FileAccess.get_file_as_string(POOL_SHADER)
	if not pool_text.contains(POOL_ANCHOR):
		errors.append("pool.gdshader missing anchor: " + POOL_ANCHOR)
	var far_text := FileAccess.get_file_as_string(FAR_INC)
	for anchor in TURF_FAR_ROUND_ANCHORS:
		if not far_text.contains(anchor):
			errors.append("far.gdshaderinc missing ROUND anchor: " + anchor.left(80))
	return errors
