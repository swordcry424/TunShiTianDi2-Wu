shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 这里只能读到离屏遮光率，不会采到瓦片、角色或文字。
uniform sampler2D mask : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 axis;
uniform float softness;

void fragment(){
 // R 为日光投影，G 为贴地暗部，B 为岸影。分别控制半影宽度，单位为地图原像素。
 vec3 sigma=vec3(softness,1.,1.35);
 vec3 falloff=-.5/(sigma*sigma);
 // 在手机上反复移动阴影时必须始终读取同一个世界像素，避免归一化坐标带来的取整偏差。
 ivec2 p=ivec2(FRAGCOORD.xy);
 ivec2 last=textureSize(mask,0)-ivec2(1);
 vec3 total=texelFetch(mask,p,0).rgb;
 vec3 weight=vec3(1.);
 for(int i=1;i<=6;i++){
  ivec2 offset=ivec2(axis)*i;
  vec3 w=exp(falloff*float(i*i));
  total+=w*(texelFetch(mask,min(p+offset,last),0).rgb+texelFetch(mask,max(p-offset,ivec2(0)),0).rgb);
  weight+=2.*w;
 }
 COLOR=vec4(total/weight,1.);
}
