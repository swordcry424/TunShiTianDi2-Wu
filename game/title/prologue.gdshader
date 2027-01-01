shader_type canvas_item;
render_mode unshaded;

// 可见位来自原版 PPU 的显隐，包含刀光压住白底和暗部先消失的位置。
uniform int level : hint_range(0, 3);
void fragment() {
	vec4 source = texture(TEXTURE, UV);
	int visibility = int(round(source.a * 255.0));
	float gain = level == 0 ? 100.0 : (level == 1 ? 77.0 : (level == 2 ? 40.0 : 16.0));
	vec3 rgb = floor((round(source.rgb * 255.0) * gain + 50.0) / 100.0) / 255.0;
	COLOR = vec4((visibility & (1 << level)) != 0 ? rgb : vec3(0.0), 1.0);
}
