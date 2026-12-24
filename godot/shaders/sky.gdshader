shader_type sky;
#include "common.gdshaderinc"
uniform vec3 sun_dir; uniform vec3 top; uniform vec3 ground; uniform vec3 hemi_sky; uniform vec3 hemi_ground;
void sky() {
	vec3 d = EYEDIR; float h = d.y;
	if (AT_CUBEMAP_PASS) {
		// Lighting sees the original hemisphere light, not the clouds or the sun disc.
		COLOR = mix(hemi_ground, hemi_sky, h * 0.5 + 0.5);
	} else {
		vec3 col = mix(fog_color, top, pow(clamp(h, 0.0, 1.0), 0.5));
		col = mix(col, ground, clamp(-h * 5.0, 0.0, 1.0));
		float sd = max(dot(d, sun_dir), 0.0);
		col += vec3(1.0, 0.78, 0.5) * pow(sd, 5.0) * 0.32 + vec3(1.0, 0.9, 0.7) * pow(sd, 90.0) * 0.8;
		if (h > 0.0) {
			vec2 uv = d.xz / (h + 0.18) * 1.1;
			float cov = smoothstep(0.5, 0.82, wc_fbm(uv * 1.7, 5)) * smoothstep(0.0, 0.2, h);
			float lit = wc_fbm(uv * 1.7 + sun_dir.xz * 0.08, 3);
			vec3 cc = mix(vec3(0.72, 0.72, 0.76), vec3(1.0, 0.96, 0.9), smoothstep(0.35, 0.8, lit + sd * 0.3)) + vec3(1.0, 0.75, 0.45) * pow(sd, 8.0) * 0.5;
			col = mix(col, cc, cov * 0.85);
		}
		COLOR = col + vec3(1.0, 0.96, 0.88) * smoothstep(0.99955, 0.9998, sd) * 6.0;
	}
}
