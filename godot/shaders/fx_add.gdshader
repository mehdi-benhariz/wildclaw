shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
#include "fx_sprite.gdshaderinc"
void fragment() {
	vec4 t = texture(tex, UV); float l = max(t.r, max(t.g, t.b)) * t.a;
	ALBEDO = mono ? COLOR.rgb * l * boost + vec3(pow(l, 5.0)) * 0.22 * COLOR.a : t.rgb * COLOR.rgb * boost;
	ALPHA = COLOR.a * (mono ? l : t.a);
}
