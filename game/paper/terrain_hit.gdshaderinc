// 地形、直立摆件和立体踏步共用同一格网、镜头与高度。所有坐标均以格为单位。
uniform vec2 world_size;
uniform vec2 pivot;
uniform vec2 eye;
uniform float zoom;
uniform float angle;
uniform float foreshorten;
uniform float falloff;
uniform sampler2D plan_grid : filter_nearest,repeat_disable;
uniform int loop_columns=0;
uniform sampler2D layers : filter_nearest,repeat_disable;
uniform float lift;

ivec3 plan_cell(vec2 p) {
	ivec2 at=ivec2(floor(p/16.))+ivec2(32);
	ivec2 end=textureSize(plan_grid,0)-1;
	// 镜头拉到最远、侧转时可能看过计划图预留的 32 列。仍取完整循环页。
	if(loop_columns>0 && (at.x<0 || at.x>end.x)){
		at.x=32+int(mod(float(at.x-32),float(loop_columns)));
	}
	ivec2 edge=clamp(at,ivec2(0),end);
	ivec2 uv=edge+sign(end-edge*2)*(abs(at-edge)&ivec2(1));
	return ivec3(round(texelFetch(plan_grid,uv,0).rgb*255.));
}
ivec2 texel(int id,vec2 p) {
	return ivec2(id%16,id/16)*16+ivec2(floor(fract(p)*16.));
}
ivec3 layer(int id,vec2 p) {
	if(id<0)return ivec3(0);
	return ivec3(round(texelFetch(layers,texel(id,p),0).rgb*255.));
}
vec2 map_point(float dx,float dy) {
	return eye+vec2(dx*(1.-falloff*dy)-angle*dy,dy);
}

#include "res://game/rendering/mountain_sky.gdshaderinc"
const float ROCK_RISE=.54;
#include "grove.gdshaderinc"
const float STONE_PILE_RISE=.44;
float barrier_height(int map_kind,ivec3 tile,ivec3 part){
	if(tile.x<0 || tile.z!=0 || mountain_sky(map_kind,tile.x))return 0.;
	if(map_kind==5 && tile.x>=89 && tile.x<=91 && part.x==8)return STONE_PILE_RISE;
	if((map_kind==12 || cave) && (!cave || tile.x!=8) && tile.y==13 && part.x==0 && part.y==0)return ROCK_RISE;
	return 0.;
}

uniform sampler2D slope_map : filter_linear,repeat_disable;
uniform float stone_rise;

vec2 profile_at(vec2 point){
	return textureLod(slope_map,point/world_size,0.).rg;
}
float surface_level(vec2 p){
	vec3 profile=textureLod(slope_map,p/world_size,0.).rgb;
	return (profile.r-profile.b*ROCK_RISE/1.5)*stone_rise;
}
// 仅洞窟石台沿视线求交，在相邻采样之间细分并插值，避免镜头移动时跳到另一行像素。
float slope_point(vec2 ray,float denom,inout vec2 p){
	vec2 path=vec2(-falloff*ray.x-angle,1.)/denom;
	float high_z=stone_rise;
	float low_z=-stone_rise*ROCK_RISE/1.5;
	float za=high_z;
	float da=za-surface_level(p+path*za);
	if(da<.00001){p+=path*za;return za;}
	float zb=low_z;
	float db=0.;
	for(int i=1;i<=12;i++){
		zb=mix(high_z,low_z,float(i)/12.);
		db=zb-surface_level(p+path*zb);
		if(db<=0.)break;
		za=zb;
		da=db;
	}
	if(db<-.00001){
		for(int i=0;i<5;i++){
			float mid=(za+zb)*.5;
			float delta=mid-surface_level(p+path*mid);
			if(delta>0.){za=mid;da=delta;}else{zb=mid;db=delta;}
		}
	}
	float z=mix(zb,za,clamp(-db/max(da-db,.000001),0.,1.));
	p+=path*z;
	return z;
}

int stone_art(vec2 point){
	ivec2 pos=ivec2(floor(point));
	if(any(lessThan(pos,ivec2(0))) || any(greaterThanEqual(pos,ivec2(world_size))))return 0;
	return int(round(textureLod(slope_map,(vec2(pos)+.5)/world_size,0.).g*255.));
}
