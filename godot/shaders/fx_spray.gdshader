shader_type particles;
// Moves every kind of effect particle. Each one is sent with its own colour and CUSTOM = (size, life, growth, spin).
#include "ground_height.gdshaderinc"
uniform float gravity; uniform float drag; uniform float turbulence; uniform float bounce;
uniform float stretch;   // > 0: a streak along the flight path
uniform bool tumble;     // solid pieces
float rnd(uint n) { n = (n << 13U) ^ n; n = n * (n * n * 15731U + 789221U) + 1376312589U; return float(n & 0x7fffffffU) / 2147483647.0; }
void start() {
	USERDATA1 = CUSTOM;
	USERDATA2 = vec4(0.0, COLOR.a, rnd(NUMBER * 7U + RANDOM_SEED) * TAU, rnd(NUMBER * 13U + RANDOM_SEED));
	CUSTOM = vec4(0.0);
	TRANSFORM[0].xyz = vec3(0.0); TRANSFORM[1].xyz = vec3(0.0); TRANSFORM[2].xyz = vec3(0.0);
}
void process() {
	float age = USERDATA2.x + DELTA; USERDATA2.x = age;
	float k = age / max(USERDATA1.y, 0.01);
	if (k >= 1.0) { ACTIVE = false; }
	VELOCITY.y += gravity * DELTA;
	VELOCITY *= exp(-drag * DELTA);
	vec3 at = TRANSFORM[3].xyz;
	if (turbulence > 0.0) { VELOCITY += vec3(sin(at.y * 2.3 + TIME * 3.0 + USERDATA2.z), sin(at.x * 1.7 + TIME * 2.0), cos(at.y * 1.9 + TIME * 2.6 + USERDATA2.z)) * turbulence * DELTA; }
	if (bounce > 0.0 && VELOCITY.y < 0.0 && at.y < ground_at(at.xz) + 0.05) { VELOCITY *= vec3(0.6, -bounce, 0.6); }
	float size = USERDATA1.x * mix(1.0, USERDATA1.z, 1.0 - (1.0 - k) * (1.0 - k));
	float angle = USERDATA2.z + USERDATA1.w * age;
	if (tumble) {
		vec3 a = normalize(vec3(sin(USERDATA2.z), 0.4, cos(USERDATA2.z))); float c = cos(angle * 2.0); float s = sin(angle * 2.0); float o = 1.0 - c;
		size *= 1.0 - k * k * k;
		TRANSFORM[0].xyz = vec3(o * a.x * a.x + c, o * a.x * a.y + a.z * s, o * a.z * a.x - a.y * s) * size;
		TRANSFORM[1].xyz = vec3(o * a.x * a.y - a.z * s, o * a.y * a.y + c, o * a.y * a.z + a.x * s) * size;
		TRANSFORM[2].xyz = vec3(o * a.z * a.x + a.y * s, o * a.y * a.z - a.x * s, o * a.z * a.z + c) * size;
	} else {
		TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
		TRANSFORM[1].xyz = stretch > 0.0 ? normalize(VELOCITY + vec3(0.0, 0.001, 0.0)) * size * (1.0 + length(VELOCITY) * stretch) : vec3(0.0, size, 0.0);
		TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
		COLOR.a = USERDATA2.y * smoothstep(0.0, 0.08, k) * (1.0 - k * k);
	}
	CUSTOM = vec4(angle, k, USERDATA2.w, 0.0);
}
