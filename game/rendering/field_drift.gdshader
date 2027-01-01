shader_type canvas_item;
render_mode unshaded;
#include "res://game/battle/canvas_color.gdshaderinc"
#include "res://game/rendering/mountain_sky.gdshaderinc"

// 对应 MapAir.Effect 与 MapAir.Site。地面坐标和速度均以 FC 像素计。
const int CITY = 3;
const int COAST = 4;
const int CAVERN = 6;
const int FIELD = 7;
const int RIDGE = 8;
const int VILLAGE = 9;
const int PASS = 10;
const int CAMP = 11;
const int TOMB = 12;
const int FOREST = 13;
const int ASH = 14;
const int BLOSSOM = 1;
const int LANTERN = 2;
const int BRAZIER = 3;
const int WALL_LAMP = 4;
const int TENT = 5;

const int MIST = 0;
const int LEAF = 1;
const int PETAL = 2;
const int RIPPLE = 3;
const int VEIL = 4;
const int HEAT = 5;

uniform sampler2D grid : filter_nearest, repeat_disable;
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform int kind;
uniform int map_kind;
uniform int bank;
uniform vec2 extent;
uniform vec2 period;
uniform vec2 eye;
uniform vec2 pivot;
uniform float squash;
uniform float tilt;
uniform float falloff;
uniform float seconds = -1.;
uniform float evening;
uniform int water_start;
uniform int ambient_count;
uniform int site_count;
uniform vec4 sites[48];
uniform bool cliff_map;

varying flat vec4 tint;
varying flat int motif;

float life(float t) {
	return smoothstep(0., .18, t) * (1. - smoothstep(.66, 1., t));
}

ivec2 terrain(vec2 p) {
	ivec2 at = ivec2(floor(p / 16.));
	ivec2 limit = textureSize(grid, 0);
	if (any(lessThan(at, ivec2(0))) || any(greaterThanEqual(at, limit))) return ivec2(-1);
	return ivec2(round(texelFetch(grid, at, 0).rg * 255.));
}

// 与 Layout.water 同一套水格。桥面不接收波光，赤壁的船阵只取船外水面。
bool water(ivec2 cell) {
	int id = cell.x;
	if (map_kind == 0 && (id == 0x40 || id == 0x41)) return false;
	if (map_kind == 1 && (id == 0x60 || id == 0x61 || id == 0x68 || id == 0x69)) return false;
	if (bank == 8 && (id == 0x8a || id == 0xc9)) return false;
	if (bank == 15 && (id == 0x1d || id == 0x1e)) return false;
	if (bank == 17 && (id == 0x3e || id == 0x3f)) return false;
	return cell.y == 10 || (map_kind == 0 && id == 0x64)
			|| (map_kind == 5 && id >= 96 && id <= 101)
			|| (map_kind == 4 && (bank == 9 || bank == 16) && id >= 176 && id <= 182)
			|| (kind == COAST && ((bank == 2 && id == 0xc9) || (bank == 17 && id == 0x60)));
}

