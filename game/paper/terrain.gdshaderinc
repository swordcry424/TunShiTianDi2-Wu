// 地图格网、邻屏和室外延伸与俯视版共用。立面按各库遮罩拆除，底图仍逐帧读原图集。
uniform sampler2D atlas : filter_nearest,repeat_disable;
uniform int kind;
uniform int bank_id;
uniform bool city;
ivec3 scenery(vec2 p) {
	ivec3 tile=plan_cell(p);
	// 65 上半格的土岸与下半格的水纹共用一个地形编号。
	if(bank_id!=15 && (kind==6 || kind==9) && tile.x==101 && mod(p.y,16.)>=8.)tile.x=99;
	return tile;
}
bool is_water(ivec3 v){return v.z>0;}
#include "res://game/rendering/canvas_units.gdshaderinc"
// 普通像素仍由 texelFetch 精确读取，只有手机透视面在像素交界处用线性采样。
uniform sampler2D art : filter_linear,repeat_disable;
uniform int phase;
uniform bool temple;
uniform bool court;
uniform bool streamed;
uniform vec2 shadow_origin;
uniform sampler2D shadow_map : filter_linear,repeat_disable;
#include "res://game/rendering/fire_shadow.gdshaderinc"
uniform int fire_count;
uniform vec2 fire_centers[16];

#include "res://game/rendering/map_motion.gdshaderinc"
vec3 pixel(int id,vec2 p) {
	return map_ink(art,texel(max(id,0),p),phase);
}
#include "water_ids.gdshaderinc"
#ifdef MOBILE_TERRAIN
uniform int bank_insets[8];
#endif
bool cut_bank(int id,vec2 p){
	if(!bank_corner(id))return false;
	ivec2 uv=ivec2(floor(fract(p)*16.));
	bool left=bank_left(id);
	bool north=id==60 || id==61;
	int inset=left?uv.x:15-uv.x;
	if(inset>=8 || (uv.y<8)!=north)return false;
#ifdef MOBILE_TERRAIN
	int slot=north?id-58:(id==148?2:(left?0:1));
	return inset<((bank_insets[uv.y&7]>>(slot*4))&15);
#else
	ivec2 base=ivec2(id%16,id/16)*16;
	for(int i=0;i<8;i++){
		if(i>inset)break;
		vec3 src=texelFetch(atlas,base+ivec2(left?i:15-i,uv.y),0).rgb;
		if((int(round(src.r*255.)) & 2) != 0)return false;
	}
	return true;
#endif
}

vec3 surface_at(vec2 p) {
	ivec3 v=scenery(p*16.);
	bool bridge=is_bridge(v.x);
	// 7C 左半原带墙影，右半与 5A 同纹。94 向右转。岸壁下半幅都不应翻到顶面。
	int edge=city && v.x>=89 && v.x<=92 ? v.x-88 : (city && v.x==148 ? 5 : 0);
	if(city && v.x==124)edge=2;
	// 4A、4B 岸角半格是水，通行属性却属于草地。以原图水色确定轮廓。
	bool coast=kind==0 && (v.x==74 || v.x==75);
	bool wet=is_water(v);
	if(coast){
		vec3 raw=texelFetch(atlas,texel(v.x,p),0).rgb;
		wet=(int(round(raw.r*255.)) & 4) != 0;
	}
	if(bank_id!=15 && (kind==6 || kind==9) && v.x==101 && fract(p.y)<.5)wet=false;
	if(!wet && cut_bank(v.x,p))wet=true;
	return vec3(float(wet && !bridge),float(bridge),float(edge)/255.);
}
bool is_wet(vec2 p) {return surface_at(p).r>.5;}
uniform bool finite_map=false;
bool empty_space(int id) {
	return id<0 || ((indoor || cave || finite_map) && id==8);
}
int floor_id(int id,vec2 p) {
	if(id<0 || is_bridge(id))return id;
	if(kind==0 && (id==74 || id==75))return 1;
	if(bank_id==7 && (id==214 || id==215))return id;
	ivec3 part=layer(id,p);
	return part.y>0 ? part.y : id;
}
vec3 soil(vec2 p) {
	return pixel(floor_id(scenery(p*16.).x,p),p);
}
// 连片山林不分割成独立精灵。高处保持原图相位，边缘取同一片岩层或树冠的下沿。
float height_of(ivec3 tile,vec2 p){
	if(tile.x<0 || is_water(tile) || (tile.x==8 && cave))return 0.;
	ivec3 part=layer(tile.x,p);
	if(kind==0){
		if(part.x==7)return part.z<=6?.20:.44;
		if(part.x==8)return .29;
	}
	return barrier_height(kind,tile,part);
}
float relief_point(vec2 ray,float denom,inout vec2 p,out float side) {
	side=1.;
	if(!streamed)return 0.;
	float peak=kind==0?.44:(kind==5?STONE_PILE_RISE:ROCK_RISE);
	vec2 top=map_point(ray.x,(ray.y+lift*peak)/denom);
	float h=height_of(scenery(top*16.),top);
	if(h>=peak-.001){p=top;return h;}
	if(kind==0){
		// 松林和矮丘比石峰低，不能把整条山脊套用到山脚。
		for(int i=0;i<2;i++){
			float v=i==0?.29:.20;
			vec2 q=mix(p,top,v/peak);
			if(abs(height_of(scenery(q*16.),q)-v)<.001){p=q;return v;}
		}
	}
	h=height_of(scenery(p*16.),p);
	if(h<=0.)return 0.;
	// 同一原格跨过侧边时，沿视线追到遮罩内的最后一行，避免重复整块山石。
	vec2 a=p;
	vec2 b=mix(p,top,h/peak);
	for(int i=0;i<3;i++){
		vec2 q=(a+b)*.5;
		if(height_of(scenery(q*16.),q)>=h)a=q;
		else b=q;
	}
	side=mix(1.,.66+.22*length(a-p)/max(.001,length(top-p)),fx);
	p=mix(p,a,.64);
	return h;
}

