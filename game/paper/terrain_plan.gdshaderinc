#include "res://game/rendering/perspective.gdshaderinc"
#include "res://game/rendering/terrain_scenery.gdshaderinc"

#include "terrace.gdshaderinc"
uniform bool terraced;
// 切图时只生成一次。有限地图的外圈保留空白。
// R 为原图块，G 为材质属性，B 为水面标志。纯黑背景单独编码。
void fragment(){
	vec2 p=(floor(FRAGCOORD.xy)-vec2(32.)+.25)*16.;
	ivec3 v=scenery(p);
#ifndef SINGLE_CELL_PLAN
	// 城池的 5C 也用于左转，90 度直岸与转角靠原格两侧的水域区分。
	// 仅修改渲染计划。巴城、天水城各有一个 5B 紧贴墙脚，那里不能开口。
	if(city){
		if(v.x==0x5c && is_water(scenery(p-vec2(16.,0.))) && is_water(scenery(p+vec2(0.,16.))))v.x=0x59;
		if(v.x==0x5b && !is_water(scenery(p+vec2(16.,0.))))v.x=0x5a;
	}
	// 河坝和林地分屏也有用 7A 侧岸、31 泥地收尾的池塘。须下方及外侧都接水。
	if((bank_id==7 || bank_id==8) && (v.x==0x7a || v.x==0x31) && is_water(scenery(p+vec2(0.,16.)))){
		if(v.x==0x7a && is_water(scenery(p+vec2(16.,0.))))v.x=0x7b;
		if(v.x==0x31 && is_water(scenery(p-vec2(16.,0.))))v.x=0x6f;
	}
#endif
	// 7E 是台后沿，0C/0D、59 和 90 系列是同一层坡面。只在显示计划里消除
	// 13 带来的二次挤出，保留原图块及碰撞。其它洞窟同号岩石仍按原来高度。
	if(terraced && terrace_face(v.x))v.y=2;
	bool wet=is_water(v);
	if(v.x<0)v=ivec3(8,9,0);
	COLOR=vec4(float(v.x)/255.,float(v.y)/255.,float(wet),1.);
}
