shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
#include "common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = true;
uniform vec4 tramplers[8];
varying vec3 n_view;
void vertex() {
	vec3 ip = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float ah = UV2.x;
	float gust = sin(TIME * 0.6 + ip.x * 0.02) * 0.5 + 0.5;
	float w = sin(TIME * 1.9 + ip.x * 0.23 + ip.z * 0.17) * 0.6 + sin(TIME * 3.3 + ip.z * 0.41) * 0.25;
	vec2 bend = wc_wind(TIME) * (w * 0.22 + gust * 0.28) * ah * ah;
	float flat_k = 0.0;
	for (int i = 0; i < 8; i++) {
		if (tramplers[i].w <= 0.0) { break; }
		vec2 d = ip.xz - tramplers[i].xz; float dist = length(d);
		float k = 1.0 - smoothstep(tramplers[i].w * 0.35, tramplers[i].w, dist);
		bend += d / max(dist, 0.001) * k * 0.7 * ah;
		flat_k = max(flat_k, k);
	}
	VERTEX.xz += bend;
	VERTEX.y -= flat_k * 0.55 * ah * (VERTEX.y - ip.y);
	n_view = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec4 t = use_tex ? texture(albedo_tex, UV) : vec4(1.0);
	ALBEDO = t.rgb * COLOR.rgb;
	if (use_tex) { ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = 0.42; EMISSION = ALBEDO * 0.07; }
	NORMAL = normalize(n_view);
	ROUGHNESS = 0.9;
	FOG = wc_fog(VERTEX);
}
