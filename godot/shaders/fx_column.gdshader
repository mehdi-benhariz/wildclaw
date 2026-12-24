shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// A spout of water, or a pillar of light.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 look; // rise 0..1, alpha, 1 = light
varying float v;
void vertex() {
	v = VERTEX.y + 0.5;
	float wob = textureLod(noise, vec2(UV.x * 2.0, v * 0.8 - TIME * 1.4), 0.0).g;
	VERTEX.xz *= mix(1.0 + 0.7 * pow(abs(v - 0.35), 2.0) * 3.0, 1.0, look.z) * (0.8 + 0.5 * wob * (1.0 - look.z));
	VERTEX.y = -0.5 + v * max(look.x, 0.01);
}
void fragment() {
	float n = texture(noise, vec2(UV.x * 3.0, v * 0.7 - TIME * 1.8)).r; float f = abs(dot(NORMAL, VIEW));
	if (look.z > 0.5) { ALBEDO = tint.rgb * 1.6 + vec3(pow(f, 3.0)); ALPHA = pow(f, 1.5) * (1.0 - v) * look.y; }
	else { ALBEDO = mix(tint.rgb * 0.45, vec3(0.9, 0.97, 1.0), smoothstep(0.38, 0.72, n + v * 0.15)); ALPHA = clamp(smoothstep(v * 0.75, v * 0.75 + 0.3, n + 0.12) * smoothstep(0.05, 0.55, f) * 0.85 * look.y, 0.0, 1.0); }
}
