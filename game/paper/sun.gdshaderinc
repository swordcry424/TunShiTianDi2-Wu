#include "res://game/rendering/light_noise.gdshaderinc"
uniform float evening = 0.0;
uniform float time_s;
uniform float fx = 1.0;
// 房间专用的地板和摆件不使用大地图日照、洞窟光源或火烧场景。
#ifdef INTERIOR_PASS
const bool indoor=true;
const bool cave=false;
const bool fire_lit=false;
#elif defined(OPEN_PASS)
// 空旷地带的摆件不接室内灯组、山洞火盆和巴关的野火贴图。
const bool indoor=false;
const bool cave=false;
const bool fire_lit=false;
#else
uniform bool indoor=false;
uniform bool cave=false;
uniform bool fire_lit=false;
#endif
#include "res://game/rendering/room_shadow.gdshaderinc"
// 家具只按实际立面留出明暗。
float face_tone(float tone){
	if(room_shadows)return mix(1.,min(tone,1.),.85);
	return mix(1.,tone,fx);
}
uniform float center;
uniform vec2 explorer;
// 从同一幅火源图取不同半径的辐照。火焰贴近墙根时，越往上照度越低。
uniform sampler2D fire_field:filter_linear_mipmap,repeat_disable;
float field_heat(vec2 p,float lod){
	vec2 uv=p*16./vec2(textureSize(fire_field,0));
	return textureLod(fire_field,uv,lod).r;
}
vec3 burn_light(vec3 lit,vec2 point,float z) {
	float near=field_heat(point,4.14);
	float far=field_heat(point,5.62);
	float flicker=.93+.14*sin(9.7*time_s+point.x*3.2+point.y*1.72)+.095*sin(16.3*time_s-point.y*4.32);
	float glow=(near*1.43+far*.69)*flicker*exp(-.37*z);
	vec3 c=lit*mix(vec3(.79,.75,.80),vec3(.97,.60,.44),clamp(glow,0.,1.));
	return c+vec3(1.,.372,.047)*glow*(vec3(.19+.23*evening)+lit*.75);
}
vec3 light_at(vec3 c,vec2 point,float z,float fog,float lamp) {
	if(cave){
		vec2 d=point-explorer;
		float near_light=exp(-dot(d,d)*.042);
		vec3 cold=vec3(.49,.53,.67);
		vec3 lit=c*(cold+vec3(.67,.51,.31)*near_light);
		lit+=vec3(1.,.47,.12)*lamp*(c+.26);
		return mix(c,lit,fx);
	}
#ifdef EXTERIOR_PASS
	if(indoor)return c;
#else
	if(indoor)return room_light(c,point,z);
#endif
	float clouds = cloud_cover((point-vec2(.49,.215)*z)*16.0,time_s);
	vec3 sunny = vec3(1.14,1.065,.94);
	vec3 twilight = vec3(.55,.56,.73);
	vec3 lighting = mix(sunny,twilight,evening)*mix(vec3(1.),vec3(.69,.78,.92),.68*clouds);
	vec3 light = c*lighting;
	light += vec3(1.,.55,.17)*lamp*(.065+evening*.66)*(vec3(.23)+c);
	if(fire_lit)light=burn_light(light,point,z);
	light = mix(light,mix(vec3(.75,.83,.76),vec3(.54,.42,.56),evening),clamp(fog*.39,0.,.45));
	return mix(c,light,fx);
}

// NPC 和队伍都在脚下采光，保留同一比例的原始衣甲颜色。
vec3 actor_color(vec3 lit,vec3 raw){
	return mix(lit,raw,fire_lit?.53:.33);
}

// 宫殿上下两排窗纸、民居单排窗纸沿用原画的亮部，不把屋檐或招牌点亮。
float window_heat(vec3 s,float v,bool palace){
	float bay=palace ? mod(v,.5) : v;
	bool window=palace ? (bay>.27 && bay<.477) : (v>.59 && v<.78);
	return window?smoothstep(.44,.8,s.g)*smoothstep(.56,.93,s.r):0.;
}

float lamp_heat(vec3 s){
	return smoothstep(.63,.88,s.r)*smoothstep(.41,.79,s.g);
}

vec3 warm_emission(float heat,bool brazier){
	return heat*vec3(1.,.56,.14)*(brazier?.55:(.062+evening*.86))*fx;
}
