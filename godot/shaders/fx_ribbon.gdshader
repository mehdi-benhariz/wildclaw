shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Trails, bolts and the cable. UV.x runs across the ribbon, UV.y along it.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float n = texture(noise, vec2(UV.y * 0.6 - TIME * 0.8, UV.x * 0.35)).g;
	float a = pow(edge, 1.4) * mix(smoothstep(0.15, 0.75, n + COLOR.a * 0.5), 1.0, edge * edge);
	ALBEDO = COLOR.rgb * 1.5 + vec3(pow(edge, 5.0)) * 0.9;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
