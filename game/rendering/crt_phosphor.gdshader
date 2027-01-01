// 使用已经合成的真彩画面。只散射亮部的能量，保留原始像素的清晰中心。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

// 两档共用光斑和荫罩。0 为平面彩监，1 为曲面彩电。
uniform float tube = 0.0;
const float CURVATURE = 0.020;

float peak(vec3 c) {
	return max(c.r, max(c.g, c.b));
}

vec3 excitation(vec3 c) {
	// 使用峰值判定，饱和的红色和蓝色也能照亮相邻区域。
	return c * c * smoothstep(0.19, 0.88, peak(c));
}

// 电子束在玻璃上留下椭圆光斑。用四个对称采样合并横向和纵向扩散，
// 单独保存亮度的二阶矩，让细笔画的亮芯比平滑后的颜色略亮。
vec3 beam_spot(vec2 uv, vec2 step_uv, float lod, vec3 src, out vec3 energy) {
	vec2 d = step_uv * vec2(0.237, 0.187) * mix(0.79, 1.0, tube);
	vec2 e = vec2(d.x, -d.y);
	vec3 a = textureLod(screen_tex, uv + d, lod).rgb;
	vec3 b = textureLod(screen_tex, uv - d, lod).rgb;
	vec3 c = textureLod(screen_tex, uv + e, lod).rgb;
	vec3 f = textureLod(screen_tex, uv - e, lod).rgb;
	vec3 mean = 0.25 * (a + b + c + f);
	energy = 0.25 * (a * a + b * b + c * c + f * f);
	// 三个通道同时发生强反差时，收窄笔画的边沿，避免暗缝被白色细线填平。
	vec3 edge = abs(src - mean);
	float thin = smoothstep(0.10, 0.40, min(edge.r, min(edge.g, edge.b)));
	float focus = mix(0.58, 0.79, tube);
	focus *= 1.0 - 0.39 * thin;
	vec3 smooth_color = mix(src, mean, focus);
	vec3 hot = sqrt(mix(src * src, energy, focus));
	return mix(smooth_color, hot, 0.27);
}

vec3 glass_light(vec2 uv, float lod, vec3 src, vec3 energy) {
	vec3 local = energy * smoothstep(0.07, 0.65, peak(energy));
	vec3 medium = textureLod(screen_tex, uv, lod + 1.98).rgb;
	vec3 wide = textureLod(screen_tex, uv, lod + 3.46).rgb;
	vec3 surround = textureLod(screen_tex, uv, lod + 4.72).rgb;

	// 同一片亮色内部无需再增亮。暗底上的白字和彩色高光才显出较宽的玻璃晕。
	float dark = 1.0 - smoothstep(0.07, 0.58, dot(surround, vec3(0.25, 0.65, 0.10)));
	vec3 core = sqrt(max(local - excitation(src), vec3(0.0)));
	vec3 diffused = max(medium * 0.46 + wide * 0.36 + surround * 0.18 - src, vec3(0.0));
	vec3 halo = core * mix(0.098, 0.201, dark) + diffused * mix(0.075, 0.73, dark);
	return halo * mix(0.76, 1.30, tube);
}

float tube_edge(vec2 p, vec2 resolution, float radius) {
	vec2 edge = (abs(p) - 1.0) * resolution * 0.5 + radius;
	float outside = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0);
	return 1.0 - smoothstep(radius - 1.0, radius + 0.6, outside);
}

// 荫罩孔按行错开半格。每个孔的增益固定在玻璃上，画面滚动时不会有雪花。
float cell_gain(vec2 cell) {
	vec3 h = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z) - 0.5;
}

vec3 phosphor_mask(vec2 px, float pitch, float bright) {
	float row = px.y / pitch;
	float stagger = 0.5 * mod(floor(row), 2.0);
	float aperture = clamp(pitch, 3.0, 4.0);
	float column = px.x / aperture + stagger;
	float scan = -cos(TAU * row);
	vec3 dot_rgb = -cos(TAU * (column + vec3(0.155, 0.0, -0.155)));
	float beam = 1.0 + scan * mix(0.131, 0.218, tube) * (1.0 - 0.54 * bright);
	float strength = mix(0.117, 0.217, tube) * (0.71 + 0.29 * scan) * (1.0 - 0.38 * bright);
	float dust = cell_gain(floor(vec2(column, row))) * mix(0.045, 0.082, tube);
	return beam * (1.0 + (dot_rgb * strength + dust));
}

void fragment() {
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	float scale = screen_size.y / 240.0;
	float pitch = max(2.0, floor(scale + 0.5));
	float visibility = smoothstep(1.05, 2.85, scale);

	vec2 p = SCREEN_UV * 2.0 - 1.0;
	vec2 q = p * (1.0 + CURVATURE * tube * p.yx * p.yx);
	vec2 uv = q * 0.5 + 0.5;
	vec3 src = textureLod(screen_tex, uv, 0.0).rgb;
	vec3 energy;
	float spot_lod = max(0.0, log2(scale / 3.15));
	vec3 beam = beam_spot(uv, SCREEN_PIXEL_SIZE * scale, spot_lod, src, energy);
	float luma = dot(beam, vec3(0.25, 0.65, 0.10));
	float bright = smoothstep(0.12, 0.96, luma);
	vec3 glow = glass_light(uv, max(0.0, log2(scale * 0.55)), src, energy);
	vec3 raster = mix(vec3(1.0), phosphor_mask(FRAGCOORD.xy, pitch, bright), visibility);

	// 保持黑场，先让发光中心成像，再叠加不经过栅格的玻璃散射。
	vec3 ink = clamp(mix(vec3(luma), beam, mix(1.055, 1.088, tube)), 0.0, 1.0);
	vec3 light = ink * raster * mix(1.026, 1.037, tube);
	light += glow * (1.0 - clamp(light, 0.0, 1.0));
	float rim = dot(p * p, p * p);
	light *= 1.0 - rim * mix(0.015, 0.045, tube);
	float glass = tube_edge(q, screen_size, screen_size.y * 0.036 * tube);
	COLOR = vec4(clamp(light, 0.0, 1.0) * mix(1.0, glass, tube), 1.0);
}
