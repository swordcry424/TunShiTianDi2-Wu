// 一张真彩底图。A=0/255 是静态像素，其他值指向图集底部的 16 色行。
// 横向滚动的原图按 x 回绕，水岸、灯光和火场只在自己的色带内换色。
vec3 map_ink(sampler2D sheet, ivec2 at, int step_id) {
	vec4 base = texelFetch(sheet, at, 0);
	int slot = int(round(base.a * 255.0));
	if (step_id <= 0 || slot == 0 || slot == 255) return base.rgb;
	int row = (slot & 127) - 1;
	int column = slot >= 128 ? ((step_id - at.x) & 15) : step_id;
	return texelFetch(sheet, ivec2((row & 15) * 16 + column, 256 + (row >> 4)), 0).rgb;
}
