// 地表与投影缓冲共用格子、邻屏和水岸的判定。
uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform int kind;
uniform int bank_id;
uniform bool city;
uniform bool overview;
uniform int layer_view=0;
uniform bool empty_region;
#include "res://game/rendering/terrain_edge.gdshaderinc"
ivec3 scenery(vec2 p){
 ivec3 v=cell(p);
 if(finite_map && v.x<0)return v;
 if(!overview && layer_view==0 && !empty_region && (v.x<0 || v.z==255))return terrain_edge(p);
 // FC 岸边使用同一帧水纹的深色副本。统一取明水，岸影交给 bank_shadow。
 // 65 是半格土岸。洞窟 B0 系列是不可通行的水，与碰撞属性分开。
 if(kind==4 && (bank_id==9 || bank_id==16) && v.x>=176 && v.x<=182){
  v.xy=ivec2(176,10);
 }else if(v.y==10){
  if(city)v.x=84;
  if(kind==5)v.x=9;
  if((kind==6 || kind==9) && (v.x!=101 || mod(p.y,16.)>=8.))v.x=99;
  if(kind==4 && bank_id==16)v.x=48;
 }else if(kind==5 && v.x>=96 && v.x<=101)v.x=96;
 return v;
}

// 博望坡等地图有两套水纹，碰撞属性分别为 10 和 13。
bool is_water(ivec3 tile){
 // 大地图 64 与 50 的水纹完全相同，通行属性 9 仍由原地图处理。
 return tile.y==10 || (kind==0 && tile.x==0x64) || (kind==5 && tile.x>=96 && tile.x<=101);
}

// 北岸、桥沿和西岸用一代的六个像素偏移。按原图水色区分混在同格的岸和水。
bool water_pixel(ivec3 tile,vec2 p){
 // 大地图 4A、4B 的通行属性是草地，仍要让原画中的蓝色岸角接上水纹。
 bool corner=kind==0 && (tile.x==0x4a || tile.x==0x4b);
 if(tile.x<0 || (!corner && !is_water(tile)))return false;
 ivec2 uv=ivec2(tile.x%16,tile.x/16)*16+ivec2(mod(floor(p),16.));
 return (int(round(texelFetch(atlas,uv,0).r*255.)) & 1) != 0;
}
