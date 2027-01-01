// 2D 渲染目标是 sRGB。将调色和光照放在线性空间，最后按日光环境的曝光和白点压缩高光。
const vec3 SKY_LIGHT = vec3(0.305, 0.398, 0.64);
uniform bool hdr_enabled = false;

vec3 linear_color(vec3 c) {
	return c * (c * (0.305306 * c + 0.682171) + 0.012523);
}

vec3 to_display(vec3 rgb) {
 return max(1.055 * pow(clamp(rgb,0.,1.), vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
}

// 在线性浮点值上做曝光，保留超过 1 的火光、反光和高光，最后一次性映射到 SDR。
vec3 film_color(vec3 light) {
	const mat3 to_aces = mat3(vec3(0.59719, 0.076, 0.0284), vec3(0.35458, 0.90834, 0.13383), vec3(0.04823, 0.01566, 0.83777));
	const mat3 from_aces = mat3(vec3(1.60475, -0.10208, -0.00327), vec3(-0.53108, 1.10813, -0.07276), vec3(-0.07367, -0.00605, 1.07602));
	vec3 v = to_aces * (light * (0.91 * 1.8));
	if (hdr_enabled) {
		// 按亮度增加中间调对比，托住低照度下的地形细节。
		float ev = dot(v, vec3(.2722,.6741,.0537));
		v *= 1.07 + .24*smoothstep(.12,1.25,ev) - .15*smoothstep(.015,.14,ev);
	}
	vec3 a = v * (v + 0.0245786) - 0.000090537;
	vec3 b = v * (v * 0.983729 + 0.432951) + 0.238081;
	vec3 rgb = from_aces * (a / b);
	if (!hdr_enabled) return to_display(rgb / .94);
	// 越接近 SDR 白点越柔和地压缩通道，避免高饱和火焰硬截成一片纯黄。
	rgb = max(rgb, vec3(0.));
	float peak = max(max(rgb.r,rgb.g),rgb.b);
	if (peak>.82) rgb *= (.82+.18*(1.-exp(-5.56*(peak-.82)))) / peak;
	return to_display(rgb);
}
