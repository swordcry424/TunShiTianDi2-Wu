// 水与道路共用同一透视变换。water_drop 是垂直高差在屏幕上的分量，单位为格。
// 普通直岸走整格。首次接触转角才进入原图像素格，沿视线找到第一个未镂空的岸点。
// 正面和侧向转镜共用命中高度，沿缺角能直接看到下面的同帧水纹。
vec3 corner_face(vec2 start,vec2 d,out bool timber){
	timber=false;
	vec2 p=start*16.;
	vec2 delta=d*16.;
	vec2 cell=floor(p);
	vec2 dir=sign(delta);
	vec2 stride=1./max(abs(delta),vec2(.000001));
	vec2 next=(step(vec2(0.),delta)-fract(p))*dir*stride;
	if(abs(delta.x)<.000001)next.x=2.;
	if(abs(delta.y)<.000001)next.y=2.;
	for(int i=0;i<32;i++){
		float t=min(next.x,next.y);
		if(t>=1.)break;
		vec2 axis=next.x<next.y?vec2(1.,0.):vec2(0.,1.);
		cell+=axis*dir;
		next+=axis*stride;
		vec2 here=(cell+.5)/16.;
		vec2 tile=surface_at(here).rg;
		if(tile.r>.5 || (tile.g>.5 && t>.32))continue;
		timber=tile.g>.5;
		return vec3(-axis*dir,t);
	}
	return vec3(0.,0.,1.);
}

// 从路面交点走向河面交点，只在跨过格线时测试一次遮挡。
// 返回最先碰到的岸或桥侧的外法向及高度比例。水位以下和桥板下方可透过。
vec3 first_face(vec2 start,vec2 end_pos,out bool timber) {
	timber=false;
	vec2 d=end_pos-start;
#ifdef MOBILE_TERRAIN
	// 默认俯角下一次水位落差不到一格。只沿实际跨过的格线走，不再先扫描世界海岸。
	// 转角仍沿原图遮罩逐像素求交，保留两侧的圆角和桥板下的空隙。
	vec2 dir=sign(d);
	vec2 stride=1./max(abs(d),vec2(.000001));
	vec2 next=(.5-dir*(fract(start)-.5))*stride;
	if(!world_slopes && bank_corner(scenery(start*16.).x))return corner_face(start,d,timber);
	for(int i=0;i<6;i++){
		float t=min(next.x,next.y);
		if(t>=1.)break;
		vec2 axis=next.x<next.y?vec2(1.,0.):vec2(0.,1.);
		next+=axis*stride;
		vec2 q=start+d*(t+.0001);
		ivec3 tile=scenery(q*16.);
		bool bridge=is_bridge(tile.x);
		if(!world_slopes && bank_corner(tile.x))return corner_face(start,d,timber);
		if(bridge?t>.32:(world_slopes || is_water(tile)))continue;
		timber=bridge;
		return vec3(-dir*axis,t);
	}
	return vec3(0.,0.,1.);
#else
	// 两个世界海岸角跨格走斜线，在原来的水色边缘闭合侧面。
	if(kind==0 && !world_slopes){
		for(int i=1;i<=12;i++){
			float t=float(i)/12.;
			vec2 q=start+d*t;
			int id=scenery(q*16.).x;
			if((id==74 || id==75) && !is_wet(q))return vec3(id==74?1.:-1.,1.,t);
		}
	}
	if(bank_corner(scenery(start*16.).x))return corner_face(start,d,timber);
	vec2 cell_pos=floor(start);
	vec2 side=sign(d);
	vec2 stride=1./max(abs(d),vec2(.000001));
	vec2 next=(step(vec2(0.),d)-fract(start))*side*stride;
	if(abs(d.x)<.000001)next.x=2.;
	if(abs(d.y)<.000001)next.y=2.;
	for(int i=0;i<16;i++) {
		float t=min(next.x,next.y);
		if(t>=1.)break;
		vec2 axis=next.x<next.y?vec2(1.,0.):vec2(0.,1.);
		cell_pos+=axis*side;
		next+=axis*stride;
		if(bank_corner(scenery((cell_pos+.5)*16.).x))return corner_face(start,d,timber);
		vec2 tile=surface_at(cell_pos+.5).rg;
		if(kind==0){
			int raw_id=scenery((cell_pos+.5)*16.).x;
			if(raw_id==74 || raw_id==75)continue;
		}
		if(world_slopes && tile.g<.5)continue;
		if(tile.r>.5)continue;
		if(tile.g>.5 && t>.32)continue;
		timber=tile.g>.5;
		return vec3(-axis*side,t);
	}
	return vec3(0.,0.,1.);
#endif
}

// 28/2E/2F/3A 的上八行为草，余下八行为原版岸壁。57、50、51 的
// 旧阴影和树根要先剥离，再用其下的草岸作为岸唇，不能采到第 15 行的墨线。
bool grass_cut(int id){
	return kind==5 && (id==40 || id==46 || id==47 || id==58);
}
// 原画转弯处的暗线属于落差。将内角和外角的顶面补到岸沿，断面单独向下展开。
int bank_top(int id,inout vec2 at){
	// 59、5B 的侧边像素留在立面。顶面取同一套 5A 草地，94 的草地来自原分层。
	if(city && (id==0x59 || id==0x5b))return 0x5a;
	if(grass_cut(id)){
		if(fract(at.y)>=.5)at.y-=.5;
		if(id==46 || id==47)return 40;
	}
	if(kind==5 && (id==43 || id==48) && fract(at.x)>=.75)return 32;
	if(cave_bank()){
		if(id==56 || id==62 || id==63){
			if(fract(at.y)>=.5)at.y-=.5;
			return 56;
		}
		if((id==60 || id==61) && fract(at.y)<.375)return 24;
	}
	if(dirt_bank() && (id==0x6f || id==0x7b || (bank_id==15 && id==101))){
		if(fract(at.y)>=.5)at.y-=.5;
		return 102;
	}
	return id;
}

