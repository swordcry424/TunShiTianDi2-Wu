#include "res://game/rendering/perspective.gdshaderinc"
uniform sampler2D painted : filter_nearest, repeat_disable;
#include "map_motion.gdshaderinc"
uniform bool custom_paint;
uniform int phase;
#include "res://game/rendering/fire_shadow.gdshaderinc"
uniform int fire_count=0;
uniform vec2 fire_centers[16];
uniform sampler2D layers : filter_nearest, repeat_disable;
uniform sampler2D shadow_map : filter_linear, repeat_disable;
uniform vec2 shadow_origin;
uniform sampler2D shades : filter_linear_mipmap,repeat_disable;
#ifdef MOBILE_TERRAIN
#include "canvas_units.gdshaderinc"
#endif
#include "res://game/paper/sun.gdshaderinc"
uniform sampler2D reflection : filter_linear_mipmap,repeat_disable;
#ifndef MOBILE_TERRAIN
uniform sampler2D slope_map : filter_linear,repeat_disable;
#endif
uniform bool streamed;
uniform bool world_slopes;
uniform vec2 world_size;
uniform vec2 eye;
uniform float foreshorten;
uniform float falloff;
uniform float angle;
uniform float water_drop;
uniform float dof;
uniform vec4 mirror_bounds[24];
uniform int mirror_count;
uniform bool unlit_view; uniform bool walking;
#include "res://game/rendering/terrain_scenery.gdshaderinc"
vec3 pix(int id, vec2 p){
 if(id<0)return vec3(.023,.035,.05);
 // 宫殿中段同民居共用 14 号瓦，在真彩图集中单独配金色。
 if(city && !custom_paint && id==20 && cell(p-vec2(0.,16.)).z==3)id=254;
 ivec2 uv=ivec2(id%16,id/16)*16+ivec2(mod(floor(p),16.));
 return map_ink(painted,uv,phase);
}
// 同一原图分成前景和地面。按像素记录脚线、补地用的图块和投影高度。
ivec3 layer_at(int tile,vec2 p){
 if(tile<0)return ivec3(0);
 // 关定村的 D6、D7 是台地的过渡边，与 02 等高。
 if(!custom_paint && bank_id==7 && (tile==214 || tile==215))return ivec3(0,0,12);
 ivec2 uv=ivec2(tile%16,tile/16)*16+ivec2(mod(floor(p),16.));
 return ivec3(round(texelFetch(layers,uv,0).rgb*255.));
}
#include "res://game/rendering/terrain_shadow.gdshaderinc"
#ifndef MOBILE_TERRAIN
uniform sampler2D cloud_page : filter_nearest,repeat_disable;
#endif
// 65、66、68 的邻屏共用同一张 16×15 原图。只让这张远景慢移，
// 路、吊桥、山石与人物始终使用正俯视的原格坐标。
vec3 distant_sky(vec2 delta,float t,float screen_y){
 vec2 page=vec2(16.,15.);
 vec2 pos=(delta+focus*vec2(.16,.08))/16.+vec2(t*(16./300.),7.5);
 // 从格心回绕，以免浮点余数在第 15 行读到图外的 00 宝箱。
 vec2 cloud_uv=fract((floor(pos)+.5)/page);
#ifdef MOBILE_TERRAIN
 // 山道邻屏的左上角就是原图云页，按图块读取，节省一个纹理槽。
 int id=int(round(texelFetch(map_rim,ivec2(cloud_uv*page),0).r*255.));
#else
 int id=int(round(textureLod(cloud_page,cloud_uv,0.).r*255.));
#endif
 ivec2 at=ivec2(id%16,id/16)*16+ivec2(floor(fract(pos)*16.));
 return sky_light(vec3(float(int(round(texelFetch(atlas,at,0).r*255.)) & 64)),screen_y,evening);
}

