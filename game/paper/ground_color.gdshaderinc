// 低透视和正俯视共用。位置和灯位按地图格传入，水面和土石只做一次光照。
bool inside(vec2 p) {return all(greaterThanEqual(p,vec2(0.))) && all(lessThan(p,world_size));}
// 倒影以降低后的水面为镜面。用同一个投影反查原有立面，岸壁和桥板遮住的片段不采样。
vec4 reflected_wall(vec2 p,vec2 wave){
#ifdef PROJECTED_WATER
	return vec4(0.);
#elif defined(MOBILE_TERRAIN)
	// 倒影图按房屋的脚点预先合成。直接取镜面下方的同一处，避免逐片元遍历房屋。
	if(mirror_count==0)return vec4(0.);
	vec2 uv=(p+wave-vec2(.0,water_drop))/world_size;
	vec4 image=textureLod(reflection,uv,.57);
	float warm=smoothstep(.55,.93,image.r)*smoothstep(.4,.75,image.g);
	image.rgb+=evening*warm*vec3(1.35,.62,.08);
	return image;
#else
	vec2 d=p-eye;
	vec2 screen_pos=vec2(d.x+angle*d.y,d.y*foreshorten+water_drop)/(1.-falloff*d.y);
	for(int i=0;i<mirror_count;i++){
		vec4 rect=mirror_bounds[i];
		vec2 delta=rect.xy-eye;
		vec2 relative=screen_pos*(1.-falloff*delta.y);
		relative-=vec2(delta.x+angle*delta.y,delta.y*foreshorten+2.*water_drop);
		relative+=wave;
		if(relative.y<0. || relative.y>=rect.w || abs(relative.x)>=rect.z)continue;
		vec4 reflected=textureLod(reflection,(rect.xy+relative)/world_size,.57);
		float glow=smoothstep(.55,.93,reflected.r)*smoothstep(.4,.75,reflected.g);
		reflected.rgb+=evening*glow*vec3(1.35,.62,.08);
		return reflected;
	}
	return vec4(0.);
#endif
}

// 一代北岸倒影最远 30 个原画像素。按两排地块定位岸脚，跳过桥面和隔岸的水。
// 立面另有原图倒影，这里只从当前帧的地表图集取色。
vec3 reflected_bank(vec2 p,vec2 shift,vec3 color) {
	float depth=fract(p.y);
	vec2 north=vec2(p.x,floor(p.y)-.03125);
	if(!inside(north))return color;
	if(is_wet(north)){
		depth+=1.;
		north.y-=1.;
		if(depth>=1.875 || !inside(north) || is_wet(north))return color;
	}
	if(is_bridge(scenery(north*16.).x))return color;
	vec2 uv=p+shift-vec2(0.,depth*2.15);
	if(!inside(uv))return color;
	ivec3 land=scenery(uv*16.);
	if(land.x<0 || is_bridge(land.x) || is_water(land))return color;
	float fade=1.-smoothstep(5./16.,30./16.,depth);
	return mix(color,pixel(land.x,uv)*vec3(.57,.75,.81),(kind==0?.27:.46)*fade);
}

