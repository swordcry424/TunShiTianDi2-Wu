#define EXTERIOR_PASS
#ifndef MOBILE_TERRAIN
#define VIEW_WORLD
#define VIEW_CAVE
#define VIEW_CLIFF
#define VIEW_GROVE
#endif
#include "sun.gdshaderinc"
#include "ground_surface.gdshaderinc"

// 取原始树叶的两档明暗，近处保留枝叶簇的朝向，远处只保留整片林缘的明暗。
// 只改变受光，不使纹理或树梢随镜头、时间偏移。
float canopy_light(vec2 at,float level){
	vec2 foliage_uv=(floor(at*16.)+.5)/16./world_size;
	vec2 dir=vec2(.19,.16)/world_size;
	vec4 front=textureLod(shades,foliage_uv+dir,0.);
	vec4 back=textureLod(shades,foliage_uv-dir,0.);
	float rim=textureLod(shades,foliage_uv,1.25).r;
	float top=smoothstep(BOLE,CANOPY,level);
	float edge=(front.r-back.r)*.29-.57*(1.-rim);
	return (.91+.21*top)*clamp(1.+(.74+.26*top)*(edge),.57,1.32);
}
void fragment(){
	vec2 r=(FRAGCOORD.xy*scene_pixel-pivot)/zoom;
	float denom=foreshorten+falloff*r.y;
	vec2 p=map_point(r.x,r.y/denom);
	vec2 sample_p=p;
	float slope=1.;
	float z=0.;
	int tree=-1;
	int stone=0;
	int cliff=0;
	bool deck=false;
	vec2 water_uv=p;
	bool upright=false;
#ifdef VIEW_WORLD
	bool on_bridge=world_slopes && is_bridge(scenery(p*16.).x);
	upright=world_slopes && world_upright(r,denom,p);
	if(upright)sample_p=p;
#endif
#ifdef VIEW_CAVE
	if(!upright && stone_rise>0.){
		z=slope_point(r,denom,p);
		sample_p=p;
		if(z>.0001){
			stone=stone_art(p);
			deck=z>.94*stone_rise;
			stone_coords(stone,sample_p,z/stone_rise);
		}
		if(stone!=0)slope=stone_tone(z);
	}
#endif
#ifdef VIEW_CLIFF
	if(cliff_rise>0.){
		cliff=cliff_hit(r,denom,p,sample_p,z,slope);
	}
#endif
#ifdef VIEW_GROVE
	if(cliff_rise<=0. && kind==5){
		Grove hit=grove_hit(r,denom,p);
		tree=hit.tile;
		if(tree>=0){
			z=hit.z;
			slope=mix(1.,hit.shade,fx);
			p=hit.point;
			sample_p=hit.uv;
		}else{
			z=relief_point(r,denom,p,slope);
			sample_p=p;
		}
	}
#endif
#ifdef VIEW_CAVE
	if(cliff_rise<=0. && kind!=5 && stone==0 && !world_slopes && z>=-.0001){
		bool tread=false;
		if(tomb_count>0 && tomb_hit(r,denom,p,sample_p,z,slope,tread)){
			deck=tread;
		}else{
			z=relief_point(r,denom,p,slope);
			sample_p=p;
		}
	}
#endif
	vec3 tile=(tree>=0 || upright || stone!=0 || cliff!=0)?vec3(0.):surface_at(p);
	bool wet=tile.r>.5;
	bool ink=false;
#ifdef VIEW_WORLD
	if(world_slopes && !on_bridge && !upright){
		int material=coast_material(scenery(p*16.).x,p);
		wet=material==OPEN_WATER;
		ink=material==SHORE_INK;
	}
#endif
	bool fleet=bank_id==2 && !indoor;
	if(fleet)wet=true;
	bool timber=false;
	vec3 face=vec3(0.,0.,1.);
#ifdef VIEW_WORLD
	if(world_slopes && wet){
		// 桥板仍在平地标高。水从桥下穿过，桥梁单独保留厚度。
		water_uv=map_point(r.x,(r.y-water_drop)/denom);
		vec3 bridge_face=first_face(p,water_uv,timber);
		if(timber && bridge_face.z<1.){
			face=bridge_face;
			p=mix(p,water_uv,face.z);
		}
	}
#endif
	if(!world_slopes && wet && !fleet && water_drop>.001) {
		vec2 water=map_point(r.x,(r.y-water_drop)/denom);
		face=first_face(p,water,timber);
		p=mix(p,water,face.z);
	}
	float dy=p.y-eye.y;
	vec2 px=floor(p*36.)/36.;
	float blur=dof*smoothstep(4.3,13.,-dy);
	vec3 mask=vec3(0.);
	if(streamed){
		vec2 shadow_uv=(p*16.-shadow_origin)/vec2(textureSize(shadow_map,0));
		if(!upright && (z<=0. || deck) && all(greaterThan(shadow_uv,vec2(0.))) && all(lessThan(shadow_uv,vec2(1.))))
			mask.rg=texture(shadow_map,shadow_uv).rg;
	}else if(cliff==0)mask=ground_shadows(p);
	float f=noise2(px*vec2(.70,.65));
	float grain=noise2(px*3.1);
	float fire=0.;
	vec3 col;
	int id=cliff!=0?cliff:(stone!=0?stone:scenery(sample_p*16.).x);
	if(tree>=0)id=tree;
	bool blank=empty_space(id);
	// 坡面沿原图明暗受光，不再吃到自身给沟底投出的影子。柔化后的投影也不能跨过台沿。
	if(stone_rise>0. && stone==0 && terrace_face(id)){
		mask.rg=vec2(0.);
		float level=clamp(-z/(lift*ROCK_RISE),0.,1.);
		slope*=mix(1.,1.04-.30*level,fx);
	}
	if(face.z<1.){
		col=bank_face(p,face,timber);
		mask.rg*=.45;
#ifdef VIEW_WORLD
	}else if(ink){
		col=pixel_shore(id,p);
#endif
	}else if(wet){
		// 岸线用固定陆地坐标，反光和波纹只在独立水面上移动。
		if(!world_slopes)water_uv=p;
		col=river(water_uv,p,time_s,fire);
		col=mix(col,vec3(.08,.38,.47),.51*blur);
		fire*=1.-blur*.81;
		if(fx<.5)col=kind==0?world_water(p).rgb:pixel(clear_water(id),p);
	}else{
		bool mud_bank=(kind==6 || kind==9) && id==102;
		if(water_drop>.001 && (tile.b>0. || mud_bank) && fract(sample_p.y)>=.5)sample_p.y-=.5;
		// 石台踏面仍按分层表取底图，宝箱由抬高后的独立立面绘制一次。
		int ground=(cliff!=0 || stone!=0 || (z>0. && streamed && !deck))?id:floor_id(id,sample_p);
		if(water_drop>.001)ground=bank_top(ground,sample_p);
#ifdef VIEW_WORLD
		if(world_slopes){
			ivec3 part=layer(id,sample_p);
			bool solid=upright || ((part.x==7 || part.x==8) && !stands(id,part));
			// 洞口外角仍属于山体。与俯视图共用原图分层指定的 03 岩面，保留拱门内的黑色。
			if(part.x==7 && part.y==3)ground=part.y;
			else if(solid || (id>=66 && id<=75))ground=id;
			// 仅让原图遮罩内的山体、树冠参与明暗起伏。草地、林缘与山脚共用固定的格网。
			if(solid){
				slope=1.;
				if(upright && part.x==8)slope*=1.+fx*(.095-.22*smoothstep(.08,.94,fract(sample_p.y)));
				mask.rg=vec2(0.);
			}
		}
#endif
#ifdef VIEW_CAVE
		if(stone_rise>0. && !deck)slope*=1.-fx*stone_shadow(p)*(1.-smoothstep(0.,.35,z/stone_rise));
#endif
		col=projected_pixel(ground,sample_p,r,denom);
#ifdef VIEW_GROVE
		if(tree>=0){
			float level=z/lift;
			float under=tree_base(tree)?.71+.24*smoothstep(.0,.32,level):canopy_light(p,level);
			slope*=mix(1.,under,fx);
		}else if(kind==5 && fx>.5 && z<=0. && inside(p)){
			// 树冠软投影与枝根接触影分开取样。以树干下半部的实际轮廓压住草地。
			float ao=textureLod(shades,(p-vec2(.29,.31))/world_size,1.32).a;
			float root=textureLod(shades,(p-vec2(.025,.28))/world_size,.18).b;
			float base=textureLod(shades,(p-vec2(.14,.49))/world_size,.68).b;
			mask.r=max(mask.r,max(ao*.87,base*1.14));
			mask.g=max(mask.g,min(1.,root*1.19+base*.72));
		}
#endif
		// 原始火色的底层仍在地面上，只压低火区余烬，草地散点和边界不变。
		if(fire_lit && fx>.5 && cliff==0){
			float fuel=field_heat(floor(sample_p*16.)/16.+vec2(.03125),0.);
			if(fuel>.01){
				col=col*vec3(.49,.26,.25)+vec3(.091,.014,.022);
			}
		}
#ifdef VIEW_CAVE
		if(stone!=0 && !deck){
			float level=clamp(z/stone_rise,0.,1.);
			if(stone==127)slope=mix(1.,1.22,fx);
			else{
				col=mix(pixel(120,sample_p),col,smoothstep(.002,.17,level));
				if(stone!=6 && stone!=7)col=mix(col,pixel(6+(int(floor(p.x))&1),p),smoothstep(.84,.998,level));
			}
		}
#endif
		if(blur>.001 && !(world_slopes && id>=66 && id<=75)){
			col=ground_focus(col,ground,sample_p,blur);
		}
		if(tile.g>.5)mask.r*=.61;
		if(!indoor)col*=ground_gain(blur,f,grain);
	}
	col=ground_color(col,p,r,z,dy,slope,mask,fire);
	COLOR=vec4(blank?vec3(0.):col,1.);
}
