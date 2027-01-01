#include "res://game/rendering/light_noise.gdshaderinc"
uniform sampler2D screen : hint_screen_texture,filter_linear_mipmap,repeat_disable;
#include "res://game/battle/canvas_color.gdshaderinc"
#include "res://game/rendering/court_hdr.gdshaderinc"
uniform float time_s;
uniform float evening;
uniform float fx;
uniform bool indoor=false;
uniform bool cave=false;
uniform bool finite_map=false;
uniform bool hdr=true;
uniform bool burning;
uniform bool mountain=false;
uniform int window_count;
uniform float dof;
uniform vec2 drift;
uniform float zoom;
uniform vec2 scene_pixel=vec2(1.);
uniform vec2 pivot;
uniform vec2 eye;
uniform float angle;
uniform float foreshorten;
uniform float falloff;
// 洞雾和火场烟气按地面投影定位，跟随场景而非屏幕。
vec2 world_at(vec2 pixel){
 vec2 r=pixel-pivot;
 float y=r.y/max(0.001,zoom*foreshorten+r.y*falloff);
 return eye+vec2(r.x*(1.-falloff*y)/zoom-angle*y,y);
}
uniform vec2 lamps[24];
uniform bool small_lamps=false;
uniform vec4 buildings[16];
uniform int num;
vec3 broad(vec2 p, float lod){
	vec3 c=textureLod(screen,p,lod).rgb;
	return c*smoothstep(.58,.9,dot(c,vec3(.38,.51,.11)));
}
vec3 finish_view(vec2 uv,vec2 frag){
	float top=1.-smoothstep(-.065,.149,uv.y);
	float bottom=smoothstep(.764,1.043,uv.y);
	float blur=clamp(log2(max(1.,zoom/(17.*scene_pixel.y)))+.81,.4,3.6);
	float vignette=smoothstep(.04,.50,dot(uv-.50,uv-.50));
	float radius=blur*max(top,bottom)*dof;
	vec3 c=textureLod(screen,uv,radius).rgb;
	// 洞外与室外的纯黑区域不受光。焦平面可以直接复用原色采样。
	if(indoor || finite_map){
		vec3 source=radius==0. ? c : textureLod(screen,uv,0.).rgb;
		if(length(source)<.002)return vec3(0.);
	}
	if(indoor)return hdr?court_hdr(c,uv,zoom/(16.*scene_pixel.y)):c;
	float lod=max(1.2,log2(zoom/(14.*scene_pixel.y)));
	vec3 bloom=vec3(0.);
	if(hdr)bloom=broad(uv,lod+1.35)*.22+broad(uv,lod+2.8)*.28;
	vec3 lit=c*(1.-vignette*.42);
	lit=mix(lit,lit+vec3(.93,.68,.33)*bloom*(1.-lit),.89);
	// 天光穿过云缝，视差比建筑慢。
	float ray=uv.x+.429*uv.y+drift.x*.096+time_s*.004;
	float streak=noise2(vec2(ray*16.,2.1+time_s*.078));
	float lines=noise2(vec2(ray*56.,3.+time_s*.052));
	float band=smoothstep(.48,.86,streak)*(.78+.32*lines);
	float glare=(.079*band+.023*smoothstep(.52,.83,lines)+.024)*(1.-smoothstep(-.06,.93,uv.y));
	lit+=vec3(1.,.885,.58)*glare*(1.-evening*.82)*(cave?0.:(mountain?.28:1.));
	for(int i=0;i<num;i++){
		vec2 r=(frag-lamps[i])/zoom;
		float d2=dot(r,r);
		float halo=exp(-d2*16.)+.21*exp(-d2*1.8);
		float intensity=cave?(small_lamps?.29:.59):(.21+evening*.81);
		lit+=vec3(1.,.52,.127)*halo*intensity*(.95+.05*sin(time_s*5.16+float(i)*1.04));
	}
	// 暮色的窗光沿台阶和地面展开。
	if(evening>.002 && window_count>0){
		for(int i=0;i<window_count;i++){
			vec4 b=buildings[i];
			vec2 q=(frag-b.xy)/b.z;
			float hall=b.w;
			float x=abs(q.x+.37*(1.-hall));
			float offset=mix(.34,0.,hall);
			vec2 g=vec2((x-1.17-offset)*1.46,(q.y+.76+.48*hall)*2.9);
			float warm=exp(-dot(g,g));
			g=vec2((x-1.13)*1.21,(q.y+2.98)*3.6);
			warm+=hall*.62*exp(-dot(g,g));
			g=vec2((x-1.20)*1.28,(q.y-.014)*3.38);
			warm+=.77*exp(-dot(g,g));

			lit+=vec3(.42,.187,.036)*warm*evening;
		}
	}
	// 保留暗处的冷青，亮部轻微压缩
	lit=lit*1.036-.018;
	lit+=vec3(-.026,.025,.052)*(1.-smoothstep(.028,.45,dot(lit,vec3(.26,.61,.13))));
	lit=max(lit,vec3(0.));
	if(hdr)lit=min(lit,vec3(.85))+.15*(1.-exp(-max(vec3(0.),lit-.85)*6.67));
	// 仅扩散画面里原火色的高光，暗红像素仍可辨认。
	if(burning && hdr){
		vec3 warm=textureLod(screen,uv,lod+1.65).rgb;
		float glow=smoothstep(.22,.68,warm.r-max(warm.b,warm.g*.81));
		lit+=vec3(.53,.19,.029)*glow*(vec3(1.)-lit);
	}
	if(cave || burning){
		vec2 q=world_at(frag)*vec2(.29,.20);
		float f=noise2(q+vec2(-time_s*.24,time_s*.12))*.64+noise2(q*2.39+time_s*.18)*.36;
		float fog=smoothstep(.40,.86,f)*smoothstep(.028,.17,length(c));
		lit=mix(lit,burning?vec3(.25,.16,.19):vec3(.52,.63,.79),fog*(burning?.16:.21));
	}
	return mix(c,lit,fx);
}
void fragment(){
	COLOR=vec4(finish_view(SCREEN_UV,FRAGCOORD.xy*scene_pixel),1.);
}
