shader_type canvas_item;
render_mode unshaded;

// 保留原有脚影贴图和调制色，在与小人相同的墙顶交线上裁切。
const bool cave=true;
#include "terrain_hit.gdshaderinc"
#include "cave_cover.gdshaderinc"
uniform vec2 foot;

void fragment(){
	if(cave_hides((FRAGCOORD.xy-pivot)/zoom,foot))COLOR.a=0.;
}
