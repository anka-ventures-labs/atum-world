shader_type spatial;
// The painted front of a house in a row, by tools/houses/row.py `painted`: one draw for every house of a street.
//
// UV      metres along the face and up
// UV2     for a wall: metres over its foot and metres below the ledge that sheds rain on it, each plus 1. 0: not known
// COLOR   rg: where its paint lies in `palette`. b: what it is rendered with, 0 smooth paint, 0.5 stucco, 1 boards. a: the house's seed
//
// Stucco takes its grain from a scanned surface, boards are laid by rule, 115 mm each. What rain and years do to paint is
// said in wall.gdshaderinc, as for every other wall.
#include "wall.gdshaderinc"

uniform sampler2D palette : source_color, filter_nearest, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// The scan's size in metres, and the mean of its own colour, so that paint keeps the colour it was given.
uniform float metres = 1.8;
uniform vec3 mean_colour : source_color = vec3(0.8);
uniform float board = 0.115;
// 0 fresh paint, 1 a house that has not seen a painter in thirty years.
uniform float age : hint_range(0.0, 1.0) = 0.55;

varying vec4 paint;

void vertex() {
	paint = COLOR;
	// A wall stands upright: its layout runs level to the right as seen from outside, and up.
	vec3 level = cross(vec3(0.0, 1.0, 0.0), NORMAL);
	TANGENT = length(level) > 0.01 ? normalize(level) : vec3(1.0, 0.0, 0.0);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec3 colour = texture(palette, paint.rg).rgb;
	float skin = paint.b;
	float seed = paint.a;
	vec3 normal = vec3(0.5, 0.5, 1.0);
	float rough = 0.62;
	float shade = 1.0;
	if (skin > 0.75) {
		// Boards that lap: each leans out towards its foot and shades the top of the one below.
		float v = UV.y / board;
		float fine = clamp(1.0 - fwidth(v) * 1.6, 0.0, 1.0);
		float f = fract(v);
		normal.y = 0.5 - 0.06 * fine;
		shade = 1.0 - 0.5 * fine * smoothstep(0.84, 0.99, f);
		shade *= 1.0 + 0.05 * fine * (anka_wall_hash(vec2(floor(v), seed * 91.0)) - 0.5);
		// Butt joints, a board being some four metres long.
		float joint = fract(UV.x / 3.9 + anka_wall_hash(vec2(floor(v), 7.0)));
		shade *= 1.0 - 0.3 * fine * (1.0 - smoothstep(0.0, 0.0012, joint));
		rough = 0.5;
	} else if (skin > 0.25) {
		vec2 at = UV / metres + seed * 3.7;
		vec3 scan = texture(relief, at).rgb;
		normal = mix(normal, scan, 0.85);
		colour *= mix(vec3(1.0), texture(grain, at).rgb / max(mean_colour, vec3(0.05)), 0.55);
		rough = 0.86;
	} else {
		colour *= 0.97 + 0.06 * anka_wall_noise(UV * 7.0 + seed * 13.0);
	}
	float occlusion = 1.0;
	if (UV2.x > 0.5) {
		float foot = UV2.x - 1.0;
		float drop = UV2.y - 1.0;
		float streak = anka_wall_runoff(vec4(UV.x, 40.0 - drop, 1.0, 40.0), seed) * age;
		float splash = anka_wall_foot(foot, UV.x, seed, 0.5) * age;
		rough += anka_wall_age(colour, streak, splash, 0.0);
		// Large, soft stains: no wall is one colour from end to end.
		colour *= 1.0 - 0.1 * age * anka_wall_noise(UV * 0.6 + seed * 29.0);
		// Under a sill or a cornice less of the sky is seen.
		occlusion = 1.0 - 0.42 * exp(-drop / 0.22);
	}
	ALBEDO = colour * shade;
	NORMAL_MAP = normal;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	SPECULAR = 0.3;
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.35;
}