vec3 river(vec2 p,vec2 bank_uv,float t,out float fire) {
	// 大地图只平移净水格。其他场景继续按各自的原动画取样。
	vec2 pos=(floor(p*16.)+.5)/16.;
	bool fleet=bank_id==2 && !indoor;
	bool open_sea=kind==0 || fleet;
	vec3 src;
	float crest;
	if(kind==0){
		vec4 sample_color=world_water(p);
		src=sample_color.rgb;
		crest=sample_color.a;
	}else{
		int water_id=fleet?201:clear_water(scenery(pos*16.).x);
		if(is_bridge(water_id))water_id=city?84:99;
		src=pixel(water_id,pos);
		crest=smoothstep(.38,.75,src.g);
	}
	// 一代两套水色换算到本项目使用的 sRGB 画布。随日光变化的只是明暗和反射。
	vec3 low=open_sea?vec3(.055,.382,.584):vec3(.014,.484,.564);
	vec3 high=open_sea?vec3(.344,.737,.884):vec3(.515,.814,.851);
	// 一代的波光沿水面向东走，光隙固定在地图上。它有独立的光照时钟，
	// 不随 0x50 水格的水平循环重置。连续坐标避免移动镜头时整排亮斑同时跳动。
	vec2 sun_pos=kind==0?p:pos;
	vec2 flow=(sun_pos-vec2(.47*t,0.))*vec2(2.7,13.);
	float gap=smoothstep(.38,.78,noise2(vec2(sun_pos.x*.68+sun_pos.y*.53,sun_pos.y*.1)));
#ifdef PROJECTED_WATER
	// 亮斑很窄，先算各处的反光再沿投影取平均，保留光点且不隔行跳闪。
	vec2 span=water_row(p)*vec2(2.7,13.)*.4;
	vec3 samples=vec3(noise2(flow-span),noise2(flow),noise2(flow+span));
	float light=dot(samples,vec3(1./3.));
	float sky=dot(smoothstep(vec3(.69),vec3(.95),samples),vec3(1./3.));
#else
	float light=noise2(flow);
	float sky=smoothstep(.69,.95,light);
#endif
	fire=kind==0?sky*(.05+1.12*gap*gap):sky*(.05+.86*gap*gap)*(.44+.56*crest);
#ifdef PROJECTED_WATER
	// 水纹跨行平滑时，低频光照也按连续的水面坐标读取。岸边倒影仍对齐原图。
	float dapple=noise2(p*1.8);
#else
	float dapple=noise2(pos*1.8);
#endif
	vec3 blue=mix(low,high,crest*.83+light*.17);
	blue*=.86+.40*dapple;
	blue*=mix(.51,1.,smoothstep(.14,.34,src.g));
	// 赤壁连环船没有实体岸壁。大地图的反射纹理槽存的是水深，不能读成房屋。
	if(fleet)return mix(blue*vec3(.83,.94,1.06),vec3(.026,.218,.315),.29);
	if(inside(p)){
		vec2 shift=kind==0?vec2(0.):(light-.5)*vec2(.25,.10);
		blue=reflected_bank(pos,shift,blue);
		if(kind!=0){
			vec4 wall=reflected_wall(p,shift);
			blue=mix(blue,vec3(.026,.14,.21)+wall.rgb*vec3(.71,.68,.56),.54*wall.a);
		}
	}
	if(water_drop>.001)return waterline(blue,bank_uv,2.*light-1.,crest,src);
	return blue;
}

float firelight(vec2 p,vec2 ray,out float contact) {
	contact=0.;
	float lamp=0.;
	for(int i=0;i<fire_count;i++){
		vec2 d=p-fire_centers[i];
		float s=dot(d,d);
		if(s>16.)continue;
		float seed=dot(fire_centers[i],vec2(4.37,6.59));
		float flicker=1.+.095*sin(time_s*5.9+seed)+.08*sin(time_s*10.7-seed);
		float glow=bank_id==19?fixture_light(d,i,flicker):exp2(-s/(2.45*flicker));
		glow*=fire_visibility(fire_centers[i],d)*(1.-smoothstep(9.,16.,s));
		lamp+=glow*flicker;
		// 景帝陵的盆底由原图遮罩投影，壁灯没有落地支架。
		if(bank_id==19)continue;
		// 火源距精灵脚线 22 像素。底部 7 行透明，按精灵的实际投影对齐两只脚。
		vec2 base=fire_centers[i]+vec2(0.,22./16.)-eye;
		vec2 local=ray*(1.-falloff*base.y)-vec2(base.x+angle*base.y,base.y*foreshorten-7./16.);
		contact=max(contact,brazier_contact(local));
	}
	return lamp;
}

float ground_gain(float blur,float f,float grain){
	return 1.+fx*(1.-blur*.83)*(.32*(f-.48)+.16*(grain-.46));
}

vec3 ground_color(vec3 col,vec2 p,vec2 r,float z,float dy,float slope,vec3 mask,float fire){
	float lamp=mask.b*(1.+.048*sin(time_s*4.1+p.x*5.1));
	float fire_contact=0.;
	if(cave && fx>0.)lamp+=firelight(p,r,fire_contact);
	if(room_shadows){
#ifdef EXTERIOR_PASS
		col*=slope*room_occlusion(mask.rg);
#else
		col*=slope;
#endif
	}else{
		col*=mix(vec3(1.),vec3(.429,.498,.601),mask.r*fx*(1.-evening*.46));
		col*=slope*(1.-mask.g*.56*fx);
	}
	col=light_at(col,p,z,smoothstep(5.,14.,-dy),lamp);
#ifndef EXTERIOR_PASS
	if(room_shadows)col*=room_occlusion(mask.rg);
#endif
	if(z<=0.)col*=1.-fire_contact;
	col+=fx*fire*vec3(.83,.98,.95)*(1.-.58*evening)*(1.-mask.r*.62);
	return col;
}
