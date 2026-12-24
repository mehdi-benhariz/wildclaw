shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "fx_sprite.gdshaderinc"
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * boost * mix(1.15, 0.7, UV.y);
	ALPHA = COLOR.a * t.a;
}
