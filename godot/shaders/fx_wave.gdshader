shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A ring that runs over the ground: a wall of light, dust or water with a torn top edge.
#include "ground_height.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 look; // wall height, alpha, 0 light / 1 dust / 2 water, radius
varying vec3 w; varying float up;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	vec2 out_dir = normalize(VERTEX.xz); up = VERTEX.y + 0.5; float v = up;
	w.xz += out_dir * v * v * look.x * (look.z > 1.5 ? 0.55 : -0.2);
	float base = look.w < 0.0 ? w.y : ground_at(w.xz);
	w.y = base - 0.05 + v * look.x;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}
void fragment() {
	float v = up; float around = UV.x * max(2.0, floor(abs(look.w) * 1.3));
	float n = texture(noise, vec2(around * 0.35, v * 0.3 - TIME * 0.55)).r * 0.65 + texture(noise, vec2(around * 0.9 + TIME * 0.1, v * 0.7 - TIME * 0.9)).g * 0.35;
	float body = smoothstep(v - 0.1, v + 0.35, n * 1.25 * (1.0 - v * 0.35));
	vec3 c = tint.rgb; float a;
	if (look.z > 1.5) { float foam = smoothstep(0.45, 0.8, n + v * 0.45); c = mix(c * 0.55, vec3(0.92, 0.98, 1.0), foam); a = body * 0.9; }
	else if (look.z > 0.5) { c = mix(c * 0.6, c * 1.15, n); a = body * 0.55 * (1.0 - v * 0.7) * smoothstep(0.1, 0.6, n + 0.15); }
	else { c = c * 1.6 + vec3(1.0) * pow(1.0 - v, 6.0) * 0.6; a = body * (1.0 - v) + pow(1.0 - v, 8.0) * 0.6; }
	ALBEDO = c; ALPHA = clamp(a * look.y, 0.0, 1.0);
}
