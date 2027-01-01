#include "res://game/rendering/light_noise.gdshaderinc"

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D panorama_motion : filter_nearest, repeat_disable;
// 与地面云影分开计时，窗口自检可单独定格远景。
uniform float scenery_seconds = -1.0;
uniform float storm_drift = 0.0;
// 赤壁的风力、受光中心、原景位移。正位移使原有浪纹与云向左经过船阵。
uniform vec3 east_wind = vec3(0.);
uniform vec2 span;
uniform int terrain;
uniform bool on_deck = false;
uniform sampler2D boards : source_color, filter_nearest, repeat_enable;
uniform float horizon;
uniform float sun_x;
uniform vec3 sunlight;
uniform float dof;

float mirror_column(float x, float width) {
	return width - abs(mod(x, 2.0 * width) - width);
}

// 蒙版仍按原像素寻址。位移只在同一层相邻的两个原像素间过渡，不能把屋檐、山脊或旗杆拖走。
vec3 passing_cloud(ivec2 at, int band, float width, float t) {
	float speed = terrain == 1 ? 18. : 12.;
	float drift = t * (speed * width / 3600.) + storm_drift - east_wind.z * .74;
	float x = clamp(mirror_column(float(at.x) + .5 - drift, width) - .5, 0., width - 1.);
	ivec2 a = ivec2(int(x), at.y + band);
	ivec2 b = ivec2(min(a.x + 1, int(width) - 1), a.y);
	return mix(texelFetch(panorama_motion, a, 0).rgb, texelFetch(panorama_motion, b, 0).rgb, fract(x));
}

vec3 flag_texel(ivec2 p, int offset, vec3 behind) {
	if (texelFetch(panorama_motion, p + ivec2(0, offset), 0).b > .5)
		return texelFetch(panorama, p, 0).rgb;
	return behind;
}

// 每种地形在图集中依次存蒙版、云层、旗后底景。
vec3 moving_scenery(vec2 pixel, float width, float seconds, vec3 base) {
	int band = textureSize(panorama_motion, 0).y / 24;
	int offset = terrain * 3 * band;
	ivec2 at = ivec2(pixel) + ivec2(0, offset);
	vec3 mask = texelFetch(panorama_motion, at, 0).rgb;
	float t = scenery_seconds < 0.0 ? seconds : scenery_seconds;
	if (terrain == 3 && pixel.y >= horizon - 16.0) {
		// 远浪一同向岸边流动，各行只相差一像素左右，避免浪花被切碎。
		float drift = t * (16.0 * width / 3600.0) - east_wind.z + sin(pixel.y * 0.46 - t * TAU * 0.4);
		float x = mod(floor(pixel.x) - drift, width);
		ivec2 a = ivec2(int(x), int(pixel.y));
		ivec2 b = ivec2((a.x + 1) % int(width), a.y);
		return mix(texelFetch(panorama, a, 0).rgb, texelFetch(panorama, b, 0).rgb, fract(x));
	}
	if (mask.r > .5) base = passing_cloud(at, band, width, t);
	if (mask.g > 0.0) {
		if (terrain == 0 || terrain == 2) {
			// 一阵风依次经过草丛和树冠。越靠近根部，摆幅越小。
			float gust = sin(t * TAU * 0.35 - pixel.x * 0.075 + pixel.y * 0.07);
			gust += 0.32 * sin(t * TAU * 0.55 - pixel.x * 0.17);
			float sway = clamp(gust * mask.g, -1., 1.);
			int dx = int(sign(sway));
			ivec2 delta = ivec2(dx, 0);
			if (pixel.x + float(dx) > 0.0 && pixel.x + float(dx) < width &&
					texelFetch(panorama_motion, at + delta, 0).g > 0.0) {
				return mix(base, texelFetch(panorama, ivec2(pixel) + delta, 0).rgb, abs(sway));
			}
		} else if (terrain == 7) {
			// 岩壁亮棱上偶尔泛起一小片冷光，石柱保持静止。
			float ripple = sin(pixel.x * 0.12 + pixel.y * 0.19 - t * TAU * 0.2);
			return base + vec3(0.07, 0.14, 0.20) * smoothstep(0.88, 1.0, ripple);
		} else {
			// 旗面沿离杆距离逐渐起伏，尾端最多移动一格，大营旗最多两格。
			float wave = sin(t * TAU * 0.8 - pixel.x * 0.048 - 2.4 * mask.g);
			float dy = wave * mask.g * (terrain == 6 ? 2.0 : 1.0);
			if (mask.b > .5 && mask.r < .5)
				base = texelFetch(panorama_motion, at + ivec2(0, 2 * band), 0).rgb;
			float y = floor(pixel.y) - dy;
			ivec2 a = ivec2(at.x, int(y));
			return mix(flag_texel(a, offset, base), flag_texel(a + ivec2(0, 1), offset, base), fract(y));
		}
	}
	return base;
}

