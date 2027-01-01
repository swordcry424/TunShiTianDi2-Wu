shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform bool hdr;
uniform float spread_gain = 1.;
uniform bool distant = false;
uniform sampler2D rising_glow : filter_linear_mipmap, repeat_disable;
varying float intensity;
varying flat float rising;

void vertex() {
 intensity = COLOR.a;
 // 共用材质的各处火焰有独立的播放时刻，R=0 标记末段向上平移两像素的火星。
 rising = 1.0 - COLOR.r;
}

void fragment() {
 // 原帧为 16×32，脚点位于 64×64 透明边距中的 (32,48)。边界始终取原图。
 bool up=rising>.5;
 ivec2 source=ivec2(floor(UV*64.))+ivec2(0,up?2:0);
 vec4 ink=source.y<64?texelFetch(TEXTURE,source,0):vec4(0.);
 vec3 near_light=(up?textureLod(rising_glow,UV,.6).rgb:textureLod(TEXTURE,UV,1.6).rgb);
 vec3 far_light=(up?textureLod(rising_glow,UV,2.45).rgb:textureLod(TEXTURE,UV,3.45).rgb);
 float hot=smoothstep(.32,.91,ink.g);
 vec3 body=ink.rgb*mix(vec3(.96,.66,.65),vec3(1.,1.04,1.05),hot);
 body+=vec3(.08,.10,.022)*near_light*hot;
 if (distant) body*=vec3(.96,.85,.68);
 // 只从当前火帧降采样出光量。近处亮边与散射光分开，暗帧、尾帧一起收光。
 vec3 glow=(near_light*vec3(.72,.25,.06)+far_light*vec3(1.24,.52,.12));
 glow=(1.-exp(-glow))*(hdr?.64:.29);
 if (!distant) {
  vec2 delta=UV-vec2(.5,.75);
  vec2 plane=delta*vec2(3.8,13.);
  vec3 power=(up?textureLod(rising_glow,vec2(.5,.66),2.65).rgb:textureLod(TEXTURE,vec2(.5,.66),3.65).rgb);
  vec3 pool=power*vec3(1.09,.46,.14)*exp2(-dot(plane,plane));
  pool+=power*vec3(.38,.12,.035)*exp2(-dot(plane*.58,plane*.58));
  // 反射系数在火根两侧的这一段以外恒为零，屏幕其它区域无需取反射样本。
  if (delta.y > -.02 && delta.y < .16) {
   vec2 reflected=vec2(.5+delta.x*.82,.75-abs(delta.y)*3.2);
   vec3 spill=(up?textureLod(rising_glow,reflected,1.2).rgb:textureLod(TEXTURE,reflected,2.2).rgb)*vec3(.61,.25,.06);
   pool+=spill*smoothstep(-.02,.025,delta.y)*(1.-smoothstep(.01,.16,delta.y));
  }
  glow=(glow+pool*(hdr?.81:.49))*spread_gain;
 } else {
  glow*=.65;
 }
 vec2 border=abs(UV-.5);
 glow*=1.-smoothstep(.39,.5,max(border.x,border.y));
 // 亮心、外焰分开透光。命中时保留目标的轮廓，拖尾只余原帧的光。
 float cover=ink.a*(distant?1.-smoothstep(.64,.75,UV.y):mix(.52,.78,hot));
 COLOR=vec4((body*cover+glow*(1.-ink.a))*intensity,cover*intensity);
}
