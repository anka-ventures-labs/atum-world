shader_type spatial;
render_mode diffuse_lambert, shadows_disabled;
// Far tree lines, windbreaks and village groves in one MultiMeshInstance3D draw call.
#define ANKA_SKY_NO_CLOUDS
#include "res://addons/anka_world/lighting/sky.gdshaderinc"

varying float anka_tr_height;
varying vec3 anka_tr_world;

float anka_tr_hash(vec2 q) {
	vec3 p = fract(vec3(q.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	anka_tr_height = clamp(VERTEX.y, 0.0, 1.0);
	anka_tr_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float shade = mix(0.52, 1.12, anka_tr_height);
	float mottle = 0.88 + 0.24 * anka_tr_hash(floor(anka_tr_world.xz * 0.45));
	ALBEDO = clamp(COLOR.rgb * shade * mottle, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.94;
	SPECULAR = 0.12;
	FOG = anka_distance((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz, length(VERTEX));
}
