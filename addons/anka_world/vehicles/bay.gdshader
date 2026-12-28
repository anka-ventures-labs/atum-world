shader_type spatial;
#include "../dressing/bent.gdshaderinc"

// Follow the car's crush and interpolation. No exterior sheet creases
// on a casting, and the bonnet's upward fold should leave the bay behind.
void vertex() {
	if (bends) {
		vec3 by = bent_by(VERTEX).xyz;
		by.y = clamp(by.y, -.035, mix(.16, .055, smoothstep(.45,.82,VERTEX.y)));
		VERTEX += by;
	}
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) c = pow(c, vec3(2.2));
	ALBEDO = c;
	METALLIC = COLOR.a;
	ROUGHNESS = mix(.79, .33, COLOR.a);
}
