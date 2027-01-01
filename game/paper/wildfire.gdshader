shader_type canvas_item;
render_mode unshaded;

// 只投影 FC 火场本身的像素，按色阶区分底火、亮焰和最高的黄色像素。
// 动画直接切换原始调色板帧，火场轮廓没有任何随机偏移或程序生成的形状。
uniform sampler2D field:filter_linear_mipmap,repeat_disable;
uniform float row;
uniform bool lit_edges = true;
uniform vec3 clear_run;
uniform float rise;
uniform vec2 party[3];
uniform bool walking;
const int bank_id=11;
const bool cave=false;
#include "terrain_hit.gdshaderinc"
#include "cliff_mask.gdshaderinc"

vec3 flame_color(float paint) {
	if(paint>.93)return vec3(1.,.626,.083);
	if(paint>.77)return vec3(1.,.822,.28);
	if(paint>.48)return vec3(.98,.238,.023);
	return vec3(.31,.033,.033);
}

void fragment(){
	vec2 ray=(FRAGCOORD.xy-pivot)/zoom;
	float d=foreshorten+falloff*ray.y;
	vec2 ground=map_point(ray.x,ray.y/d);
	vec2 top=map_point(ray.x,(ray.y+rise)/d);
	if(top.y<row || ground.y>=row+1.)discard;
	vec2 field_size=vec2(textureSize(field,0));
	vec4 ink=vec4(0.);
	vec2 front=ground;
	// 暗红层贴地，橙红层保留主纹理，亮点层最高。仅发光使用邻域平均，
	// 图案使用整数像素，避免将每个亮点重复拉成长条。
	for(int i=0;i<3;i++){
		float h=i==0?.15:(i==1?.51:1.);
		vec2 p=mix(ground,top,h);
		if(p.y<row || p.y>=row+1.)continue;
		ivec2 xy=ivec2(floor(p*16.));
		if(xy.x<0 || xy.x>=int(field_size.x))continue;
		float src=texelFetch(field,xy,0).r;
		if(src<.01 || (i==2 && src<.77))continue;
		vec3 lit=flame_color(src);
		float a=i==0?.37:(i==1?.69:.81);
		if(lit_edges){
			float halo=textureLod(field,p*16./field_size,1.8).r;
			if(i==0)lit*=vec3(.79,.43,.45);
			if(i==1)lit=mix(lit,vec3(1.,.20,.023),.27);
			lit+=vec3(.22,.095,.022)*halo;
		}
		ink.rgb=mix(ink.rgb,lit,a);
		ink.a+=a*(1.-ink.a);
		front=p;
	}
	if(ink.a<.004)discard;
	// 岩壁遮住背面的火。城门与人物沿用游戏的脚点排序。
	vec2 high=map_point(ray.x,(ray.y+cliff_rise)/d);
	ivec2 cell;
	vec2 hit;
	float depth;
	int face;
	bool clear_path=min(high.x,front.x)>clear_run.x+.001 && max(high.x,front.x)<clear_run.y-.001
		&& high.y<clear_run.z-.001 && front.y>row+.001;
	if(!clear_path && trace_solid(high,front,cell,hit,depth,face))discard;
	float opacity=1.;
	if(walking){
		for(int i=0;i<3;i++){
			vec2 offset=front-party[i];
			if(offset.y>-.9 && offset.y<1.15)
				opacity=min(opacity,mix(.045,1.,smoothstep(.29,.67,abs(offset.x)+.14*abs(offset.y))));
		}
	}
	COLOR=vec4(ink.rgb/ink.a,ink.a*opacity);
}