vec3 bank_face(vec2 hit,vec3 face,bool timber) {
	float u=abs(face.x)>.5?hit.y:hit.x;
	float v=face.z;
	float sun=dot(face.xy,vec2(-.66,-.54));
	if(kind==5){
		vec2 inside=hit-face.xy/32.;
		int t=floor_id(scenery(inside*16.).x,inside);
		// 沿拐角原图向下展开。转向侧岸时只在侧面续接同组的土层。
		if(!grass_cut(t) || abs(face.x)>.5)t=40;
		vec3 bank=pixel(t,vec2(u,.5+.5*v));
		float soaked=smoothstep(.64,1.,v);
		bank*=1.+fx*(.065+.15*sun-.12*soaked);
		bank+=fx*vec3(.072,.043,.017)*smoothstep(.13,.43,v)*(1.-soaked);
		bank+=fx*vec3(.015,.058,.072)*soaked;
		return bank;
	}
	if(!timber && (cave_bank() || dirt_bank())){
		vec2 land=hit-face.xy/32.;
		int id=scenery(land*16.).x;
		if(bank_id==15 && face.y>.5 && scenery((hit+face.xy/32.)*16.).x==101)
			return pixel(101,vec2(u,.5*v))*(1.-.10*fx*v);
		if(cave_bank()){
			if(abs(face.x)>.5 || (id!=62 && id!=63))id=56;
		}else if(abs(face.x)>.5 || (id!=111 && id!=123))id=102;
		vec3 soil_color=pixel(id,vec2(u,.5+.5*v));
		float wet=smoothstep(.63,1.,v);
		return soil_color*(1.+fx*(.12*sun-.13*wet))+fx*wet*vec3(.013,.052,.061);
	}
	if(timber) {
		// 沿用 69 号木桥的板纹与边梁，桥侧只占高差的上三分之一。
		vec3 wood=pixel(scenery((hit-face.xy/32.)*16.).x,vec2(u,v*.75));
		return wood*(.63+.19*sun-.62*v);
	}
	// 迎面岸壁逐格展开 59–5C 的下八行，左右拐角各自保留原来的轮廓。
	vec2 land=hit-face.xy/32.;
	int edge=int(round(surface_at(land).b*255.));
	int tile=edge==5 ? 148 : (edge>0 ? 88+edge : 90);
	bool turn=city && bank_corner(tile);
	// 弧边的侧面接直岸土层，避免把已抠掉的黑底再贴回侧面。
	if(turn && abs(face.x)>.5)tile=0x5a;
	vec3 base=pixel(tile,vec2(u,.5+v*.5));
	if(!city){
		// 村落、外野和洞窟各取自己的岸沿，水下逐渐转入深水色。
		vec2 edge_uv=fract(land);
		if(abs(face.y)>.5)edge_uv.y=face.y>0.?.50+v*.49:.49-v*.48;
		else edge_uv.x=face.x>0.?.50+v*.49:.49-v*.48;
		int t=scenery(land*16.).x;
		if((kind==6 || kind==9) && t==102)
			base=pixel(t,vec2(u,.5+.5*v));
		else base=soil(floor(land)+edge_uv)*mix(.87,.42,v);
	}
	if(abs(face.x)>.5 || edge==0) {
		// 左右岸的原图只有外侧一列，保留该列，再转向续接原草岸断面。
		vec3 lip=turn?pixel(0x5a,vec2(land.x,fract(land.y)*.5)):soil(land);
		base=mix(lip,base,smoothstep(.01,.38,v));
	}
	float wet=smoothstep(.64,1.,v);
	base*=1.+fx*(.16*sun-.12*wet);
	base+=fx*vec3(.012,.061,.078)*wet*(.65+.35*sin(13.*u+time_s*2.));
	return base;
}

#include "waterline.gdshaderinc"
// 42–4B 用原始 FC 图集识别轮廓。水纹换帧不能改变岸边位置。
const int TURF=0;
const int SHORE_INK=1;
const int OPEN_WATER=2;

int coast_material(int id,vec2 p){
	if(id==0x50 || id==0x64 || is_bridge(id))return OPEN_WATER;
	if(id<66 || id>75)return TURF;
	int tag=int(round(texelFetch(atlas,texel(id,p),0).r*255.));
	if((tag & 8) != 0)return OPEN_WATER;
	return (tag & 16) != 0?TURF:SHORE_INK;
}
vec3 pixel_shore(int id,vec2 p){
	vec2 at=(floor(p*16.)+.5)/16.;
	// 紧邻水纹的黑像素取深青，靠草一侧用更暗的一档，内陆点纹保留深草色。
	bool next_water=false;
	for(int i=0;i<4;i++){
		vec2 step_px=i==0?vec2(0.,1.):(i==1?vec2(0.,-1.):(i==2?vec2(1.,0.):vec2(-1.,0.)));
		vec2 q=at+step_px/16.;
		if(coast_material(scenery(q*16.).x,q)==OPEN_WATER){next_water=true;break;}
	}
	vec3 original=pixel(id,at);
	vec3 ink=profile_at(at).g<.22 && !next_water
		?pixel(1,at)*vec3(.47,.58,.5)
		:mix(original,pixel(80,at),next_water?.46:.24);
	return mix(original,ink,fx);
}
