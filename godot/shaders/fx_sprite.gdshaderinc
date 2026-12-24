uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool streak;
uniform bool upright;    // keeps the picture's top up (flames, splashes)
uniform bool mono;       // take only brightness from the picture and colour from the particle
uniform float boost = 1.0;
uniform float tall = 1.0; // height of the picture against its width; tall ones stand on their base
varying vec2 film;       // age 0..1, a random number
void vertex() {
	film = INSTANCE_CUSTOM.yz;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz; float s = length(MODEL_MATRIX[0].xyz);
	float near = at.z + min(s * 0.55, -at.z * 0.5);
	if (streak) {
		vec3 d = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xyz;
		at += d * VERTEX.y + normalize(cross(d, at) + vec3(1e-5)) * VERTEX.x * s;
	} else {
		float a = upright ? sin(INSTANCE_CUSTOM.x) * 0.35 : INSTANCE_CUSTOM.x;
		at.xy += mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * (VERTEX.xy * vec2(1.0, tall) + vec2(0.0, (tall - 1.0) * 0.85)) * s * vec2(upright && INSTANCE_CUSTOM.z > 0.5 ? -1.0 : 1.0, 1.0);
	}
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	// Judge depth a little nearer the eye, so puffs do not end in a hard line where they meet the ground.
	if (!streak) { vec4 d = PROJECTION_MATRIX * vec4(at.xy, near, 1.0); POSITION.z = d.z / d.w * POSITION.w; }
}
