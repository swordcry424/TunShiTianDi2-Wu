shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 旧缓冲为上一次已经柔化的日照、贴地暗部和岸影。整像素平移，禁止再次模糊。
uniform sampler2D previous : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D fresh : filter_nearest, repeat_disable;
uniform vec2 displacement;
uniform vec4 strip;

void fragment() {
	vec2 p = floor(FRAGCOORD.xy);
	if (all(greaterThanEqual(p, strip.xy)) && all(lessThan(p, strip.zw))) {
		COLOR = texelFetch(fresh, ivec2(p), 0);
	} else {
		COLOR = texelFetch(previous, ivec2(p + displacement), 0);
	}
}
