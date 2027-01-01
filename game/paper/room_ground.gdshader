shader_type canvas_item;
render_mode unshaded;
#define INTERIOR_PASS
#include "sun.gdshaderinc"
#include "ground_surface.gdshaderinc"
uniform float high;
#include "dais.gdshaderinc"

// 仅用于室内。连环船与房屋共用图集，仍由室外地面处理。
void fragment(){
	vec2 r=(FRAGCOORD.xy*scene_pixel-pivot)/zoom;
	float denom=foreshorten+falloff*r.y;
	vec2 p=map_point(r.x,r.y/denom);
	vec2 sample_p=p;
	float slope=1.;
	float z=0.;
	int room_art=-1;
	if(court){
		// 大殿有单厅和带侧室两种平面，台面采用相对王座的局部坐标。
		vec2 origin=vec2(center-7.5,0.);
		Surface step_hit=hall_surface(map_point(r.x,(r.y+high)/denom)-origin,p-origin);
		p=origin+step_hit.point;
		sample_p=origin+step_hit.art;
		slope=face_tone(dais_shade(step_hit));
		if(room_count>0 && step_hit.face==RISER)slope*=.77;
		if(room_count>0 && step_hit.face==TREAD)slope*=1.08;
		z=high*(1.-step_hit.t);
	}else if(loft.y>0. && high>.0001){
		Surface step_hit=wood_surface(map_point(r.x,(r.y+high)/denom),p);
		p=step_hit.point;
		sample_p=step_hit.art;
		slope=face_tone(dais_shade_wood(step_hit));
		z=high*(1.-step_hit.t);
		if(step_hit.face==GROUND && p.y>=loft.w && p.y<loft.w+2. && p.x>=loft.x && p.x<loft.y)room_art=9;
		else if(step_hit.face!=GROUND && sample_p.y>=loft.w)room_art=scenery(sample_p*16.).x;
	}else if(temple){
		vec2 top=map_point(r.x,(r.y+high)/denom);
		if(top.x>=5. && top.x<11. && top.y>=2. && top.y<5.){
			p=top;
			sample_p=top;
			z=high;
		}else if(p.x>=5. && p.x<11. && p.y>=2. && p.y<5.){
			sample_p.y=4.+fract(p.y);
			slope=face_tone(.74);
		}
	}
	int id=scenery(sample_p*16.).x;
	int ground=room_art>=0?room_art:floor_id(id,sample_p);
	vec3 col=projected_pixel(ground,sample_p,r,denom);
	float dy=p.y-eye.y;
	float blur=dof*smoothstep(4.3,13.,-dy);
	if(blur>.001)col=ground_focus(col,ground,sample_p,blur);

	col=ground_color(col,p,r,z,dy,slope,ground_shadows(p),0.);
	COLOR=vec4(empty_space(id)?vec3(0.):col,1.);
}
