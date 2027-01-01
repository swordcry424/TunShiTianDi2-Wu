#include "terrain_hit.gdshaderinc"
#include "wall_trace.gdshaderinc"

uniform float wall_rise=0.;

// 在有立墙或连续地形的地图绑定。立面传入脚线，台阶传入当前像素的实际交点。
// 向前墙顶反投影，洞口、窄缝和同一格中已分离的摆件底图都不挡视线。
uniform int cover_kind=-1;
bool terrain_blocks(vec2 ray,float denom,float object_y){
	if(wall_rise>0.){
		vec2 units=wall_units();
		vec2 top=map_point(ray.x,(ray.y+wall_rise)/denom)*units;
		vec2 bottom=map_point(ray.x,ray.y/denom)*units;
		ivec2 cell;
		vec2 hit;
		float depth;
		int face;
		bool upper;
		return trace_wall(top,bottom,cell,hit,depth,face,upper) && hit.y>units.y*(object_y+.0001);
	}
#if defined(INTERIOR_PASS) || defined(TOWN_PASS)
	// 房间和城镇只有墙体遮挡，不存在山石台面和树冠。
	return false;
#else
	if(stone_rise>0.){
		vec2 p=map_point(ray.x,ray.y/denom);
		float h=slope_point(ray,denom,p);
		// 沟底的箱子也会被前方中层台面遮住。交点是否在脚线之前与标高的正负无关。
		if(p.y>object_y+.0001)return true;
		if(h>.0001 && stone_art(p)!=0)return false;
	}
	if(cover_kind==5){
		vec2 p=map_point(ray.x,ray.y/denom);
		Grove tree=grove_hit(ray,denom,p);
		if(tree.tile>=0)return tree.point.y>object_y+.0001;
	}
	float cover_rise=cover_kind==5?STONE_PILE_RISE:ROCK_RISE;
	vec2 top=map_point(ray.x,(ray.y+lift*cover_rise)/denom);
	if(top.y<=object_y+.0001)return false;
	ivec3 tile=plan_cell(top*16.);
	return barrier_height(cover_kind,tile,layer(tile.x,top))>0.;
#endif
}
