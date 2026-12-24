// The basin's height grid as a texture, so flat effects can lie on the slopes instead of cutting through them.
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec4 height_map; // half size, step, points per side
float ground_at(vec2 p) { return textureLod(height_tex, ((p + height_map.x) / height_map.y + 0.5) / height_map.z, 0.0).r; }
