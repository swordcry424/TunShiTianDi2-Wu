shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform bool hdr = true;
uniform bool water = false;
uniform float gain;
uniform vec2 shift;
uniform sampler2D glow : filter_linear_mipmap, repeat_disable;
uniform vec4 glow_bounds = vec4(0., 0., 1., 1.);

// 透明像素的 RGB 为零。按覆盖率扣除暗部，保留当前帧的高光颜色。
vec3 highlights(vec4 tap) {
 float luma = dot(tap.rgb,vec3(.25,.63,.12));
 float bright = max(0.,luma-.32*tap.a);
 return tap.rgb*(bright/max(luma,.001));
}

void fragment() {
 // 只跳过原帧和两级泛光都到不了的透明区域。保持原始顶点、UV 和采样顺序。
 if (any(lessThan(UV, glow_bounds.xy)) || any(greaterThan(UV, glow_bounds.zw))) discard;
 ivec2 src = ivec2(floor(UV*64.)) - ivec2(shift);
 vec4 ink = any(lessThan(src,ivec2(0))) || any(greaterThanEqual(src,ivec2(64)))
   ? vec4(0.) : texelFetch(TEXTURE,src,0);
 vec3 bloom = vec3(0.);
 if (hdr && ink.a==0.) {
  bool moved = any(notEqual(shift,vec2(0.)));
  vec3 close_light = highlights(moved ? textureLod(glow,UV,.35) : textureLod(TEXTURE,UV,1.35));
  vec3 soft_light = highlights(moved ? textureLod(glow,UV,1.45) : textureLod(TEXTURE,UV,2.45));
  // 近缘更清楚，远处只留一层淡光。三色一起压缩，避免招魂星点一圈泛白。
  bloom = (close_light*1.85+soft_light*.83)*gain;
  bloom *= .19/(.19+max(bloom.r,max(bloom.g,bloom.b)));
 }
 // 锐利的原图像素与外部泛光分别合成。人物在水幕下仍能辨认。
 float amount = smoothstep(.18,.88,dot(ink.rgb,vec3(.25,.63,.12)));
 float alpha = ink.a*(water ? mix(.55,.79,amount) : mix(.71,.96,amount));
 COLOR=vec4(ink.rgb*alpha+bloom,alpha);
}
