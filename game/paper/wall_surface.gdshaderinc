#include "sun.gdshaderinc"

// 取原图墙顶和下方的对应墙面。纵墙、横墙、转角和门洞共用同一高度。
#ifdef PROJECTED_FACES
uniform bool town_wall;
uniform bool tent;
varying flat vec4 wall;
uniform sampler2D plan : filter_nearest,repeat_disable;
int cap(ivec2 at){
	if(any(lessThan(at,ivec2(0))) || any(greaterThanEqual(at,textureSize(plan,0))))return 0;
	return int(round(texelFetch(plan,at,0).r*255.));
}
#include "trace_solid.gdshaderinc"
#else
#include "wall_trace.gdshaderinc"
#endif
#if defined(PROJECTED_FACES) || defined(LOFT_PASS)
#define MOBILE_WALL
uniform sampler2D masonry : filter_linear_mipmap,repeat_disable;
#else
uniform sampler2D masonry : filter_nearest,repeat_disable;
#endif
uniform vec2 eye;
uniform vec2 pivot;
uniform float zoom;
uniform float angle;
uniform float foreshorten;
uniform float falloff;
uniform float rise;
uniform float platform;
uniform vec2 dais_span;
uniform vec2 rows;
uniform vec2 hero_xy;
uniform bool behind;
vec2 point_at(float x,float dy) {
	return eye+vec2(x*(1.-falloff*dy)-angle*dy,dy);
}

#ifdef PROJECTED_FACES
// 原图可见的各面共享同一条边。沿角度和透视系数判定纵墙的可见侧。
void vertex(){
	float face=floor(UV.y*.5);
	float up=mod(UV.y,2.);
	wall=vec4(floor(UV.x/256.),mod(UV.x,256.),min(face,2.),face<2.?VERTEX.y:VERTEX.x);
	vec2 v=VERTEX-eye;
	float side=angle+falloff*v.x;
	if((face==2. && side<=0.) || (face==3. && side>=0.))up=0.;
	VERTEX=pivot+vec2(v.x+angle*v.y,v.y*foreshorten-rise*up)*zoom/max(.22,1.-falloff*v.y);
	// 边缘正压在像素中心时，避免三角形光栅的亚像素取整把整条砖缝移到下一行。
	float gap=fract(VERTEX.y)-.5;
	if(abs(gap)<.004)VERTEX.y+=sign(gap)*.004;
}
#endif

#ifdef MOBILE_WALL
// 只过滤当前 16×16 原砖。逐级限制采样中心，缩到一两个像素的侧面也读不到相邻图块。
vec3 brick_level(vec2 tile,vec2 p,float level) {
	float border=.5*exp2(level);
	vec2 at=tile+clamp(p,vec2(border),vec2(16.-border));
	return textureLod(masonry,at/vec2(textureSize(masonry,0)),level).rgb;
}
vec3 brick(int id,vec2 uv,vec2 span) {
	vec2 tile=vec2(id%16,id/16)*16.;
	vec2 p=uv*16.;
	float size=max(span.x,span.y);
	if(size>1.){
		float lod=min(4.,log2(size));
		float lo=floor(lod);
		return mix(brick_level(tile,p,lo),brick_level(tile,p,min(4.,lo+1.)),fract(lod));
	}
	// 放大时只在跨过砖纹边缘的屏幕像素内混色，中心仍取原色。
	vec2 w=clamp(span*1.2,vec2(.001),vec2(1.));
	vec2 f=fract(p);
	p=floor(p)+.5+min(f/w-.5,vec2(0.))+max((f-1.)/w+.5,vec2(0.));
	return brick_level(tile,p,0.);
}
#endif

