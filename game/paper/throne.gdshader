shader_type canvas_item;
render_mode unshaded;
#include "sun.gdshaderinc"

uniform vec2 eye;
uniform vec2 pivot;
uniform vec2 foot;
uniform float zoom;
uniform float angle;
uniform float foreshorten;
uniform float falloff;
uniform float high;
uniform float upright;
uniform bool behind;
uniform vec2 hero_xy;
uniform float hero_size;

vec2 local_at(vec2 r,float dz){
	return r*(1.-falloff*dz)-vec2(angle,foreshorten)*dz+vec2(eye.x-foot.x+.5,high);
}

void fragment(){
	// 46、47 号图块纵向拼成 16×32。上 14 行为靠背，中间 8 行为座面，余下是座前和脚。
	vec2 px=UV*vec2(16.,32.);
	float shade=1.;
	float h=0.;
	if(high>0.){
		vec2 r=(FRAGCOORD.xy-pivot)/zoom;
		float front=foot.y-eye.y;
		float rear=front-.5;
		float seat=.625*upright;
		float dz=(r.y+high+seat)/(foreshorten+falloff*r.y);
		vec2 q=local_at(r,clamp(dz,rear,front));
		h=-q.y;
		if(dz<rear){
			px=vec2(q.x*16.,14.+(q.y+seat)*16./upright);
			if(px.y<0.)discard;
		} else if(dz<front){
			px=vec2(q.x*16.,14.+(dz-rear)*16.);
			shade=1.06;
		} else {
			px=vec2(q.x*16.,22.+(q.y+seat)*16./upright);
			shade=.93;
		}
		// 斜看时，沿座脚边缘的原始木纹闭合座箱两侧。
		if(px.x<0. || px.x>=16.){
			float slope=r.x*falloff+angle;
			if(abs(slope)<.00001)discard;
			bool left=px.x<0.;
			float z=(r.x+eye.x-foot.x+(left?.5:-.5))/slope;
			if(z<rear || z>=front)discard;
			h=-local_at(r,z).y;
			if(h>seat || h<=0.)discard;
			px=vec2(left?1.:14.,22.+(seat-h)*16./upright);
			shade=.67;
		}
		if(px.y>=32.)discard;
	}
	ivec2 pixel=ivec2(floor(clamp(px,vec2(0.),vec2(15.999,31.999))));
	vec4 src=texelFetch(TEXTURE,pixel,0);
	if(src.a<.5)discard;
	vec3 col=src.rgb*face_tone(shade);
	if(room_count>0){
		col*=mix(.78,1.06,smoothstep(0.,.76,h));
	}
	col=light_at(col,foot,high+h,smoothstep(5.,15.,eye.y-foot.y),0.);
	if(behind)src.a*=mix(.26,1.,smoothstep(.51,1.01,length((FRAGCOORD.xy-hero_xy)/hero_size)));
	COLOR=vec4(col,src.a);
}
