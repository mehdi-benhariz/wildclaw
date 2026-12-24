// Shared by every world shader: value noise, squared-exponential fog, wind.
uniform vec3 fog_color = vec3(0.6);
uniform float fog_density = 0.004;

float wc_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float wc_noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(wc_hash(i), wc_hash(i + vec2(1.0, 0.0)), u.x), mix(wc_hash(i + vec2(0.0, 1.0)), wc_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float wc_fbm(vec2 p, int oct) { float s = 0.0; float a = 0.5; for (int i = 0; i < oct; i++) { s += a * wc_noise(p); p *= 2.03; a *= 0.5; } return s; }
vec4 wc_fog(vec3 view_pos) { float d = length(view_pos) * fog_density; return vec4(fog_color, 1.0 - exp(-d * d)); }
vec2 wc_wind(float t) { return vec2(0.8 + sin(t * 0.13) * 0.3, 0.45 + cos(t * 0.09) * 0.25); }