void fragment() {
	vec2 r=(FRAGCOORD.xy-pivot)/zoom;
	float d=foreshorten+falloff*r.y;
	vec2 bottom=point_at(r.x,r.y/d);
	vec2 top=point_at(r.x,(r.y+rise)/d);
	ivec2 cell=ivec2(floor(top));
	vec2 hit=top;
	vec2 uv=fract(top);
	float h=0.;
	float shade=1.;
	int id=0;
#ifdef MOBILE_WALL
	vec2 span=vec2(0.);
#endif
#ifdef PROJECTED_FACES
	{
		int lid=int(wall.x);
		int face=int(wall.z);
		float depth=0.;
		vec2 units=tent?vec2(2.,4.):vec2(1.,town_wall?2.:1.);
		if(face>0){
			vec2 delta=abs(bottom-top);
			float along=face==1?abs(top.y-wall.w):abs(top.x-wall.w);
			depth=min(1.,along*(1./max(.000001,face==1?delta.y:delta.x)));
			hit=mix(top,bottom,depth);
			// 仅主将周围的透明区需要去掉背后的墙面，转角处的两段不能重复叠色。
			if(distance(FRAGCOORD.xy,hero_xy)<1.06*zoom){
				vec2 first;
				float front;
				int edge;
				if(trace_solid(top*units,bottom*units,cell,first,front,edge) && front+.00001<depth)discard;
			}
		}
		h=rise*(1.-depth);
#else
	if(rise<=0.) {
		// 俯视和全图直接使用原图的两行，避免重复移动墙根。
		id=wall_info(cell).b;
		if(id==0 || (tent && tent_void(id,uv.x<.5)))discard;
	} else {
		float depth;
		int face;
		if(top.y<rows.x || bottom.y>=rows.y)discard;
		vec2 units=wall_units();
		bool upper;
		if(!trace_wall(top*units,bottom*units,cell,hit,depth,face,upper))discard;
		int lid=cap(cell);
		if(tent){
			cell=ivec2(floor(vec2(cell)/units));
			hit/=units;
		}
		if(town_wall){
			cell.y=int(floor(float(cell.y)*.5));
			hit.y*=.5;
		}
		h=upper?mix(rise,platform,depth):(upper_wall.w>0.?platform:rise)*(1.-depth);
#endif
#ifdef MOBILE_WALL
		// 对连续投影求屏幕像素覆盖范围。不能对已 fract 的贴图坐标求导，跨砖缝时会跳级。
		float texel_size=16.*(1.-falloff*(hit.y-eye.y))/zoom;
		float skew=abs(angle+falloff*r.x);
		float height=rise;
#ifdef LOFT_PASS
		if(upper_wall.w>0.)height=upper?rise-platform:platform;
#endif
		if(face==0){
			span=texel_size*vec2(1.+skew/d,1./d);
		}else{
			float side_scale=face==2?1./max(skew,.00001):0.;
			span=texel_size*vec2(face==2?side_scale:1.,max(1.,d*side_scale)/max(height,.001));
			if(town_wall)span.y*=1.5;
		}
#endif
		if(face==0) {
			id=lid;
			uv=fract(hit);
			// 帐布 0、1 行是顶缝，余下 14 行垂下。不能再在顶面铺一幅完整的帘子。
			if(tent && id!=118 && id!=119)uv.y=fract(hit.y*units.y)*.125;
			if(town_wall && id!=6)uv.y-=.5;
			shade=1.09;
		} else {
			bool lateral=face==2;
#ifdef PROJECTED_FACES
			id=int(wall.y);
#else
			ivec4 info=wall_info(cell);
			id=lateral?info.a:info.g;
			// 楼板及朝向镜头的竖板先于其后的下层墙被命中，侧墙的砖脚不能盖到楼面。
			if(!upper && upper_wall.w>0. && hit.y<upper_wall.z){
				float y=min(upper_wall.z,eye.y+(r.y+platform)/d);
				float x=point_at(r.x,y-eye.y).x;
				if(y>=2. && x>=upper_wall.x+1. && x<upper_wall.y-1.)discard;
			}
#endif
			// 大殿后帷沿整面墙从墙顶垂到地面。高台只遮住中间的下摆，两侧保留原帘纹。
			if(h<platform && (id==0x44 || id==0x45)){
				vec2 dais=point_at(r.x,(r.y+platform)/d);
				if((hit.x>=dais_span.x && hit.x<dais_span.y) || (dais.x>=dais_span.x && dais.x<dais_span.y))discard;
			}
			uv=vec2(fract(lateral?hit.y:hit.x),depth);
			if(tent){
				// 侧帐取有布的半格，正面沿用本格垂布，保留帐门开口。
				if(lateral){
					bool right=lid==119 || lid==125 || lid==161 || lid==155;
					id=right?119:118;
					uv.x=.5*uv.x+(right?0.:.5);
				}else{
					id=lid;
					if(id!=118 && id!=119)uv.y=.125+.875*uv.y;
				}
			}
#ifndef PROJECTED_FACES
			if(upper_wall.w>0. && !upper){
				// 右侧隔间后墙保留原进深，其下半幅在紧邻的下一行。
				int foot=cell.y==1?wall_info(cell+ivec2(0,1)).b:info.b;
				if(!lateral && (foot==0x3b || foot==0x3d)){
					if(depth>=.5)id=foot;
					uv.y=fract(2.*min(depth,.99999));
				}
				// 跨层的侧墙只在墙顶出现一排斑纹，下方接原图下半幅。
				if(lateral && hit.y<upper_wall.z && float(cell.x)>=upper_wall.x && float(cell.x)<upper_wall.y)id=0x3b;
			}
#endif
			if(town_wall){
				// 横墙与门柱的上半格砖纹接到各自的下方图块，纵墙侧面仍用整砖。
				float v=.5+1.5*min(depth,.99999);
				if(!lateral && lid!=6 && v<1.)id=lid;
				uv.y=fract(v);
			}
			shade=(lateral?.71:.94)-.19*depth;
		}
	}
#ifndef PROJECTED_FACES
	// 先求交再分段排序，相接的两段始终对应同一个命中点。
	if(float(cell.y)<rows.x || float(cell.y)>=rows.y)discard;
#endif
#ifdef MOBILE_WALL
	vec3 col=brick(id,uv,span);
#else
	ivec2 px=ivec2(id%16,id/16)*16+ivec2(clamp(floor(uv*16.),vec2(0.),vec2(15.)));
	vec3 col=texelFetch(masonry,px,0).rgb;
#endif
	col*=face_tone(shade);
	col=light_at(col,hit,h,smoothstep(5.,15.,eye.y-hit.y),0.);
	float alpha=behind?mix(.24,1.,smoothstep(.52,1.06,length((FRAGCOORD.xy-hero_xy)/zoom))):1.;
	COLOR=vec4(col,alpha);
}