// 先执行全景的旗、云、水和树冠动画，再按焦距对相邻的原帧像素取样。
vec3 detail_at(vec2 q, vec2 sheet, float t) {
	vec2 p = vec2(mirror_column(q.x,sheet.x),clamp(q.y,0.5,sheet.y-0.5));
	vec3 c = texelFetch(panorama,ivec2(p),0).rgb;
	if (p.y < horizon) c = moving_scenery(p,sheet.x,t,c);
	return c;
}

vec3 backdrop(vec2 q, vec2 sheet, float t, float row) {
	vec2 p = floor(q) + 0.5;
	vec3 src = detail_at(p,sheet,t);
	if (dof > 0.0) {
		vec2 f = fract(q - 0.5);
		vec2 tl = q - f;
		vec3 a = detail_at(tl,sheet,t);
		vec3 b = detail_at(tl + vec2(1.,0.),sheet,t);
		vec3 c = detail_at(tl + vec2(0.,1.),sheet,t);
		vec3 d = detail_at(tl + vec2(1.),sheet,t);
		vec3 soft = mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
		src = mix(src,soft,mix(0.55,0.22,smoothstep(-20.,6.,row)));
	}
	return linear_color(src);
}

// 由同一视锥反投到原全景地面，连续采样原有点阵。阵位前后压低纹理对比，脚下保持清楚。
vec3 floor_at(vec2 ground, vec2 sheet) {
	if (on_deck) {
		// 横板与将领同用 3 倍原像素。宽屏只增加图块数量，不拉伸木纹。
		float depth=max(ground.y,0.);
		vec2 uv=(floor(ground)+.5)/16.;
		vec3 board=linear_color(texture(boards,uv).rgb);
		return board * mix(.44,1.,smoothstep(0.,9.,depth));
	}
	float z = max(0.,ground.y - 9.);
	float scale = 0.81 + 0.0037 * z;
	vec2 tile = vec2(sheet.x*0.5,horizon+9.) + vec2(ground.x,z) / scale;
	tile.x = mirror_column(tile.x,sheet.x);
	// 原点阵在阵位处与天际线共用一个像素尺度，只在两端按焦距渐变。
	float outside = 1.-smoothstep(0.,24.,z) + smoothstep(126.,199.,z);
	vec2 cell = tile - 0.5;
	vec2 nearest = floor(cell) + 0.5 + smoothstep(vec2(.31),vec2(.69),fract(cell));
	vec3 albedo = textureLod(panorama, mix(nearest,tile,dof*outside)/sheet, dof*outside*.78).rgb;
	return linear_color(albedo);
}

float falloff(vec2 v) {
	return exp2(-dot(v,v));
}

// 地平线下方的近地反光只取自上方的同一幅全景。墙脚、树干与山体的遮光随
// 距离变软，色相沿用原景。反投到水边时用水面自身的颜色，避免沙滩反成白色。
vec3 reflected_light(vec2 g, float t, vec2 sheet) {
	float z = max(0.,g.y);
	float cast = (g.x + z*sun_x*.006) / (1. + z*.005);
	float time = scenery_seconds < 0.0 ? t : scenery_seconds;
	if (terrain==2) cast += sin(time*.89 + z*.04);
	if (terrain==3) cast -= time * (16.*sheet.x/3600.) - east_wind.z;
	float height = horizon - min(z*.80,horizon*.68);
	if (terrain==3) height = max(height,horizon-14.);
	vec2 q = vec2(mirror_column(sheet.x*.5+cast,sheet.x),height);
	return textureLod(panorama,q/sheet,.85 + 2.75*smoothstep(2.,67.,z)).rgb;
}

