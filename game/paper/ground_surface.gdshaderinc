uniform sampler2D shades : filter_linear_mipmap, repeat_disable;
#if defined(MOBILE_TERRAIN) && defined(VIEW_WORLD)
// 手机大地图没有房屋倒影。这一槽只给独立的原图水格，过滤时可以跨格循环。
#define PROJECTED_WATER
uniform sampler2D water_tile : filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D reflection : filter_linear_mipmap, repeat_disable;
#endif
uniform vec4 mirror_bounds[16];
uniform int mirror_count;
uniform float dof;
uniform float water_drop;
uniform vec2 scene_pixel=vec2(1.);
#include "terrain_hit.gdshaderinc"
#include "terrace.gdshaderinc"
#include "terrain.gdshaderinc"
#include "cliffs.gdshaderinc"
#include "slopes.gdshaderinc"
#include "shore.gdshaderinc"

#include "ground_color.gdshaderinc"

// 按当前深度求一个地面采样点覆盖多少 FC 像素。只混合跨界的部分，
// 保留中心像素和原动画相位，不能越过 16×16 图块边界读到相邻素材。
vec3 projected_pixel(int id,vec2 p,vec2 ray,float denom){
#if defined(MOBILE_TERRAIN) || defined(INTERIOR_PASS)
	if(scene_pixel.y>1.){
		vec2 at=fract(p)*16.;
		float tilt=abs(angle+falloff*ray.x);
		float dy=scene_pixel.y/denom;
		vec2 width=vec2(scene_pixel.x+tilt*dy,dy)*16.*(1.-falloff*(p.y-eye.y))/zoom;
		vec2 w=clamp(width*.65,vec2(.001),vec2(1.));
		vec2 f=fract(at);
		at=floor(at)+.5+min(f/w-.5,vec2(0.))+max((f-1.)/w+.5,vec2(0.));
		int tile=max(id,0);
		vec2 start=vec2(tile%16,tile/16)*16.;
		vec2 sample_center=start+clamp(at,vec2(.5),vec2(15.5));
		// 静态区域仍用硬件双线性。动态像素先在原格内查色，再按相同权重插值。
		vec4 tex=textureLod(art,sample_center/vec2(textureSize(art,0)),0.);
		if(phase<=0 || tex.a>=1. || textureSize(art,0).y==256) return tex.rgb;
		vec2 motion_q=sample_center-.5;
		ivec2 motion_lo=ivec2(floor(motion_q)), motion_hi=min(motion_lo+ivec2(1),ivec2(start)+ivec2(15));
		vec2 motion_w=fract(motion_q);
		return mix(mix(map_ink(art,motion_lo,phase),map_ink(art,ivec2(motion_hi.x,motion_lo.y),phase),motion_w.x),
			mix(map_ink(art,ivec2(motion_lo.x,motion_hi.y),phase),map_ink(art,motion_hi,phase),motion_w.x),motion_w.y);
	}
#endif
	return pixel(id,p);
}

// 取景范围外的地面没有投影。室内外共用同样的三档纹理采样。
vec3 ground_shadows(vec2 p){
	if(!inside(p))return vec3(0.);
	vec3 mask=textureLod(shades,p/world_size,1.35).rgb;
	mask.g=textureLod(shades,p/world_size,.45).g;
	mask.r=mix(mask.r,textureLod(shades,p/world_size,2.65).r,.48);
	return mask;
}

// 保留原格，四个取样点都限制在同一图块内。
vec3 ground_focus(vec3 col,int ground,vec2 sample_p,float blur){
	vec3 nearby=vec3(0.);
	for(int i=0;i<4;i++){
		vec2 q=clamp(fract(sample_p)+vec2(float(i%2)-.5,float(i/2)-.5)*.137,vec2(0.),vec2(.999));
		nearby+=pixel(ground,q);
	}
	return mix(col,nearby*.25,blur*.81);
}
