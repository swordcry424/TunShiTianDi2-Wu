shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://game/rendering/perspective.gdshaderinc"
#include "res://game/rendering/terrain_scenery.gdshaderinc"
#include "res://game/rendering/shadow_cast.gdshaderinc"
uniform vec2 shadow_origin;

float bank_cover(vec2 p){return water_pixel(scenery(p),p)?0.:1.;}
float bank_shadow(vec2 p){
 return .32*bank_cover(p-vec2(1.,1.))+.22*bank_cover(p-vec2(2.,2.))+
        .16*bank_cover(p-vec2(4.,3.))+.12*bank_cover(p-vec2(5.,5.))+
        .09*bank_cover(p-vec2(3.,6.))+.09*bank_cover(p-vec2(7.,3.));
}

void fragment(){
 // 按地面世界像素计算，包括屋檐下方。前景由合成阶段遮挡，避免柔化时在墙脚露白边。
 vec2 p=shadow_origin+floor(FRAGCOORD.xy)+.5;
 ivec3 tile=scenery(p);
 vec4 s=tile_relief(tile,p);
 float receiver=surface_id(s)==BRIDGE?height_at(s,p.y/16.):0.;
 float contact=0.;
 float shade=ground_occlusion(tile.x,p,receiver,contact);
 float bank=0.;
 if(kind!=0 && water_pixel(tile,p))bank=bank_shadow(p);
 COLOR=vec4(shade,contact,bank,1.);
}