vec3 ground_light(vec2 g, float t, vec3 base, vec3 reflected) {
	float z = max(g.y,0.);
	float depth = z / 204.;
	float contact = 1.-smoothstep(2.,27.,z);
	float far = 1.-smoothstep(0.,84.,z);
	float key = falloff(vec2((g.x - sun_x * (.82-1.90*depth))/(64.+.50*z),(z-68.)/144.));
	float center = falloff(vec2(g.x/128.,(z-69.)/142.));
	float exposure = .42+.34*center+.37*key;
	vec3 sky = SKY_LIGHT * mix(1.08,.68,depth);
	vec3 sun = mix(vec3(1.08,.88,.71),sunlight,.52);
	// 远景本身的明暗决定光线经过树冠与城墙后的变化，不向交战区铺第二张图。
	float lum = dot(reflected,vec3(.22,.68,.10));
	float through = smoothstep(.12,.63,lum);
	float shade = mix(1.,.66+.42*through,contact);
	float cover = cloud_cover(g/(.81+z*.0037),t)*cloud_strength;
	exposure *= 1.11-.46*cover;
	if (terrain==7) {
		sky=vec3(.38,.51,.79);
		sun=vec3(.42,.83,1.16);
		exposure=.34+.38*key+.48*center;
	} else if (terrain==2) {
		sky*=vec3(.71,.87,.90);
		exposure*=.78+.42*key;
	} else if (terrain==3) {
		exposure*=.78;
	}
	// 天光与原图反照共同决定两军脚下的色温，越靠近原景越遵循它的色彩。
	vec3 indirect = linear_color(reflected);
	vec3 color = base * (sky + sun*exposure) * shade;
	color += indirect * far * (terrain==7 ? .48 : .11);
	color += sun*key*far*.033;
	color *= mix(.67,1.,center);
	color *= 1.-.37*smoothstep(119.,205.,z);
	return color;
}

vec3 battle_light(vec2 st, float t) {
	vec2 sheet = vec2(textureSize(panorama,0));
	vec2 g = (st-vec2(0.5,0.0))*span - vec2(0.0,horizon);
	vec2 q = g + vec2(sheet.x*0.5,horizon);
	float x = g.x-sun_x;
	float z = g.y;
	vec3 color=vec3(0.);
	if (z<16.) {
		vec3 src = backdrop(q,sheet,t,z);
		float sky = 1.-smoothstep(-25.,-5.,z);
		vec3 tint = terrain==7 ? vec3(.58,.95,1.56) : SKY_LIGHT + sunlight*0.73;
		color = src*tint;
		// 仅远景亮部参与辉光，房檐、城门和旗帜的剪影保持可见。
		vec3 low = linear_color(textureLod(panorama,vec2(mirror_column(q.x,sheet.x),q.y)/sheet,2.35).rgb);
		vec3 bloom = max(low-vec3(0.22),vec3(0.0));
		color += bloom * (.35*sky+.10);
		if (terrain==3 && z>=-16. && z<0.) {
			color += vec3(.28,.57,.76)*src.g*src.g;
		}
	}
	vec3 reflected = reflected_light(g,t,sheet);
	if (z>-3.) {
		// 交界处将墙脚和水线的原图先接入地面光照，再过渡到透视采样。
		float seam = smoothstep(-3.,9.,z);
		vec3 floor_color = floor_at(g,sheet);
		if (!on_deck && z<16.) {
			vec3 src = linear_color(textureLod(panorama,vec2(mirror_column(q.x,sheet.x),q.y)/sheet,0.).rgb);
			floor_color = mix(src,floor_color,smoothstep(8.,16.,z));
		}
		if (on_deck) seam=step(0.,z);
		color=mix(color,ground_light(g,t,floor_color,reflected),seam);
	}
	// 光雾止于后排。近景与人物分层绘制，数字和命令框不参与调色和景深。
	float veil=falloff(vec2(x/113.,(z+14.)/36.));
	vec3 haze = terrain==7 ? vec3(.008,.025,.073) : vec3(.026,.034,.056);
	color += haze * exp2(-abs(z+12.)*.076);
	if (terrain==2 || terrain==7) {
		color += reflected*veil*(terrain==7 ? .124 : .068);
	}
	color += sunlight*sunlight*(terrain==7 ? .063 : .077)*veil;
	if (terrain==1 || terrain==6) {
		vec2 source=vec2(x,q.y-10.);
		color += vec3(1.0,.54,.18)*(1.24*falloff(source/9.) + .29*falloff(source/vec2(44.,17.)));
	}
	float edge = smoothstep(.46,1.04,abs(st.x-.5)*2.);
	color *= 1.-edge*(.20+.20*st.y)-.18*smoothstep(.69,1.,st.y);
	return color;
}
