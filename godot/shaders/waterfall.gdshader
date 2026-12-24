shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
#include "common.gdshaderinc"
void fragment() {
	float s = wc_noise(vec2(UV.x * 14.0, UV.y * 3.0 + TIME * 2.6)) * 0.6 + wc_noise(vec2(UV.x * 40.0, UV.y * 8.0 + TIME * 4.0)) * 0.4;
	ALBEDO = mix(vec3(0.55, 0.72, 0.78), vec3(0.97, 0.99, 1.0), smoothstep(0.35, 0.8, s));
	ALPHA = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x) * (0.55 + s * 0.45) * smoothstep(0.0, 0.06, UV.y);
	FOG = wc_fog(VERTEX);
}
