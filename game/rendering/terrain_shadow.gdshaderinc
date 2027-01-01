#include "res://game/rendering/shadow_cast.gdshaderinc"
uniform vec4 foot_rects[3];

// 与一代 22 × 10 的人物脚影一致。仅画在地面和桥板上，屏幕坐标随精灵缩放。
float foot_shadow(vec2 r,vec4 rect){
 if(rect.z<=0. || rect.w<=0.)return 0.;
 vec2 uv=(r-rect.xy)/rect.zw;
 if(any(greaterThan(abs(uv-.5),vec2(.5))))return 0.;
 float radius = length((uv - vec2(0.40, 0.5)) * vec2(2.46, 2.0));
 float cast = length((uv - vec2(0.68, 0.48)) * vec2(3.1, 2.25));
 float alpha = max(0.66 * (1.0 - smoothstep(0.15, 0.98, radius)),
   0.42 * (1.0 - smoothstep(0.16, 0.99, cast)));
 return alpha;
}
