#ifndef OPEN_PASS
#include "prop_cover.gdshaderinc"
#include "cave_cover.gdshaderinc"
#endif
#include "res://game/rendering/torch_light.gdshaderinc"

#ifdef TREE_PASS
const int kind=3;
#else
uniform int kind;
#endif
uniform bool board;
uniform float eye_depth;
uniform vec2 foot;
uniform vec2 dims;
uniform float mip;
uniform vec2 hero_xy;
uniform float hero_size;
uniform bool behind;
uniform vec3 ledge;
uniform float stair_lip=0.;
uniform float actor_opacity=1.;

// 对称取整人物四角，翻转和走动时一代的外描边不会左右跳动。
void vertex(){
	torch_local=VERTEX/8.;
	if(kind==5){
		highp mat4 screen=CANVAS_MATRIX*MODEL_MATRIX;
		highp mat2 basis=mat2(screen);
		highp vec2 sprite_center=screen[3].xy;
		highp vec2 corner=basis*VERTEX;
		highp vec2 snapped=floor(sprite_center+.5)+sign(corner)*max(floor(abs(corner)+.5),vec2(1.));
		VERTEX=inverse(basis)*(snapped-sprite_center);
	}
}

void fragment(){
	// 仅在像素边界内按屏幕覆盖率插值，镜头移动时保留瓦纹和格窗细线。
	vec2 p = UV / TEXTURE_PIXEL_SIZE;
	vec2 w = clamp(fwidth(p)*.90,vec2(.001),vec2(1.));
	vec2 t = floor(p)+.5+min(fract(p)/w-.5,vec2(0.))+max((fract(p)-1.)/w+.5,vec2(0.));
	if(kind==1 && abs(p.y-32.)<1.) t.y=floor(p.y)+.5;
	if(kind==5)t=floor(p)+.5;
	vec4 s = textureLod(TEXTURE,mix(t*TEXTURE_PIXEL_SIZE,UV,smoothstep(0.,.7,mip)),mip);
	// 远处的瓦檐可以柔化，但滤色不得透过原图透明的屋脊。
	if(kind==1 || kind==2){
		float coverage=textureLod(TEXTURE,t*TEXTURE_PIXEL_SIZE,0.).a;
		s.a=min(s.a,coverage);
	}
	if(s.a<.015){discard;}
	float h = (1.-UV.y)*dims.y;
	vec2 ground = foot+vec2((UV.x-.5)*dims.x,0.);
	vec3 c = s.rgb;
	float lamp = 0.;
	float heat = 0.;
	if(kind==1 || kind==2){
		if(!board)heat=window_heat(s.rgb,UV.y,kind==1);
		if(board && s.r>.55)c*=mix(vec3(1.),vec3(1.08,.99,.82),fx);
	}else if(kind==3 && dims.x>1.){
		// 分株受光保持稳定，同排连续树冠的明暗不绑在同一条线上。
		vec2 trunk=foot+vec2(floor(UV.x*dims.x)+.5-dims.x*.5,0.);
		float shade=sin(dot(trunk,vec2(13.277,19.91)))*sin(dot(trunk,vec2(4.39,3.27)));
		c*=1.+fx*.14*shade;
	}else if(kind==7 || kind==8 || kind==9){
		float metal=smoothstep(.46,.92,s.r)*smoothstep(.35,.75,s.g);
		c+=fx*metal*vec3(.23,.132,.04)*.4;
	}else if(kind==10){
		lamp=.31;
		heat=smoothstep(.3,.69,s.g);
	}else if(kind==13){
		lamp=.12;
		if(UV.y<.5)heat=1.55*smoothstep(.46,.75,s.r);
	}else if(kind==4){
		lamp=.18;
		heat=lamp_heat(s.rgb);
	}
#ifndef EXTERIOR_PASS
	if(room_count>0 && (kind==7 || kind==9 || kind==10)){
		// 柱身受光从左上过渡到右侧。
		float face=1.-smoothstep(.23,.90,UV.x);
		c*=mix(vec3(.69,.68,.78),vec3(1.10,1.06,.99),face)*(.89+.12*smoothstep(.0,1.,h));
	}
#endif
	c=light_at(c,ground,h,smoothstep(4.,12.,-eye_depth),lamp);
	if(kind==5){
		c=actor_color(c,s.rgb);
		if(stair_lip>0. && FRAGCOORD.y>=stair_lip)s.a=0.;
		if(FRAGCOORD.x>=ledge.x && FRAGCOORD.x<ledge.y && FRAGCOORD.y>=ledge.z)s.a*=.30;
	}
	c += warm_emission(heat,kind==13);
	if(behind){
		float dist=length((FRAGCOORD.xy-hero_xy)/hero_size);
		s.a*=mix(.26,1.,smoothstep(.51,1.01,dist));
	}
	// 通过 alpha 遮挡。兼容渲染器在这处分支使用 discard 会误裁墙顶上方的像素。
#ifndef OPEN_PASS
	if(kind==5 && cave){
		if(cave_hides((FRAGCOORD.xy-pivot)/zoom,foot))s.a=0.;
	}else if(cover_kind>=0){
		vec2 ray=(FRAGCOORD.xy-pivot)/zoom;
		if(terrain_blocks(ray,foreshorten+falloff*ray.y,foot.y))s.a=0.;
	}
#endif
#ifdef OPEN_PASS
	COLOR=vec4(c,s.a);
#else
	COLOR=vec4(lit_by_torch(c),s.a*actor_opacity);
#endif
}
