shader_type spatial;
render_mode depth_draw_always, cull_back, shadows_disabled;
// Crystals: the ice wall and the block around a frozen enemy. A photo of cracked ice on the face, and again deeper inside.
uniform sampler2D photo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D photo_n : hint_normal, filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 1.0);
instance uniform vec4 look; // alpha, crack
varying vec2 at; varying float h;
void vertex() { vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)); at = UV * vec2(max(s.x, s.z), s.y) * 0.42 + s.xz * 3.7; h = VERTEX.y + 0.5; }
void fragment() {
	vec3 v = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), max(dot(VIEW, NORMAL), 0.3));
	float face = texture(photo, at).g; float deep = texture(photo, at * 0.7 + 0.3 - v.xy / v.z * 0.16).g;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float white = clamp(smoothstep(0.25, 0.95, face) + look.y * smoothstep(0.3, 0.6, deep), 0.0, 1.0);
	float snow = smoothstep(0.22, 0.0, h - face * 0.15) * 0.8;
	vec3 inside = mix(vec3(0.02, 0.13, 0.2), vec3(0.3, 0.68, 0.82), smoothstep(0.08, 0.8, deep)) * mix(vec3(1.0), tint.rgb * 1.3, 0.35);
	ALBEDO = mix(inside, vec3(0.86, 0.95, 1.0), clamp(white * 0.75 + rim * 0.35 + snow, 0.0, 1.0));
	EMISSION = inside * 0.28 + vec3(0.5, 0.8, 0.95) * rim * 0.25;
	NORMAL_MAP = texture(photo_n, at).rgb; NORMAL_MAP_DEPTH = 1.3; ROUGHNESS = mix(0.07, 0.45, max(white * 0.6, snow)); SPECULAR = 0.8;
	ALPHA = clamp((0.8 + white * 0.2 + rim * 0.2 + snow) * look.x, 0.0, 1.0);
}