// 真彩抠出层只在原图的外边缘。贴山取同组岩石，临空才透出远景。
int mountain_underlay(ivec3 tile,vec2 p,int code){
 if(unlit_view)return -1;
 int base=code&127;
 if(base==0x02){
  // 只允许普通黄土透到崖脚。桥、路阶、宝箱与洞口没有这层底色。
  int below=cell(p+vec2(0.,16.)).x;
  bool soil=(below>=2 && below<=4) || (below>=0x12 && below<=0x15)
            || (below>=0x36 && below<=0x39) || below==0x6f || below==0x70;
  return soil?0x02:-1;
 }
 if(base!=0x20)return base;
 bool left=mod(p.x,16.)<8.;
 vec2 step_to=vec2(left?-16.:16.,0.);
 if(tile.x==0x3e || tile.x==0x54)step_to=vec2(0.,-16.);
 if(tile.x==0x3f || tile.x==0x55)step_to=vec2(0.,16.);
 ivec3 edge=scenery(p+step_to);
 if(mountain_sky(kind,edge.x))return 0x20;
 if(tile.y==2 && edge.y==13 && step_to.x!=0.)return left?0x0e:0x0f;
 if(tile.x==0x12 || tile.x==0x13)return tile.x+2;
 return -1;
}

float mountain_light(ivec3 tile,vec2 at){
 int id=tile.x;
 // 阶面和立面各四行原图。平台前唇朝上受光，阴影沿崖壁向下收。
 if(id==0x10 || id==0x11)return mod(at.y,8.)<4.?1.08:.87;
 if(tile.y!=13 || mountain_sky(kind,id) || id==0x28 || id==0x56 || (id>=0x3a && id<=0x3d))return 1.;
 float y=fract(at.y/16.);
 float tone=.84;
 if(scenery(at-vec2(0.,16.)).y<8)tone=mix(1.15,tone,smoothstep(0.,.9,y));
 if(scenery(at+vec2(0.,16.)).y<8)tone*=1.-.30*smoothstep(.37,1.,y);
 return tone;
}

// 正俯视沿原图像素边界取水岸。着色、倒影、动画、岸影复用低透视的实现。
#include "res://game/paper/cliff_tiles.gdshaderinc"
#include "res://game/paper/water_ids.gdshaderinc"
#ifdef MOBILE_TERRAIN
// 大地图没有建筑倒影，借同一槽查询沿岸水深。
vec2 profile_at(vec2 p){return textureLod(reflection,p/world_size,0.).rg;}
#else
vec2 profile_at(vec2 p){return textureLod(slope_map,p/world_size,0.).rg;}
#endif
vec3 pixel(int id,vec2 p){return pix(id,p*16.);}
vec3 surface_at(vec2 p){
 ivec3 v=scenery(p*16.);
 bool bridge=is_bridge(v.x);
 return vec3(float(is_water(v) && !bridge),float(bridge),0.);
}
bool is_wet(vec2 p){return surface_at(p).r>.5;}
#include "res://game/paper/waterline.gdshaderinc"
#include "res://game/paper/ground_color.gdshaderinc"

