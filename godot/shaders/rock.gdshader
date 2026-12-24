shader_type spatial;
render_mode specular_disabled;
#include "common.gdshaderinc"
// UV mode for scanned props, triplanar mode for spires and mountains.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : filter_linear_mipmap;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
uniform float tile = 0.0;
uniform float moss = 0.0;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = MODEL_NORMAL_MATRIX * NORMAL; }
void fragment() {
	vec3 n = normalize(wn);
	if (tile > 0.0) {
		vec3 w = pow(abs(n), vec3(5.0)); w /= dot(w, vec3(1.0));
		vec3 p = wp * tile;
		vec3 c = texture(albedo_tex, p.zy).rgb * w.x + texture(albedo_tex, p.xz).rgb * w.y + texture(albedo_tex, p.xy).rgb * w.z;
		float m = smoothstep(0.55, 0.85, n.y) * moss;
		if (m > 0.0) { c = mix(c, texture(moss_tex, p.xz * 1.7).rgb, m); }
		vec2 tx = texture(normal_tex, p.zy).xy * 2.0 - 1.0;
		vec2 ty = texture(normal_tex, p.xz).xy * 2.0 - 1.0;
		vec2 tz = texture(normal_tex, p.xy).xy * 2.0 - 1.0;
		n = normalize(n + (vec3(0.0, tx.y, tx.x) * sign(n.x) * w.x + vec3(ty.x, 0.0, ty.y) * sign(n.y) * w.y + vec3(tz, 0.0) * sign(n.z) * w.z) * 0.9);
		ALBEDO = c * tint * COLOR.rgb;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	} else {
		ALBEDO = texture(albedo_tex, UV).rgb * tint;
		NORMAL_MAP = vec3(texture(normal_tex, UV).xy, 1.0);
	}
	ROUGHNESS = 0.93;
	FOG = wc_fog(VERTEX);
}
