shader_type canvas_item;
render_mode unshaded;
#define EXTERIOR_PASS
#include "res://game/paper/sun.gdshaderinc"
#include "res://game/rendering/torch_light.gdshaderinc"
void vertex(){torch_local=VERTEX/8.;}
uniform vec2 base_pixel;
uniform bool board=false;
uniform float door_edge=0.;

void fragment(){
 vec4 c=COLOR;
 if(door_edge>0. && FRAGCOORD.y>=door_edge)c.a=0.;
 vec3 raw=c.rgb;
 if(board && raw.r>.55)c.rgb*=mix(vec3(1.),vec3(1.08,.99,.82),fx);
 vec2 at=base_pixel/16.;
 c.rgb=light_at(c.rgb,at,1.-UV.y,board?smoothstep(4.,12.,explorer.y-at.y):0.,0.);
 if(!board)c.rgb=actor_color(c.rgb,raw);
 COLOR=vec4(lit_by_torch(c.rgb),c.a);
}