// 立面共用脚线倍率。投影只影响取样，碰撞和传送仍使用原始坐标。
vec2 sample_point(vec2 r,out int fill){
 fill=-1;
 if(layer_view>0){
  vec2 point=focus+r;
  ivec3 cut=layer_at(cell(point).x,point);
  if(layer_view==1 && cut.x>0)fill=cut.y;
  if(layer_view==2 && cut.x==0)fill=-2;
  return point;
 }
 vec2 floor_p=map_floor(r);
#ifdef MOBILE_TERRAIN
 // 倾斜模式由独立的场景层负责。手机俯视只使用原格脚线。
 return floor_p;
#else
 if(lens.z==0.)return floor_p;
 if(kind!=0 && kind!=2 && kind!=1 && kind!=6 && kind!=5 && kind!=9)return floor_p;
 float row=floor(floor_p.y/16.)*16.;
 for(int j=6;j>0;j--){
  float base=row+float(j)*16.;
  float dy=base-focus.y;
  vec2 ray=r/depth_scale(dy+view_size.y*.5);
  float rise=(dy*lens.y-ray.y)/lens.w;
  if(rise<0. || rise>64.)continue;
  vec2 src=vec2(focus.x+ray.x/lens.x,base-rise);
  int steps=layer_at(cell(src).x,src).x;
  if(steps>0 && steps<=4 && abs((floor(src.y/16.)+float(steps))*16.-base)<.1)return src;
 }
 int id=cell(floor_p).x;
 ivec3 info=layer_at(id,floor_p);
 // Keep connected mountain and forest pixels in phase across all tile edges.
 if(kind==5 && info.x==8)return floor_p;
 if(kind==0){
  vec2 ridge=floor_p+vec2(0.,2.);
  ivec3 rock=layer_at(cell(ridge).x,ridge);
  if(rock.x==7 && rock.z>0)return ridge;
  vec2 trees=floor_p+vec2(0.,1.);
  if(layer_at(cell(trees).x,trees).x==8)return trees;
  // Uncovered bright pixels inside a canopy retain their FC highlights.
  if(info.x==8 && cell(trees).y==2)return trees;
  if(info.x>=7 && info.z>0) {fill=info.y;return floor_p;}
 }
 if(info.x>0 && info.z>0)fill=info.y;
 return floor_p;
#endif
}
uniform vec2 scene_pixel=vec2(1.);
void fragment(){
 vec2 r=view_delta(UV,FRAGCOORD.xy*scene_pixel);
 int fill;
 vec2 p=floor(sample_point(r,fill))+.5;
 ivec3 m=scenery(p);
 // 林地续铺到分屏外时，树干间隙和树冠缺口仍用原图层的底色。
 if(fill==-1 && (m.z>=0 || kind==5)){
  ivec3 part=layer_at(m.x,p);
  if(mountain_relief && part.y>=128)fill=mountain_underlay(m,p,part.y);
  else if((part.x==0 && part.y>0) || (kind==0 && part.x==7 && part.y==3))fill=part.y;
 }
#ifndef RIDGE_VIEW
 // 同一套器物可摆在不同地面上。透明处延续当前房间的地毯花边或木地板。
 if(kind==2 && bank_id==3 && m.x==88 && fill==49){
  int above=cell(p-vec2(0.,16.)).x;
  if(above==72 || above==77)fill=72;
 }
 if(kind==2 && bank_id==2 && m.x==30 && fill==9 && cell(p+vec2(0.,16.)).x!=23)fill=32;
 if(kind==2 && bank_id==2){
  int below=cell(p+vec2(0.,16.)).x;
  if(m.x>=27 && m.x<=29 && fill==9 && below==49)fill=49;
 }
 if(kind==8 && bank_id==9 && m.x==159 && fill==72 && cell(p-vec2(0.,16.)).x==64)fill=64;
 if(kind==3 && bank_id==10 && m.x==7 && fill==17){
  int left=cell(p-vec2(16.,0.)).x;
  if(left==34 || left==9 || left==13)fill=9;
 }
 // 屋檐外按原有奇偶格交替补土。
 if((kind==6 || kind==9) && fill==24){
  ivec2 k=ivec2(floor(p/16.));
  // FC 分屏为 16 × 15 格，每屏第一行重新开始交替。
  fill+=((k.x+k.y%15)&1);
 }
#endif
 float t=time_s;
 if(m.x==0 && m.y==6 && fill>0){
  ivec3 above=cell(p-vec2(0.,16.));
  if(above.x>0 && above.y<=2){
   // 箱子上方也可能是带旧影的路面或碎石。箱脚只取它的干净底色。
   int base=layer_at(above.x,p).y;
   if(mountain_relief && base>=128)base=mountain_underlay(above,p-vec2(0.,16.),base);
   fill=base>0?base:above.x;
  }
 }
 int surface=fill>=0?fill:m.x;
 vec3 c=pix(surface,p);
 // 关闭光影时也保留真彩水流。原色校对、分层与全图仍可按原图逐像素比对。
 if(unlit_view && kind==0 && !overview && layer_view==0 && fill<0 && water_pixel(m,p))
  c=world_water(map_floor(r)/16.).rgb;
#ifndef EXTERIOR_PASS
 if(room_count>0 && m.x>=0 && m.z>=0)c=room_light(c,p/16.,0.);
 if(room_shadows && m.x>=0 && m.z>=0){
  // 物件遮住地面投影。只让原本露出的地板接收阴影和脚影。
  if(fill>=0 || surface_id(tile_relief(m,p))==0){
   vec2 shadow_uv=(map_floor(r)-shadow_origin)/vec2(textureSize(shadow_map,0));
   c*=room_occlusion(textureLod(shadow_map,shadow_uv,0.).rg);
   if(walking){
    for(int i=0;i<3;i++)c=mix(c,vec3(.065,.03,.085),foot_shadow(r,foot_rects[i]));
   }
  }
 }else
#endif
 if(!unlit_view && m.x>=0){
  vec2 ground_p=map_floor(r);
  vec2 at=ground_p/16.;
  vec2 px=floor(at*36.)/36.;
  float dy=at.y-explorer.y;
  float blur=dof*smoothstep(4.3,13.,-dy);
  float f=noise2(px*vec2(.70,.65));
  float grain=noise2(px*3.1);
  float slope=mountain_relief?mountain_light(m,p):1.;
  vec4 profile=fill>=0?vec4(0.):tile_relief(m,p);
  int object=surface_id(profile);
  bool ground=object==0 || object==BRIDGE;
  vec3 mask=vec3(0.);
  if(ground){
   if(streamed){
    vec2 uv=(ground_p-shadow_origin)/vec2(textureSize(shadow_map,0));
    mask.rg=textureLod(shadow_map,uv,0.).rg;
   }else if(inside(at) && !((bank_id==6 || bank_id==7 || bank_id==11) && cliff_tile(bank_id,m.x)!=0)){
    mask=textureLod(shades,at/world_size,1.35).rgb;
    mask.g=textureLod(shades,at/world_size,.45).g;
    mask.r=mix(mask.r,textureLod(shades,at/world_size,2.65).r,.48);
   }
   if(bank_id==16 && m.x==0x7e)mask.rg=vec2(0.);
   if(is_bridge(m.x))mask.r*=.61;
  }
  if(bank_id==19 && (m.x==0x86 || (m.x>=0x8c && m.x<=0x8f))){
   // 俯视保留原图的整格尺寸。按原图四像素一级的踏面减弱内角受光，提亮外沿。
   vec2 local=mod(floor(p)+.5,16.);
   float side=m.x==0x86?16.:(m.x<=0x8d?local.x:16.-local.x);
   float front=(m.x==0x8c || m.x==0x8f)?16.:16.-local.y;
   float depth=mod(min(front,side),4.);
   slope*=1.16-.41*smoothstep(.55,3.45,depth);
  }
  float fire=0.;
#ifndef RIDGE_VIEW
  bool wet=fill<0 && water_pixel(m,p) && !is_bridge(m.x);
  if(bank_id==2 && !indoor)wet=true;
  if(wet){
   c=river(at,at,t,fire);
   c=mix(c,vec3(.08,.38,.47),.51*blur);
   fire*=1.-blur*.81;
  }else
#endif
  if(ground || object==RIDGE || (object==LEAVES && (kind==0 || kind==5))){
   c*=ground_gain(blur,f,grain);
  }
  // 低透视中物件用自身脚点采光，不套用另一套偏色的面光。
  if(!ground && object!=RIDGE && object!=STONE){
   float h=height_at(profile,at.y);
   vec2 base=at;
   float lamp=0.;
   float heat=0.;
#ifndef RIDGE_VIEW
   if(object==BRAZIER){
    lamp=.12;
    if(m.x==(kind==8?71:32))heat=1.55*smoothstep(.46,.75,c.r);
   }else if((city && m.x==0x1f) || (bank_id==14 && (m.x==0xae || m.x==0xaf))){
    lamp=.18;
    heat=lamp_heat(c);
   }else if(object==ROOF || object==WALL){
    // 倒影和窗光共用房屋的脚线与完整原图高度，含招牌在上方预留的三行。
    for(int i=0;i<mirror_count;i++){
     vec4 bounds=mirror_bounds[i];
     float row=bounds.y-at.y;
     if(row<0. || row>=bounds.w || abs(at.x-bounds.x)>=bounds.z)continue;
     h=row;
     base.y=bounds.y;
     heat=window_heat(c,1.-row/bounds.w,bounds.w==4.);
     break;
    }
   }
#endif
   c=light_at(c,base,h,smoothstep(4.,12.,explorer.y-base.y),lamp);
   c+=warm_emission(heat,object==BRAZIER);
  }else{
   c=ground_color(c,at,r/16.,0.,dy,slope,mask,fire);
  }
  if(walking && ground && m.z>=0){
   for(int i=0;i<3;i++)c=mix(c,vec3(.065,.03,.085),foot_shadow(r,foot_rects[i]));
  }
 }
#ifndef MOBILE_TERRAIN
#define SHOW_SKY
#endif
#ifdef RIDGE_VIEW
#define SHOW_SKY
#endif
#ifdef SHOW_SKY
 if(mountain_sky(kind,surface)){
  c=mountain_relief && !unlit_view?distant_sky(r,t,SCREEN_UV.y):pix(surface,p);
 }
#endif
 if((backdrop_tile<0 && m.x<0) || ((kind==4 || kind==8) && m.x==8))c=vec3(0.);
 if(fill==-2)c=vec3(.09,.12,.16)+vec3(.04)*mod(floor(p.x/8.)+floor(p.y/8.),2.);
 COLOR=vec4(c,1.);
}

