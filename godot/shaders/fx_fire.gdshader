shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Filmed fire: plays the frames of a picture sheet. Flames loop, blasts run once over the particle's life.
#include "fx_sprite.gdshaderinc"
uniform vec2 grid = vec2(1.0);
uniform bool once;
uniform float cover = 0.7; // how much it hides what is behind it
vec4 cell(float i, vec2 uv) { return texture(tex, (vec2(mod(i, grid.x), floor(i / grid.x)) + clamp(uv, 0.01, 0.99)) / grid); }
void fragment() {
	float n = grid.x * grid.y;
	float f = once ? sqrt(film.x) * (n - 1.0) : fract(film.y + TIME * 0.75) * n;
	float i = floor(f); vec4 t = mix(cell(i, UV), cell(once ? min(i + 1.0, n - 1.0) : mod(i + 1.0, n), UV), f - i);
	// Fire keeps its filmed colours; only fire of another colour (green, blue) is dyed.
	float warm = smoothstep(0.0, 0.25, COLOR.r - COLOR.b); float l = max(t.r, max(t.g, t.b));
	vec3 c = mix(COLOR.rgb * l + vec3(pow(l, 5.0)) * 0.3, t.rgb, warm) * boost;
	if (once) { c += vec3(0.05, 0.045, 0.04); }
	// Some frames run past the edge of their cell; soften the sides and the foot so no box shows.
	vec2 e = once ? vec2(1.0) : vec2(smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x), smoothstep(1.0, 0.86, UV.y) * smoothstep(0.0, 0.1, UV.y));
	float a = t.a * COLOR.a * e.x * e.y;
	ALBEDO = c * a; ALPHA = a * cover;
}
