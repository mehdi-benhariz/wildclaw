shader_type spatial;
render_mode shadows_disabled;
// Solid flying pieces: crystal splinters in the colour given, or, with a photo, chips of ice and stone. The colour's alpha is how much they glow.
uniform bool real;
uniform sampler2D photo : source_color, filter_linear_mipmap, repeat_enable;
uniform float gain = 1.0;
uniform float rough = 0.35;
void fragment() {
	vec3 c = COLOR.rgb; if (real) { c *= texture(photo, UV * 0.35 + 0.2).rgb * gain; }
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0) * float(rough < 0.2);
	ALBEDO = min(c + rim * 0.4, vec3(1.0)); EMISSION = c * COLOR.a * (real ? 0.6 : 1.6); ROUGHNESS = rough;
}
