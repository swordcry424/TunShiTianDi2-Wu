shader_type canvas_item;
#include "res://game/rendering/perspective.gdshaderinc"
#include "res://game/battle/canvas_color.gdshaderinc"
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#include "res://game/rendering/court_hdr.gdshaderinc"
uniform bool court=false;
uniform bool black_exterior=false;
uniform vec2 scene_pixel=vec2(1.);
// 只扩散接近白点的亮部，保持焦平面内像素的边缘。半径按游戏像素缩放。
vec3 bright_area(vec2 uv,float lod){
 vec3 v=linear_color(textureLod(screen,uv,lod).rgb);
 float luma=dot(v,vec3(.2126,.7152,.0722));
 float energy=max(luma, .83*max(v.r,max(v.g,v.b)));
 return v*smoothstep(.44,.78,energy);
}
vec3 halo(vec2 uv,vec2 pixel_size){
 vec2 step_uv=3./view_size;
 float lod=clamp(log2(1./(view_size.x*pixel_size.x)),0.,4.);
 vec3 near_light=bright_area(uv,lod+1.);
 vec3 far_light=bright_area(uv+step_uv,lod+2.2)+bright_area(uv-step_uv,lod+2.2);
 step_uv.x=-step_uv.x;
 far_light+=bright_area(uv+step_uv,lod+2.2)+bright_area(uv-step_uv,lod+2.2);
 return near_light*.115+far_light*.046;
}
vec3 depth_view(vec2 uv,vec2 frag,vec2 pixel_size){
 if(court)return court_hdr(textureLod(screen,uv,0.).rgb,uv,pixel_scale/scene_pixel.y);
 float blur=smoothstep(.22,.53,abs(uv.y-.53));
 // 景深不能把墙面的颜色晕染到房间外的纯黑区域。
 if(black_exterior && (blur>0. || hdr_enabled)){
  ivec3 tile=cell(map_floor(view_delta(uv,frag)));
  if(tile.x<0 || tile.z==255 || tile.x==8)return textureLod(screen,uv,0.).rgb*(1.-.31*dot(uv-.5,uv-.5));
 }
 vec3 c=textureLod(screen,uv,blur*2.65).rgb;
 if(hdr_enabled){
  vec3 light=halo(uv,pixel_size);
  // 微光不压暗黑色描边，也不改变无高光区域的低亮度像素。
  if(dot(light,vec3(1.))>.0001){
   vec3 base=linear_color(c);
   c=to_display(base+light*(1.-base));
  }
 }
 return c*(1.-.31*dot(uv-.5,uv-.5));
}
void fragment(){
 COLOR=vec4(depth_view(SCREEN_UV,FRAGCOORD.xy*scene_pixel,SCREEN_PIXEL_SIZE),1.);
}
