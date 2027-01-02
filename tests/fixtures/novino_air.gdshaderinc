// Credited test fixture copied from anka-ventures-labs/novino (commit 8d5a894), game/place/air.gdshaderinc.
#include "res://addons/anka_world/lighting/sky.gdshaderinc"
uniform vec3 balance = vec3(1.0);
uniform vec3 city = vec3(0.0);
uniform vec2 city_way = vec2(-0.94, -0.34);
uniform vec3 dusk = vec3(0.0);

vec3 novino_air(vec3 view) {
	float low = max(view.y, 0.0);
	float toward = 0.55 + 0.45 * dot(normalize(view.xz + 1e-5), city_way);
	vec3 c = city * (exp(-low * 5.5) * toward + 0.07) * step(0.0, view.y);
	if (dusk.b > 0.0 && view.y >= 0.0) {
		float west = 0.5 + 0.5 * dot(normalize(view.xz + 1e-5), normalize(anka_sun_dir.xz + 1e-5));
		vec3 band = vec3(1.05, 0.62, 0.55) * dusk.b * exp(-low * 9.0) * west * west;
		c += dusk * (0.75 + 0.75 * exp(-low * 2.5)) * (0.6 + 0.4 * west) + band;
	}
	return c;
}
