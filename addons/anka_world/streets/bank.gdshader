shader_type spatial;
render_mode cull_back, diffuse_lambert;
// Sees to OUTPUT_IS_SRGB itself: display/simple_files.gd of the engine is to leave it alone.
#include "res://addons/anka_world/roomlight/roomlight.gdshaderinc"
// Bare earth that stands steep: a bank, a bluff, the side of a cutting. COLOR is what an aerial photograph saw, rain has cut runnels straight down into it, and harder layers stand out a little. `wall` of 1: a wall of plain concrete instead.
uniform sampler2D grain : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;     // a scan of grit, `metres` across
uniform float metres = 1.1;
uniform float mean = .17;                   // of the scan, in linear light
uniform float runnels = 1.;
uniform float wall = 0.;
varying vec3 p;
varying vec3 up;

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 seen_as_light(vec4 c) { return to_linear(c.rgb); }
vec3 as_asked(vec3 c) { return to_srgb(c); }
#else
vec3 seen_as_light(vec4 c) { return c.rgb; }
vec3 as_asked(vec3 c) { return c; }
#endif

float dice(vec2 q) { return fract(sin(dot(q, vec2(12.99, 78.23)))*43758.5); }
float soft(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f*f*(3.-2.*f);
	return mix(mix(dice(i), dice(i+vec2(1., 0.)), f.x), mix(dice(i+vec2(0., 1.)), dice(i+vec2(1.)), f.x), f.y);
}

void vertex() {
	p = VERTEX;
	up = NORMAL;
}

void fragment() {
	vec3 n = normalize(up);
	float steep = smoothstep(.25, .65, 1.-n.y);
	// Along the slope, whichever way it looks: runnels go down and layers go along.
	vec2 way = normalize(vec2(-n.z, n.x)+vec2(1e-4, 0.));
	float along = dot(p.xz, way);
	vec2 side = vec2(along, p.y);
	float a = seen_as_light(texture(grain, p.xz/metres)).g, b = seen_as_light(texture(grain, side/metres)).g;
	float fine = mix(a, b, steep)/mean;
	float broad = mix(soft(p.xz*.45), soft(side*vec2(.35, .7)), steep);
	vec3 c = COLOR.rgb;
	float hollow = 0.;
	if (wall > .5) {
		// Boards of the formwork, and rain that ran down from the top.
		c *= .9+.2*broad;
		c *= 1.-.22*smoothstep(.5, .95, soft(side*vec2(2.2, .12)));
		c *= mix(1., fine, .18);
	} else {
		float worn = soft(side*vec2(1.1, .10)+vec2(broad*1.3, 0.))*.65+soft(side*vec2(3.1, .22)+7.)*.35;
		hollow = steep*runnels*smoothstep(.42, .8, worn);
		float layer = steep*(soft(vec2(along*.04, p.y*1.3))-.5);
		c *= (1.-.42*hollow)*(1.+.24*layer)*(.82+.36*broad);
		c *= mix(1., fine, .75);
	}
	ALBEDO = as_asked(clamp(c, 0., 1.));
	ROUGHNESS = .97;
	SPECULAR = .1;
}
