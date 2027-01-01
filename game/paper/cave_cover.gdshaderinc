// 视线与洞窟地面使用同一计划图。脚点前的墙顶才遮挡，不能用整格矩形裁掉洞口或墙角。
uniform float foot_level;
bool cave_hides(vec2 ray,vec2 base){
	float denom=foreshorten+falloff*ray.y;
	if(stone_rise>0.){
		vec2 p=map_point(ray.x,ray.y/denom);
		float h=slope_point(ray,denom,p);
		// 高台沿用原来的人物透影。沟底前的中层地面则会遮住脚，梯子本身不能遮挡人。
		if(h>.0001 && stone_art(p)!=0)return false;
		if(foot_level<-.001 && h>foot_level+.01 && p.y>base.y+.001)return true;
	}
	float height=lift*ROCK_RISE;
	if(height<=foot_level)return false;
	vec2 top=map_point(ray.x,(ray.y+height)/denom);
	if(top.y<=base.y+.0001)return false;
	ivec3 tile=plan_cell(top*16.);
	return barrier_height(4,tile,layer(tile.x,top))>0.;
}
