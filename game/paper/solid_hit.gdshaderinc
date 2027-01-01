#include "sun.gdshaderinc"
#include "prop_cover.gdshaderinc"

// 局部坐标以原图像素为单位，原点在整件物品左前脚，Y 向前，Z 向上。
#ifdef ONLY_FOLDING_SCREEN
const int shape = 5;
#else
uniform int shape;
#endif
uniform int bank;
uniform int stair;
uniform float step_height;
uniform float art_rows;
uniform bool on_dais;
uniform vec2 base;
uniform vec2 foot;
uniform float ratio;
uniform float eye_depth;
// 柜台遮挡沿用同一原图。显式传入采样器，兼容无窗口渲染器的着色器编译。
uniform sampler2D counter_art : filter_nearest,repeat_disable;
uniform bool behind;
uniform vec2 hero_xy;
uniform float hero_size;

struct Hit {
	vec2 art;
	float h;
	float shade;
};

// 从镜头侧向下找与长方体的首个交点，同时区分上面、正面、侧面。
bool slab(vec2 g,vec2 v,vec3 lo,vec3 hi,out vec3 q,out int face){
	float vx=abs(v.x)<.00001?.00001:v.x;
	vec2 a=(lo.xy-g)/vec2(vx,v.y);
	vec2 b=(hi.xy-g)/vec2(vx,v.y);
	vec2 stop=max(a,b);
	vec2 start=min(a,b);
	float h=min(hi.z,min(stop.x,stop.y));
	if(h<max(lo.z,max(start.x,start.y)))return false;
	q=vec3(g+v*h,h);
	face=h==hi.z?0:(stop.y<=stop.x?1:2);
	return true;
}

#include "stair_surface.gdshaderinc"
#include "furniture.gdshaderinc"
#include "winch.gdshaderinc"
#include "fence_surface.gdshaderinc"

void fragment(){
	ivec2 size=textureSize(TEXTURE,0);
	vec2 r=(FRAGCOORD.xy-pivot)/zoom;
	vec2 local=(FRAGCOORD.xy-base)*(16./ratio);
	vec2 path=vec2(-angle-falloff*r.x,1.)/max(.06,foreshorten+falloff*r.y);
	vec2 g=vec2(local.x+.5*float(size.x),0.)+path*local.y;
	vec2 v=path*max(.05,lift);
	Hit hit=Hit(vec2(0.),-99.,1.);
	float alpha=1.;
#ifdef ONLY_FOLDING_SCREEN
	fold_hit(g,v,float(size.x),hit);
#else
	if(shape==6)stair_hit(g,v,hit,alpha);
	else if(shape<=2)round_hit(g,v,hit);
	else if(shape==5)fold_hit(g,v,float(size.x),hit);
	else if(shape==8)chair_hit(g,v,hit);
	else if(shape==9)winch_hit(g,v,float(size.y),hit);
	else if(shape==13)bed_hit(g,v,size.y>16,hit);
	else if(shape==14)fence_hit(g,v,hit);
	else if(shape>=10)counter_hit(g,v,counter_art,hit);
	else table_hit(g,v,vec2(size),hit);
#endif
	if(hit.h < -80.)discard;
	if(cover_kind>=0){
		// 台阶有进深，踏面、立面和地下入口不能套用整张精灵的脚线。
		float hit_y=foot.y+(g.y+v.y*hit.h)/16.;
		if(terrain_blocks(r,foreshorten+falloff*r.y,hit_y))alpha=0.;
	}
	// 折屏原图的两翼比中片低几行。按列取实际边界，避免原有透视再叠一次，底边离开投影。
	if(shape==5){
		int x=clamp(int(hit.art.x),0,size.x-1);
		int first=0;
		int last=size.y-1;
		for(int i=0;i<4;i++){
			if(texelFetch(TEXTURE,ivec2(x,first),0).a<.5)first++;
			if(texelFetch(TEXTURE,ivec2(x,last),0).a<.5)last--;
		}
		hit.art.y=mix(float(first),float(last)+.999,hit.art.y);
	}
	ivec2 uv=ivec2(clamp(floor(hit.art),vec2(0.),vec2(size-1)));
	vec4 src=texelFetch(TEXTURE,uv,0);
	if(shape<=2 && src.a<.5){
		// 罐肩与凳沿是弧面。原图两侧有镂空，沿同一材质向内取最近的实色像素。
		for(int i=0;i<3;i++){
			uv.x+=uv.x>6?-1:1;
			src=texelFetch(TEXTURE,uv,0);
			if(src.a>.5)break;
		}
	}
	if(src.a<.5)discard;
	vec3 color=src.rgb*face_tone(hit.shade);
	// 长轴和柜台横跨多格，光带和远端明暗按实际交点计算。
	vec2 point=foot;
	if(shape>=9)point+=(g+v*hit.h-vec2(float(size.x)*.5,0.))/16.;
	if(room_count>0){
		color*=mix(.79,1.05,smoothstep(.62,1.,hit.shade));
	}
	color=light_at(color,point,hit.h/16.,smoothstep(5.,15.,eye.y-point.y),0.);
	if(shape==6 && alpha<1.)color=vec3(.028,.022,.046);
	if(behind)alpha*=mix(.26,1.,smoothstep(.51,1.01,length((FRAGCOORD.xy-hero_xy)/hero_size)));
	COLOR=vec4(color,src.a*alpha);
}
