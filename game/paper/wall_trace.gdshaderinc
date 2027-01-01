uniform sampler2D plan : filter_nearest,repeat_disable;
#ifdef LOFT_PASS
const bool town_wall=false;
const bool tent=false;
#else
uniform bool town_wall;
uniform bool tent;
#endif
uniform ivec2 cap_stride=ivec2(0);

// 76、7B、A0 的左半格以及 77、7D、A1 的右半格是帐外留黑。
// 在求交时跳过，不能让这些空白像素成为覆盖别的图层的墙面。
bool tent_void(int tile,bool left){
	return left?(tile==118 || tile==123 || tile==160):(tile==119 || tile==125 || tile==161);
}

ivec4 wall_info(ivec2 cell) {
	cell*=max(cap_stride,ivec2(1));
	// 先钳制纹理地址，再判断越界。屏幕边缘的采样也必须落在有效纹理内。
	ivec2 safe_cell=clamp(cell,ivec2(0),textureSize(plan,0)-ivec2(1));
	ivec4 ids=ivec4(round(texelFetch(plan,safe_cell,0)*255.));
	return any(notEqual(safe_cell,cell))?ivec4(0):ids;
}

// 城墙原画每列 32 像素，前 8 行是压顶，余下 24 行为立面。沿纵向按半格求交。
int cap(ivec2 cell) {
#ifdef LOFT_PASS
	// 二层房间按原图一格一格绘制，取墙顶不需要帐篷和城墙的分格换算。
	return wall_info(cell).r;
#else
	if(cap_stride.x>0){
		ivec2 at=clamp(cell,ivec2(0),textureSize(plan,0)-ivec2(1));
		int lid=int(round(texelFetch(plan,at,0).r*255.));
		return any(notEqual(at,cell))?0:lid;
	}
	bool left=tent && (cell.x&1)==0;
	// 帐顶只留一道窄布边，前后两幅分别和侧帐的末端、起点相接。
	int strip=cell.y&3;
	if(tent)cell=ivec2(floor(vec2(cell)*vec2(.5,.25)));
	bool rear=town_wall && (cell.y&1)==0;
	if(town_wall)cell.y=int(floor(float(cell.y)*.5));
	if(cell.y>=textureSize(plan,0).y)return 0;
	int tile=wall_info(cell-ivec2(0,1)).r;
	if(tent){
		if(tent_void(tile,left))return 0;
		if(tile!=118 && tile!=119 && strip!=(cell.y==2?3:0))return 0;
	}
	// 横墙只有前半格是顶。06 在横墙起头时同样去掉后半格，延续段及末端保留整格。
	if(rear && tile!=0){
		ivec2 here=cell-ivec2(0,1);
		int prior=wall_info(here-ivec2(0,1)).r;
		if(prior==6)return 6;
		if(tile!=6)return 0;
		if(prior==0){
			int west=wall_info(here-ivec2(1,0)).r;
			int east=wall_info(here+ivec2(1,0)).r;
			if((west!=0 && west!=6) || (east!=0 && east!=6))return 0;
		}
	}
	return tile;
#endif
}

vec2 wall_units(){return tent?vec2(2.,4.):vec2(1.,town_wall?2.:1.);}
#include "trace_solid.gdshaderinc"

// upper_wall 是二层墙体的左右边界、楼板前缘、上段占总墙高的比例。
// 墙体绘制和家具遮挡都先测试二层，再从楼板高度往下测试一层。
// depth 始终是当前一层的局部深度，保留原图每一层的像素比例。
uniform vec4 upper_wall;
bool trace_wall(vec2 top,vec2 bottom,out ivec2 cell,out vec2 hit,out float depth,out int face,out bool upper){
	upper=false;
	if(upper_wall.w>0.){
		vec2 floor_ray=mix(top,bottom,upper_wall.w);
		vec2 delta=floor_ray-top;
		float start=max(0.,(top.y-upper_wall.z)/max(.000001,-delta.y));
		int cut=start>0.?1:0;
		if(top.x<upper_wall.x || top.x>=upper_wall.y){
			float edge=top.x<upper_wall.x?upper_wall.x:upper_wall.y-.00001;
			float side=abs(delta.x)<.000001?2.:(edge-top.x)/delta.x;
			if(side<0.)start=2.;
			else if(side>start){start=side;cut=2;}
		}
		if(start<1. && trace_solid(mix(top,floor_ray,start),floor_ray,cell,hit,depth,face)){
			if(float(cell.x)>=upper_wall.x && float(cell.x)<upper_wall.y){
				if(face==0)face=cut;
				depth=mix(start,1.,depth);
				upper=true;
				return true;
			}
		}
		top=floor_ray;
	}
	return trace_solid(top,bottom,cell,hit,depth,face);
}
