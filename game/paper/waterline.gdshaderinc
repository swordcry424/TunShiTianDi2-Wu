// 大地图只在原版 0x50 水格内向右循环。
uniform float water_offset;
#ifdef PROJECTED_WATER
// 由 map_point 反推地表缓冲一行在水面上的跨度，水纹和波光共用。
// 岸边相邻片元可能已走了陆地分支，不能在这里使用屏幕导数。
vec2 water_row(vec2 p){
	vec2 d=p-eye;
	float scale=1.-falloff*d.y;
	float inv_denom=scale/(foreshorten+falloff*water_drop);
	return vec2(-angle-falloff*d.x,scale)*scene_pixel.y*inv_denom/zoom;
}
#endif

vec4 world_water(vec2 p){
#ifdef PROJECTED_WATER
	float width=scene_pixel.x*(1.-falloff*(p.y-eye.y))/zoom;
	vec2 dy=water_row(p);
	vec2 uv=fract(p)-vec2(water_offset,0.);
	// 水纹里最密的明暗行每两像素重复。两个采样中心最多相隔一行，
	// 远处剩余的压缩量交给原水格的缩小层，避免跳行及斜向拍频。
	vec2 tap=dy*min(.4,.5/(16.*dy.y));
	float lod=max(0.,log2(max(width,length(dy)*.5)*16.)+.2);
	return .5*(textureLod(water_tile,uv-tap,lod)+textureLod(water_tile,uv+tap,lod));
#else
	float x=(fract(p.x)-water_offset)*16.-.5;
	float weight=fract(x);
#ifndef MOBILE_TERRAIN
	// 桌面使用原生分辨率，只有像素边缘需要过渡。手机地表缓冲约为一格 16 个采样点。
	weight=clamp((weight-.5)*4.+.5,0.,1.);
#endif
	vec2 uv=vec2((floor(x)+.5)/16.,p.y);
	vec3 a=pixel(0x50,uv);
	vec3 b=pixel(0x50,uv+vec2(1./16.,0.));
	// 两个原像素分别算水色亮度再插值，避免阈值让整片水纹在半格时突然变亮。
	return mix(vec4(a,smoothstep(.38,.75,a.g)),vec4(b,smoothstep(.38,.75,b.g)),weight);
#endif
}

bool pool(vec2 p) {
	vec2 cell = surface_at(p).rg;
	return max(cell.r,cell.g)>.5;
}

// 岸影单独在水面按离岸距离衰减。用最近四个格子的投影，不能让切掉的角
// 留下一块直边阴影。圆弧仅控制柔影的衰减，实际岩壁仍用原图的逐像素轮廓。
float bank_distance(vec2 p,vec2 cell_mid){
	ivec3 tile=scenery(cell_mid*16.);
	if(is_water(tile) || is_bridge(tile.x))return 1.;
	vec2 q=p-cell_mid;
	int id=tile.x;
	if(bank_corner(id)){
		if(bank_left(id))q.x=-q.x;
		if(id==60 || id==61)q.y=-q.y;
		float r=bank_left(id)?.36:.45;
		if(min(q.x,q.y)>.5-r)return length(q-(.5-r))-r;
	}
	return length(max(abs(q)-.5,vec2(0.)));
}

vec3 waterline(vec3 color,vec2 p,float swell,float patchiness,vec3 water_texel) {
#ifdef MOBILE_TERRAIN
	// 离最近的两条格边都超过岸影宽度时，邻格不会投到本像素。
	vec2 delta=fract(p)-.5;
	vec2 dist=.5-abs(delta);
	float cast=float(is_bridge(scenery((p-vec2(.27,.15))*16.).x));
	if(world_slopes){
		vec2 at=(floor(p*16.)+.5)/16.;
		float depth=profile_at(at).g;
		float amount=depth<.64?.66:(depth<.78?.42:(depth<.92?.20:0.));
		float contact=depth<.56?.19:(depth<.70?.08:0.);
		return mix(color,water_texel,amount)*(1.-max(.34*cast,contact));
	}
	vec2 dir=sign(delta);
	ivec3 across=scenery((p+vec2(dir.x,0.))*16.);
	ivec3 along=scenery((p+vec2(0.,dir.y))*16.);
	if(is_water(across) || is_bridge(across.x))dist.x=1.;
	if(is_water(along) || is_bridge(along.x))dist.y=1.;
	float near_bank=min(dist.x,dist.y);
	float shade=1.-smoothstep(-.04,.36,near_bank);
	float lip=1.-smoothstep(.005,.052,abs(near_bank-.055-.022*swell));
	return color*(1.-.37*shade-.29*cast)+vec3(.042,.10,.10)*lip*smoothstep(.30,.67,patchiness);
#else
	if(world_slopes){
		// 岸影固定在陆地坐标，近岸与开阔水面使用同一个移动的原图像素。
		vec2 at=(floor(p*16.)+.5)/16.;
		float depth=profile_at(at).g;
		float shade=max(surface_at(at-vec2(.27,.15)).g,.60*surface_at(at).g);
		float amount=depth<.64?.66:(depth<.78?.42:(depth<.92?.20:0.));
		// 在水侧沿原岸线压暗近岸两档，草地不参与偏移。
		float contact=depth<.56?.19:(depth<.70?.08:0.);
		return mix(color,water_texel,amount)*(1.-max(.34*shade,contact));
	}
	if(natural_bank() || city){
		vec2 base=floor(p)+.5;
		vec2 dir=step(base,p)*2.-1.;
		float dist=min(bank_distance(p,base),bank_distance(p,base+dir));
		dist=min(dist,min(bank_distance(p,base+vec2(dir.x,0.)),bank_distance(p,base+vec2(0.,dir.y))));
		float cast=surface_at(p-vec2(.27,.15)).g;
		if(city)cast=max(cast,.52*surface_at(p).g);
		float ao=1.-smoothstep(-.04,.36,dist);
		float lip=1.-smoothstep(.005,.052,abs(dist-.055-.022*swell));
		return color*(1.-.37*ao-.29*cast)+vec3(.042,.10,.10)*lip*smoothstep(.30,.67,patchiness);
	}
	vec2 q=fract(p);
	float dist=1.;
	if(!pool(p-vec2(0.,1.)))dist=min(dist,q.y);
	if(!pool(p+vec2(0.,1.)))dist=min(dist,1.-q.y);
	if(!pool(p-vec2(1.,0.)))dist=min(dist,q.x);
	if(!pool(p+vec2(1.,0.)))dist=min(dist,1.-q.x);
	// 岸脚连续变暗。岸沿一线碎光随波动，桥影投到水面而非两侧道路。
	float a=1.-smoothstep(.01,.46,dist);
	vec2 cast=p-vec2(.27,.15);
	vec2 cover=surface_at(cast).rg;
	float bridge=max(cover.g,.52*surface_at(p).g);
	float shade=max(bridge,.42*(1.-cover.r));
	float lip=1.-smoothstep(.006,.046,abs(dist-.058-.024*swell));
	color*=1.-a*.43-shade*.39;
	color+=vec3(.22,.49,.49)*lip*smoothstep(.30,.67,patchiness)*(1.-bridge*.7);
	return color;
#endif
}