void vertex() {
	float t = seconds < 0. ? TIME : seconds;
	float id = float(INSTANCE_ID) + 1.;
	vec2 seed = fract(id * vec2(.75487767, .56984029));
	float layer = fract(id * .41421356);
	float phase = 6.28318 * fract(id * .32471796);
	float sway = sin(t * (1.05 + .81 * seed.y) + phase);
	float breeze = .5 + .5 * sin(.87 * t + seed.y * 3.);
	float age = fract(seed.y + .73 * seed.x + t * (.16 + .14 * layer));
	vec2 point = seed * period;
	float lift = 0.;
	int shape = MIST;
	int variant = int(seed.x >= .5);
	motif = 10 + variant;
	tint = vec4(.98, .81, .53, .42);
	bool bound = INSTANCE_ID >= ambient_count && site_count > 0;
	bool surface = !bound && INSTANCE_ID >= water_start;
	if (surface) {
		// 在一个水格内沿水面往返，始终保持原图中的浪尖宽度。
		shape = RIPPLE;
		motif = 4 + variant;
		float wave = sin(phase + t * (1.1 + .61 * seed.x));
		point.x += 1.6 * wave;
		tint = vec4(.75, .94, 1., .19 + .13 * layer + .055 * wave);
	} else if (bound) {
		vec4 site = sites[(INSTANCE_ID - ambient_count) % max(1, site_count)];
		int source = int(site.w);
		point = site.xy;
		if (source == LANTERN || source == BRAZIER || source == WALL_LAMP) {
			// 灯上方的热气始终连着灯位。壁灯随斜视下的墙顶抬高。
			float height = kind == TOMB ? 11. : 15.;
			float base = source == LANTERN ? 9. : 2.;
			if (source == WALL_LAMP) base = 3. + 8.64 * sqrt(max(0., 1. - squash*squash));
			if (kind == TOMB && source == BRAZIER) base = 4. + 12. * (1. - squash);
			point.x += .84 * sway;
			lift = base + (.56 + .14 * sway) * height;
			shape = HEAT;
			motif = 11;
			tint = vec4(1., .70, .35, .17);
			if (source == LANTERN) tint.a *= evening;
			if (kind == TOMB) tint.a *= .72;
		} else if (source == TENT) {
			// 帐布两侧风卷尘沙，薄尘留在地脚，不从帐顶冒烟。
			point += vec2((age - .5) * (site.z + 27.), 3.2 + seed.y * 5. + sway);
			shape = VEIL;
			motif = 8 + variant;
			tint = vec4(.94, .72, .42, life(age) * (.10 + .11 * breeze));
		} else {
			// 随风改变叶背亮度，整片平移，不旋转或拉扯原图。
			bool flower = source == BLOSSOM;
			shape = flower ? PETAL : LEAF;
			motif = (flower ? 2 : 0) + variant;
			point.x += (seed.x - .5) * site.z + (flower ? 21. : 14.) * age + 4.8 * sway;
			point.y += (24. + 10. * layer) * age + 1.75 * cos(t * 1.9 + phase);
			float flip = abs(cos(age * 5.63 + phase + 1.27 * sway));
			vec3 face = flower ? vec3(1., .59, .73) : mix(vec3(.41, .62, .16), vec3(.88, .70, .23), seed.y);
			vec3 back = flower ? vec3(1., .93, .90) : vec3(.93, .89, .48);
			tint = vec4(mix(face, back, .44 * flip), life(age) * (flower ? .91 : .70));
		}
	} else if (kind == FIELD || kind == FOREST) {
		// 风中的草叶随风翻面，林地叶片更多。
		float wind = kind == FOREST ? 6. : 12.;
		point += vec2(wind * (t + .46 * sin(.87 * t)) * (.62 + layer) + 2.8 * sway,
				3.7 * cos(t + phase) + (kind == FOREST ? 3.6 : -.92) * t);
		shape = LEAF;
		motif = variant;
		tint = vec4(mix(vec3(.42, .63, .12), vec3(.89, .74, .29), seed.y), .61);
	} else if (kind == CITY || kind == VILLAGE) {
		// 街巷的薄尘以整片轻雾拂过。
		point += vec2((4. + layer * 3.) * t + 2.6 * sway, -1.8 * t);
		motif = 8 + variant;
		tint = vec4(.98, .84, .61, .11 * (1. - .48 * evening));
	} else if (kind == TOMB || kind == CAVERN) {
		bool tomb = kind == TOMB;
		float speed = tomb ? .55 : 1.;
		point += vec2(2.1 * sway + t * speed, 1.8 * cos(phase + .7 * t) + speed * t * (.82 + layer));
		tint = tomb ? vec4(.92, .71, .43, .117) : vec4(.61, .77, .92, .14);
	} else if (kind == PASS || kind == CAMP) {
		// 关道顺坡迎风，营地则是从侧面斜掠过地面的土尘和枯草。
		bool gate = kind == PASS;
		vec2 axis = gate ? vec2(.38, -.92) : vec2(.99, -.13);
		float wind = t - .63 * sin(.89 * t + seed.y);
		point += axis * ((gate ? 24. : 14.) + layer * 14.) * wind + vec2(2.8, 1.35) * sway;
		shape = VEIL;
		motif = (gate ? 8 : 6) + variant;
		tint = vec4(gate ? vec3(.98, .81, .56) : vec3(1., .75, .39), .26);
	} else if (kind == RIDGE) {
		// 山风有缓有急。长风丝只掠过山体，远景白云保持原有视差。
		float wind = t - .61 * sin(1.19 * t + seed.y);
		point += vec2((25. + 28. * layer) * wind, 2.1 * sway - (4. + 4.5 * layer) * t);
		shape = VEIL;
		motif = 6 + variant;
		tint = vec4(.94, .96, .92, .24);
	} else if (kind == ASH) {
		point += vec2(7.8 * t + 4.3 * sway, (3.8 + 4.4 * layer) * t + cos(phase + .68 * t));
		shape = LEAF;
		motif = 8 + variant;
		tint = vec4(mix(vec3(.25, .21, .17), vec3(.78, .70, .60), seed.y), .61);
	} else {
		// 海风吹起水雾，水面的反光另在水格上取样。
		point += vec2((11. + 9. * layer) * t + 2.5 * sway, -4.8 * t + 2.2 * cos(phase + t));
		tint = vec4(.84, .96, 1., .12);
	}

	vec2 rel = bound ? point - eye : mod(point - eye + period * .5, period) - period * .5;
	float ratio = 1. / max(.22, 1. - falloff * rel.y);
	vec2 pos = pivot + vec2(rel.x + tilt * rel.y, rel.y * squash - lift) * ratio;
	vec2 edge = min(pos, extent - pos);
	tint.a *= smoothstep(0., shape == VEIL ? 28. : 11., min(edge.x, edge.y));
	tint.a *= smoothstep(13., 30., length(pos - pivot));
	// 按整片遮挡，避免边界切出残缺的一两个亮点。
	if (tint.a > .002) {
		ivec2 cell = terrain(eye + rel);
		bool wet = water(cell);
		if (cell.x < 0 || (cliff_map && mountain_sky(12, cell.x))) {
			tint.a = 0.;
		} else if (shape == VEIL) {
			if (wet || ((kind == PASS || kind == CAMP) && cell.y != 0 && cell.y != 2)) tint.a = 0.;
		} else if (surface) {
			if (!wet) tint.a = 0.;
			tint.a *= 1. - .58 * evening;
		} else if (kind == FIELD || kind == FOREST) {
			if (wet) tint.a = 0.;
			if (kind == FIELD && (cell.y == 12 || cell.y == 13)) tint.a *= .2;
		} else if (wet && kind != COAST) {
			tint.a *= .16;
		} else if (kind == TOMB && !bound && cell.y == 13) {
			tint.a *= .34;
		}
	}
	if (shape != HEAT) tint.rgb *= 1. - .28 * evening;
	tint.rgb = mix(tint.rgb, film_color(linear_color(tint.rgb)), .24);
	// 以一格 16 点的地图为标尺。纹理与 MapAir.CELL 对应，靠近镜头也不拉伸。
	VERTEX = tint.a < .003 ? vec2(0.) : floor(pos + .5) + VERTEX * vec2(10., 6.);
}

void fragment() {
	ivec2 texel = ivec2(UV * vec2(10., 6.)) + ivec2(0, motif * 6);
	if (texelFetch(TEXTURE, texel, 0).a < .5) discard;
	vec4 ink = tint;
	vec3 ground = textureLod(scene, SCREEN_UV, 0.).rgb;
	float light = max(ground.r, max(ground.g, ground.b));
	// 材质只在粒子自己的小矩形内取样，纯黑的洞外和地图外不着色。
	ink.a *= smoothstep(.042, .22, light);
	if (motif == 4 || motif == 5) {
		ink.a *= smoothstep(.02, .18, ground.b - ground.r);
	}
	COLOR = ink;
}
