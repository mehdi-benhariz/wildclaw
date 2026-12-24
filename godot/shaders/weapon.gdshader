shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Scanned steel, wood and leather. The blade warms with the shard's light only as a blow is charged.
uniform sampler2D albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normals : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 0.3;
uniform vec2 blade = vec2(0.4, 1.6); // where the glow starts and is full, along the weapon
uniform float bright = 1.25;
varying float h;
void vertex() { h = VERTEX.y; }
void fragment() {
	vec3 c = texture(albedo, UV).rgb; vec3 m = texture(orm, UV).rgb;
	ALBEDO = min(c * bright, vec3(1.0)); AO = m.r; ROUGHNESS = m.g; METALLIC = m.b; SPECULAR = 0.6;
	NORMAL_MAP = texture(normals, UV).rgb;
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	EMISSION = tint.rgb * energy * smoothstep(blade.x, blade.y, h) * (rim * 0.4 + dot(c, vec3(0.33)) * 0.16);
}
