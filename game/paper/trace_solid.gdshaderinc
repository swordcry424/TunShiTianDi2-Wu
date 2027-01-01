// 调用者用 cap(cell) 指明顶面覆盖范围。城墙和石台沿同一条视线求交，转角不会漏出底图。
bool trace_solid(vec2 top,vec2 bottom,out ivec2 cell,out vec2 hit,out float depth,out int face) {
	cell=ivec2(floor(top));
	depth=0.;
	face=0;
	hit=top;
	if(cap(cell)!=0)return true;
	// 从顶面沿视线走到下一高度，取最先遇到的外表面。
	vec2 delta=bottom-top;
	vec2 dir=sign(delta);
	vec2 stride=1./max(abs(delta),vec2(.000001));
	vec2 edge=(step(vec2(0.),delta)-fract(top))*dir*stride;
	if(abs(delta.x)<.000001)edge.x=2.;
	if(abs(delta.y)<.000001)edge.y=2.;
	for(int i=0;i<28;i++){
		depth=min(edge.x,edge.y);
		// 底边接收恰好落在地面边界上的像素，包括两次除法的舍入误差。
		if(depth>1.000004)break;
		depth=min(depth,1.);
		bool lateral=edge.x<edge.y;
		vec2 axis=lateral?vec2(1.,0.):vec2(0.,1.);
		cell+=ivec2(axis*dir);
		edge+=axis*stride;
		if(cap(cell)==0)continue;
		face=lateral?2:1;
		hit=mix(top,bottom,depth);
		return true;
	}
	return false;
}
