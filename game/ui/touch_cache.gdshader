shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 视口已按原顺序叠好半透明描边和按下色，避免再次乘按键的 modulate。
void fragment() {
	COLOR = texture(TEXTURE, UV);
}
