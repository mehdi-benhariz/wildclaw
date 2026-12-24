shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// The swirling matter around a black hole.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 look; // alpha
varying vec2 p;
void vertex() { p = VERTEX.xz; }
void fragment() {
	float r = length(p); float a = atan(p.y, p.x) / TAU;
	float n = texture(noise, vec2(a * 2.0 + r * 1.6 + TIME * 0.8, r * 0.8 + TIME * 0.35)).r;
	float band = smoothstep(0.16, 0.26, r) * (1.0 - smoothstep(0.35, 1.0, r));
	ALBEDO = mix(vec3(1.5, 1.3, 1.6), tint.rgb * 1.4, smoothstep(0.2, 0.55, r));
	ALPHA = clamp(band * smoothstep(0.3, 0.7, n + band * 0.25) * look.x, 0.0, 1.0);
}
