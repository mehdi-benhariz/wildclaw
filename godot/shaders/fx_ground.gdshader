shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Everything that lies on the ground. mode 0: warning, 1: burning ground, 2: scar (texture), 3: rune circle, 4: warning along a dash, 5: soft shadow under a beast.
#include "ground_height.gdshaderinc"
uniform int mode;
uniform bool conform = true;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool real;       // ice: the scar shows a photo through its shape
uniform bool molten;      // heat shows as molten rock
uniform sampler2D photo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 look; // progress, alpha, turn, spare
varying vec2 p; varying vec2 wxz;
void vertex() {
	p = VERTEX.xz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wxz = w.xz;
	if (conform) { w.y = ground_at(w.xz) + 0.07 + 0.02 * float(mode == 0 || mode == 4); }
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}
vec2 spin(vec2 v, float a) { return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)); }
void fragment() {
	float r = length(p); float k = look.x; vec3 c = tint.rgb; float a = 0.0;
	float n = texture(noise, wxz * 0.23 + vec2(0.0, TIME * 0.06)).r; float n2 = texture(noise, wxz * 0.5 - vec2(TIME * 0.1, 0.0)).g;
	if (mode == 0 || mode == 4) {
		float rim = smoothstep(0.93, 0.97, r) * (1.0 - smoothstep(0.98, 1.0, r));
		float front = smoothstep(k - 0.12, k, r) * (1.0 - step(k, r));
		float inner = 1.0 - step(k, r);
		float pattern = mode == 0 ? texture(tex, spin(p, TIME * 0.7) * 0.5 / 0.94 + 0.5).a * (1.0 - step(0.93, r)) : smoothstep(0.45, 0.6, fract(p.y * 3.0 + abs(p.x) * 1.2 - TIME * 2.2)) * inner * 0.6;
		a = rim * 0.8 + front * 0.45 + inner * 0.1 + pattern * (0.15 + 0.35 * k);
		c = mix(c, vec3(1.0, 0.85, 0.7), rim * 0.12 + front * 0.15 * k) * (1.0 + 0.3 * k);
		a *= 0.8 + 0.2 * sin(TIME * (8.0 + 22.0 * k)) * k;
	} else if (mode == 1) {
		float body = 1.0 - smoothstep(0.55, 1.0, r + (n - 0.5) * 0.8);
		// Molten rock from a photo, glowing through a black crust.
		vec4 lava = texture(photo, wxz * 0.3 + (n - 0.5) * 0.1 + TIME * 0.015);
		float hot = smoothstep(0.42, 0.68, lava.a * 0.55 + n2 * 0.55) * body;
		vec3 melt = mix(c * (0.4 + lava.a * 1.6), lava.rgb * (0.7 + lava.a * 2.4), smoothstep(0.0, 0.3, c.r - c.b));
		c = mix(lava.rgb * 0.12, melt, hot); a = body * mix(0.8, 1.0, hot);
	} else if (mode == 2) {
		vec4 t = texture(tex, spin(p, look.z) * 0.5 + 0.5);
		if (real) { float ice = texture(photo, wxz * 0.35).g; t.rgb = mix(vec3(0.16, 0.36, 0.46), vec3(0.88, 0.96, 1.0), smoothstep(0.1, 0.8, ice)); t.a = smoothstep(0.0, 0.7, t.a + (1.0 - smoothstep(0.4, 0.95, r + (n - 0.5) * 0.5)) * 0.55); }
		// `progress` is leftover heat: the scar glows, then cools.
		vec4 lava = molten ? texture(photo, wxz * 0.3) : vec4(tint.rgb, 0.4);
		c = mix(t.rgb, molten ? lava.rgb * (0.5 + lava.a * 2.4) : tint.rgb * 2.0, clamp(k * smoothstep(0.35, 0.9, t.a) * smoothstep(0.35, 0.7, n2 + k * 0.4), 0.0, 1.0)); a = t.a * step(r, 1.0);
	} else if (mode == 5) { c = vec3(0.0); a = pow(max(0.0, 1.0 - r), 1.3) * 0.75;
	} else {
		float t = texture(tex, spin(p, look.z) * 0.5 + 0.5).a;
		a = t * step(r, 1.0) * smoothstep(r - 0.1, r, k * 1.1) + (1.0 - smoothstep(0.0, 1.0, r)) * 0.12; c = c * 1.5 + vec3(t * t * 0.5);
	}
	ALBEDO = c; ALPHA = clamp(a * look.y, 0.0, 1.0);
}
