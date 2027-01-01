shader_type canvas_item;
render_mode unshaded;

// 沿用一代复刻 contact.gdshaderinc 的脚影衰减。战场没有地图立面，无需裁切。
void fragment() {
	float radius = length((UV - vec2(0.40, 0.5)) * vec2(2.46, 2.0));
	float cast = length((UV - vec2(0.68, 0.48)) * vec2(3.1, 2.25));
	float alpha = max(0.66 * (1.0 - smoothstep(0.15, 0.98, radius)),
			0.42 * (1.0 - smoothstep(0.16, 0.99, cast)));
	COLOR = vec4(0.065, 0.03, 0.085, alpha * COLOR.a);
}
