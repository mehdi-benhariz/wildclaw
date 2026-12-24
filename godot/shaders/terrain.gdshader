shader_type spatial;
render_mode specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D g0 : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D g1 : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D g2 : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D g3 : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D n0 : filter_linear_mipmap; uniform sampler2D n1 : filter_linear_mipmap;
uniform sampler2D n2 : filter_linear_mipmap; uniform sampler2D n3 : filter_linear_mipmap;
uniform vec4 tiles; uniform vec3 meadow_tint;
varying vec3 wp; varying vec3 wn; varying vec4 splat;
void vertex() { wp = VERTEX; wn = NORMAL; splat = CUSTOM0; }
vec2 rot(vec2 p) { return vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8); }
vec3 layer(sampler2D t, float tile, float far) {
	vec2 uv = wp.xz * tile; vec2 uf = rot(uv) * 0.23 + 0.37;
	vec3 b = texture(t, vec2(uf.x, -uf.y)).rgb;
	return mix(mix(texture(t, vec2(uv.x, -uv.y)).rgb, b, 0.3), b, far);
}
vec2 layer_n(sampler2D t, float tile) { vec2 uv = wp.xz * tile; return texture(t, vec2(uv.x, -uv.y)).xy * 2.0 - 1.0; }
void fragment() {
	float far = smoothstep(18.0, 90.0, length(VERTEX));
	vec4 m = clamp(splat, 0.0, 1.0);
	float bn = wc_noise(wp.xz * 0.35) * 0.5 + wc_noise(wp.xz * 1.3) * 0.3 - 0.4;
	m = clamp(m + vec4(bn, bn * 0.7, bn * 0.6, 0.0) * 0.55 * step(0.02, m), 0.0, 1.0);
	vec4 w = vec4(max(0.0, 1.0 - m.x - m.y - m.z), m.xyz);
	w /= max(dot(w, vec4(1.0)), 0.001);
	vec3 c = vec3(0.0); vec2 tn = vec2(0.0);
	// Only sample layers that are present: most of the meadow uses one or two.
	if (w.x > 0.01) { c += layer(g0, tiles.x, far) * meadow_tint * 1.35 * w.x; tn += layer_n(n0, tiles.x) * w.x; }
	if (w.y > 0.01) { c += layer(g1, tiles.y, far) * 0.95 * w.y; tn += layer_n(n1, tiles.y) * w.y; }
	if (w.z > 0.01) { c += layer(g2, tiles.z, far) * 0.9 * w.z; tn += layer_n(n2, tiles.z) * w.z; }
	if (w.w > 0.01) { c += layer(g3, tiles.w, far) * 1.2 * w.w; tn += layer_n(n3, tiles.w) * w.w; }
	ALBEDO = COLOR.rgb * 2.0 * c * (wc_fbm(wp.xz * 0.018, 3) * 0.35 + 0.82);
	vec3 n = normalize(normalize(wn) + vec3(tn.x, 0.0, -tn.y) * 0.85 * (1.0 - far));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.97;
	FOG = wc_fog(VERTEX);
}
