// Brings the still beast models to life: legs step in time with real movement, chests breathe, tails sway, heads lunge.
// Works in "beast units": one unit tall, facing +Z, feet at zero.
uniform sampler2D hide : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 glow : source_color;
uniform float unit = 0.1;
uniform bool six_legs;
uniform float split = 0.0;   // forelegs are in front of this
uniform float tail = -0.35;
uniform float neck = 0.25;
instance uniform vec4 gait;  // step phase, stride, rearing up, lunge
instance uniform vec4 skin;  // hurt flash, frost, dissolve, time offset
instance uniform vec4 aura : source_color; // rim light and how strong
varying vec3 q;
void vertex() {
	vec3 p = VERTEX * unit; q = p;
	float t = TIME + skin.w; float alive = 1.0 - skin.y;
	float side = p.x > 0.0 ? 0.0 : 1.0;
	float ph = gait.x + PI * (six_legs ? mod((p.z > 0.24 ? 0.0 : p.z > -0.24 ? 1.0 : 2.0) + side, 2.0) : mod(side + (p.z > split ? 0.0 : 1.0), 2.0));
	float low = (1.0 - smoothstep(0.1, 0.52, p.y)) * smoothstep(0.03, six_legs ? 0.32 : 0.12, abs(p.x));
	float high = smoothstep(0.35, 0.7, p.y);
	p.z += sin(ph) * gait.y * low * 0.17;
	p.y += max(0.0, cos(ph)) * gait.y * low * 0.13;
	p.y += (abs(sin(gait.x)) - 0.5) * 0.035 * gait.y * (1.0 - low);
	p.x += sin(gait.x) * 0.03 * gait.y * high;
	p.x *= 1.0 + sin(t * 2.1) * 0.022 * high * alive; p.y += sin(t * 2.1) * 0.008 * high * alive;
	float tz = max(0.0, tail - p.z);
	p.x += sin(t * 2.4 - tz * 5.0) * tz * (0.18 + 0.5 * tz) * alive; p.y += sin(t * 1.7 - tz * 4.0) * tz * tz * 0.25 * alive;
	float head = smoothstep(neck, neck + 0.4, p.z) * smoothstep(0.38, 0.62, p.y);
	p.x += sin(t * 1.15) * 0.05 * head * alive; p.y += sin(t * 1.7 + 0.6) * 0.022 * head * alive;
	p.z += gait.w * 0.24 * head; p.y -= gait.w * 0.12 * head;
	float a = gait.z * 0.75 * smoothstep(-0.35, 0.3, p.z);
	vec2 hip = vec2(0.32, -0.28); vec2 d = p.yz - hip;
	p.yz = hip + vec2(d.x * cos(a) + d.y * sin(a), d.y * cos(a) - d.x * sin(a));
	NORMAL.yz = vec2(NORMAL.y * cos(a) + NORMAL.z * sin(a), NORMAL.z * cos(a) - NORMAL.y * sin(a));
	VERTEX = p / unit;
}
void fragment() {
	vec3 c = texture(hide, UV).rgb; float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float n = texture(noise, q.xy * 0.9 + q.z * 0.6).r;
	// Real hide with the kind's colour in it, lighter on the back, and a few glowing shard veins that beat slowly.
	c = c * mix(vec3(1.0), glow * 2.2 + 0.25, 0.55) * 2.3 * mix(0.6, 1.2, smoothstep(0.1, 0.9, q.y));
	float vein = smoothstep(0.03, 0.0, abs(texture(noise, vec2(q.z * 0.8 + q.x * 0.5, q.y * 0.8)).r - 0.5)) * (0.6 + 0.4 * sin(TIME * 2.0 + skin.w + q.z * 5.0));
	float ice = smoothstep(0.0, 0.35, skin.y * 1.35 - n) * step(0.001, skin.y);
	c = mix(c, vec3(0.62, 0.86, 1.0) * (0.7 + 0.5 * n), ice * 0.85);
	vec3 e = glow * (0.018 + vein * (0.45 + aura.a)) * (1.0 - ice) + aura.rgb * aura.a * (rim * 1.6 + 0.06) + vec3(0.35, 0.7, 1.0) * ice * rim * 0.7;
#ifdef FADING
	float gone = skin.z * 1.15 - (n * 0.75 + texture(noise, q.zy * 2.6).g * 0.3);
	if (gone > 0.0) { discard; }
	float edge = smoothstep(-0.11, 0.0, gone);
	c = mix(c, vec3(0.02), smoothstep(-0.3, -0.05, gone)); e = mix(e, aura.rgb * 3.0 + vec3(0.4), edge);
#endif
	ALBEDO = c; EMISSION = e + vec3(1.0, 0.6, 0.4) * skin.x * (0.12 + rim * 0.7);
	ROUGHNESS = mix(0.78, 0.15, ice); METALLIC = 0.08;
}
