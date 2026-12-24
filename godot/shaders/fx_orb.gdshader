shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// Glowing balls and shells. mode 0: energy orb, 1: molten rock, 2: a ward around a boss, 3: black hole.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_enable;
uniform int mode;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 look; // strength, frozen
varying vec3 o;
void vertex() { o = VERTEX; if (mode == 1) { VERTEX *= 0.8 + 0.45 * textureLod(noise, VERTEX.xy * 0.35 + VERTEX.z * 0.3, 0.0).g; } }
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0); float rim = 1.0 - f;
	vec2 uv = vec2(atan(o.x, o.z) / TAU * 2.0, o.y * 0.4);
	float n = texture(noise, uv + vec2(TIME * 0.12, -TIME * 0.25)).r; float n2 = texture(noise, uv * 2.0 - vec2(TIME * 0.2, TIME * 0.1)).g;
	if (mode == 0) { ALBEDO = mix(tint.rgb * 1.3, vec3(1.8), pow(f, 2.2) * (0.6 + 0.5 * n)); ALPHA = clamp(0.35 + f * 1.4, 0.0, 1.0) * look.x; }
	else if (mode == 1) { vec4 lava = texture(photo, uv * vec2(1.0, 1.2)); float hot = smoothstep(0.3, 0.62, lava.a * 0.6 + n * 0.4); ALBEDO = lava.rgb * mix(0.12 + f * 0.12, 0.8 + lava.a * 2.4, hot); ALPHA = 1.0; }
	else if (mode == 2) {
		float veins = smoothstep(0.06, 0.0, abs(n - 0.5)) + smoothstep(0.05, 0.0, abs(n2 - 0.5)) * 0.5;
		ALBEDO = mix(tint.rgb * 1.5, vec3(0.85, 0.97, 1.0), look.y * 0.7) + veins * 0.25;
		ALPHA = clamp(pow(rim, 3.0) * mix(0.5, 0.8, look.y) * (0.4 + n) + veins * mix(0.13, 0.55, look.y) + 0.02 + look.y * 0.18, 0.0, 0.85) * look.x * smoothstep(1.0, 0.8, rim * (1.0 - look.y));
	} else { float edge = pow(rim, 3.0); ALBEDO = tint.rgb * edge * 2.2 + vec3(pow(rim, 9.0)) * 1.5; ALPHA = 1.0; }
}
