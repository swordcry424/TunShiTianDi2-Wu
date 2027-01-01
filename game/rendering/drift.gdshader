shader_type canvas_item;
render_mode unshaded;
#include "res://game/battle/canvas_color.gdshaderinc"

// FC 原色环境、石兵八阵与着火的关隘。只保留成片的风沙、薄雾和随风翻落的焦灰。
const int DUST = 2;
const int CITY = 3;
const int COAST = 4;
const int EMBERS = 5;
const int CAVERN = 6;
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform int kind;
uniform vec2 extent;
uniform vec2 period;
uniform vec2 eye;
uniform vec2 pivot;
uniform float squash;
uniform float tilt;
uniform float falloff;
uniform float seconds = -1.0;

varying flat vec4 tint;
varying flat int motif;

void vertex() {
	float t = seconds < 0.0 ? TIME : seconds;
	float id = float(INSTANCE_ID) + 1.;
	vec2 seed = fract(id * vec2(.75487767, .56984029));
	float layer = fract(id * .41421356);
	float phase = id * 2.4;
	float bend = sin(t * (.65 + seed.y) + phase);
	vec2 pos = seed * period;
	int variant = int(seed.y >= .5);
	motif = 10 + variant;
	if (kind == DUST) {
		pos.x += (t - .48 * sin(1.25 * t)) * (27. + 20. * layer);
		pos.y += 3.5 * bend - 1.9 * t;
		motif = (layer > .62 ? 6 : 8) + variant;
		tint = vec4(1.05, .66, .27, .32);
	} else if (kind == EMBERS) {
		pos += vec2(t * (7. + 6. * layer) + 2.5 * bend, t * (3. + 4. * layer) + 2.4 * bend);
		motif = 8 + variant;
		tint = vec4(.50, .42, .34, .62);
	} else if (kind == CAVERN) {
		pos += vec2(1.7 * bend + t * (1.3 + 2.7 * layer), 2.8 * cos(phase + .7 * t) - t * .9);
		tint = vec4(.46, .75, 1.18, .14);
	} else {
		pos += vec2(t * (kind == CITY ? 3. : 11.) + 3. * bend, -t * (1.6 + 1.8 * layer));
		motif = (kind == COAST ? 6 : 0) + variant;
		tint = kind == COAST ? vec4(.82, .94, 1., .14) : vec4(1., .84, .56, .13);
	}

	vec2 rel = mod(pos - eye + period * .5, period) - period * .5;
	float ratio = 1. / max(.22, 1. - falloff * rel.y);
	pos = pivot + vec2(rel.x + tilt * rel.y, rel.y * squash) * ratio;
	vec2 edge = min(pos, extent - pos);
	tint.a *= smoothstep(0., 30., min(edge.x, edge.y)) * smoothstep(15., 34., length(pos - pivot));
	if (kind == DUST) tint.a *= smoothstep(.04, .53, pos.y / extent.y);
	if (kind == COAST) tint.a *= 1. - smoothstep(.15, .82, pos.y / extent.y);
	VERTEX = tint.a < .003 ? vec2(0.) : floor(pos + .5) + VERTEX * vec2(10., 6.);
}

void fragment() {
	ivec2 texel = ivec2(UV * vec2(10., 6.)) + ivec2(0, motif * 6);
	if (texelFetch(TEXTURE, texel, 0).a < .5) discard;
	vec4 ink = tint;
	vec3 ground = textureLod(scene, SCREEN_UV, 0.).rgb;
	ink.a *= smoothstep(.055, .21, max(max(ground.r, ground.g), ground.b));
	if (kind == EMBERS) {
		ink.a *= smoothstep(.0, .22, ground.r - ground.g);
	}
	COLOR = vec4(film_color(ink.rgb), ink.a);
}