// 景帝陵。原图每四个像素是一阶，最内侧与后墙下半格齐高。
// 由高到低求视线与踏面、前沿、侧沿的交点。立面仍取本阶边线的原图像素。
uniform int tomb_count=0;
uniform vec4 tomb_steps[3];
bool tomb_hit(vec2 ray,float denom,inout vec2 p,inout vec2 art_at,inout float z,inout float shade,out bool tread){
	tread=false;
	vec2 path=vec2(-falloff*ray.x-angle,1.)/denom;
	float rise=ROCK_RISE*lift;
	vec2 top=p+path*rise;
	for(int j=0;j<tomb_count;j++){
		vec4 box=tomb_steps[j];
		if(top.y<box.y || p.y>=box.w || max(p.x,top.x)<box.x || min(p.x,top.x)>=box.z)continue;
		// 两侧阶沿和正面等距内收。地图西缘截断的原图没有左阶。
		float mid=.5*(box.z+box.x);
		float dz=rise*.25;
		for(int i=4;i>=0;i--){
			float inset=float(i)*.25;
			vec2 lo=vec2(box.x+(box.x>0.?inset:0.),box.y);
			vec2 hi=vec2(box.z,box.w)-inset;
			float h=dz*float(i);
			vec2 q=p+path*h;
			if(all(greaterThanEqual(q,lo)) && all(lessThan(q,hi))){
				art_at=q;
				p=q;
				z=h;
				tread=true;
				if(i<4){
					// 正面第一行深色像素已经展开成立面，踏面取紧接着的三行。
					float back=box.w-inset-.25;
					if(q.y>=back)art_at.y=back+.0625+(q.y-back)*.75;
					float depth=min(box.w-q.y,box.z-q.x);
					if(box.x>0.)depth=min(depth,q.x-box.x);
					float v=(depth-inset)*4.;
					// 顶缘受光，靠上一级立面的根部压暗。
					float bevel=1.09-.29*smoothstep(.22,1.,v);
					float side_fill=smoothstep(0.,.24,box.w-q.y-(box.z-q.x));
					shade=mix(1.,bevel*(1.+side_fill*.22),fx);
				}
				return true;
			}
			if(i==0)break;
			// 侧边与正面相交时，取视线先碰到的那一面。
			float side=abs(path.x)<.00001?1e5:((path.x>0.?hi.x:lo.x)-p.x)/path.x;
			float front=(hi.y-p.y)/path.y;
			float t=min(side,front);
			if(t<h-dz || t>h)continue;
			q=p+path*t;
			if(q.y<lo.y || q.x<lo.x-.00001 || q.x>hi.x+.00001)continue;
			p=q;
			z=t;
			vec2 edge=clamp(q,lo+.03125,hi-.03125);
			float v=(h-t)/dz;
			if(front<=side){
				art_at=vec2(edge.x,hi.y+.03125);
				shade=mix(1.,1.20-.41*v,fx);
			}else{
				art_at=vec2(q.x<mid?lo.x-.03125:hi.x+.03125,edge.y);
				shade=mix(1.,(q.x<mid?.89:1.2)*(1.-.24*v),fx);
			}
			return true;
		}
	}
	return false;
}
