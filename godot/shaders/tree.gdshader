shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
#include "common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0);
uniform bool card = true;
varying vec3 n_view;
void vertex() {
	vec3 ip = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sway = sin(TIME * 1.1 + ip.x * 0.13 + ip.z * 0.07) * 0.5 + sin(TIME * 2.3 + ip.z * 0.3) * 0.2;
	float hk = max(0.0, VERTEX.y - ip.y) * 0.012;
	VERTEX.xz += wc_wind(TIME) * sway * hk * hk * 18.0;
	n_view = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec4 t = texture(albedo_tex, UV);
	ALBEDO = t.rgb * tint * COLOR.rgb;
	if (card) { ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = 0.42; EMISSION = ALBEDO * 0.07; NORMAL = normalize(n_view); }
	ROUGHNESS = 0.9;
	FOG = wc_fog(VERTEX);
}
