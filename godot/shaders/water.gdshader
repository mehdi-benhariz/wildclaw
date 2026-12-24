shader_type spatial;
render_mode unshaded, depth_draw_never;
#include "common.gdshaderinc"
uniform vec3 sun_dir; uniform vec3 deep : source_color = vec3(0.11, 0.29, 0.33); uniform vec3 shallow : source_color = vec3(0.357, 0.604, 0.557); uniform vec3 sky : source_color = vec3(0.725, 0.816, 0.886);
varying vec3 wp; varying float depth;
void vertex() { wp = VERTEX; depth = UV2.x; }
float h(vec2 p) { return wc_fbm(p * 0.35 + vec2(TIME * 0.15, TIME * 0.09), 3) + wc_fbm(p * 1.1 - vec2(TIME * 0.25, -TIME * 0.2), 3) * 0.4; }
void fragment() {
	if (depth < -0.05) { discard; }
	float h0 = h(wp.xz);
	vec3 n = normalize(vec3((h0 - h(wp.xz + vec2(0.35, 0.0))) * 1.6, 1.0, (h0 - h(wp.xz + vec2(0.0, 0.35))) * 1.6));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float fres = pow(1.0 - max(dot(n, v), 0.0), 4.0);
	vec3 col = mix(mix(shallow, deep, smoothstep(0.0, 1.2, depth)), sky, 0.1 + fres * 0.4);
	col += vec3(1.0, 0.9, 0.7) * pow(max(dot(reflect(-sun_dir, n), v), 0.0), 260.0) * 0.9;
	float foam = (1.0 - smoothstep(0.0, 0.28, depth)) * smoothstep(0.35, 0.75, wc_noise(wp.xz * 2.2 + TIME * 0.4) + 0.3);
	ALBEDO = mix(col, vec3(0.92, 0.95, 0.93), foam * 0.8);
	ALPHA = clamp((mix(0.72, 0.96, smoothstep(0.0, 0.8, depth)) + fres * 0.1) * smoothstep(-0.05, 0.06, depth), 0.0, 1.0);
	FOG = wc_fog(VERTEX);
}
