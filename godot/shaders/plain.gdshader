shader_type spatial;
render_mode cull_disabled;
#include "common.gdshaderinc"
uniform vec3 tint = vec3(1.0); uniform vec3 glow = vec3(0.0); uniform bool banner = false;
void vertex() { if (banner) { VERTEX.z += sin(TIME * 4.0 + UV.x * 5.5) * 0.18 * UV.x; } }
void fragment() { ALBEDO = tint; EMISSION = glow; ROUGHNESS = 0.92; SPECULAR = 0.2; FOG = wc_fog(VERTEX); }
