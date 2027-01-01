#include "res://game/rendering/mountain_sky.gdshaderinc"
uniform int backdrop_tile;
uniform int loop_columns=0;
// 按图集选择可以连铺的原图块。只给地面和水面取样用，避免把物件和出口投影到边界外。
int paired_tile(int first,int tile,int parity,int delta){
 if(tile==first || tile==first+1)return first+((tile-first)^delta);
 return first+parity;
}

ivec3 terrain_edge(vec2 p){
 ivec2 k=ivec2(floor(p/16.));
 ivec2 at=clamp(k,ivec2(0),textureSize(grid,0)-1);
 ivec2 edge=ivec2(round(texelFetch(grid,at,0).rg*255.));
 int id=edge.x;
 int parity=(k.x+k.y)&1;
 int delta=(k.x+k.y-at.x-at.y)&1;
 int tile=id;
 // 第三分量为负表示纯背景，室内留黑时不采样图集。
 if(kind==0){
  if(id!=3)return ivec3(80,10,-1);
 }else if(kind==1){
  if(edge.y==10)return ivec3(84,10,-1);
  tile=backdrop_tile;
 }else if(kind==2 || kind==3){
  return ivec3(backdrop_tile,(bank_id==2 && backdrop_tile==201)?10:0,-1);
 }else if(kind==4 || kind==8){
  // 洞口外保留空白。
  return ivec3(8,9,-1);
 }else if(kind==5){
  // 石兵八阵的宽屏边缘从同一行的原版分屏取格，连同石堆属性和投影一起循环。
  if(loop_columns>0 && k.y==at.y && k.x!=at.x){
   return cell(vec2(mod(p.x,16.*float(loop_columns)),p.y));
  }
  if(edge.y==10 || (id>=96 && id<=101))return ivec3(9,10,-1);
  // 横向续接原图的林冠、树干和脚下草地。只横向延续同一行，避免把树干向下重复。
  if(k.x!=at.x && k.y==at.y){
   if((id>=4 && id<=7) || id==12 || id==13)return ivec3(id^delta,0,-1);
   // 原格的脚下暗边由光照层处理，不把旧阴影重复到草地上。
   if(id==55 || id==78 || id==79)return ivec3(32,0,-1);
   if(id==58)return ivec3(58,0,-1);
   // 水道西侧已经是完整的岸角，岸外留水。
   if(id==0x2a || id==0x2c || id==0x2e || id==0x5c)return ivec3(9,10,-1);
  }
  if(k.y!=at.y){
   // 林间南北向通道。两侧树叶隔行交替，草地和脚边的阴影不随之交替。
   if(id==10 || id==11 || id==16 || id==17 || id==38 || id==39)return ivec3(id^delta,0,-1);
   if(id==0x24 || id==0x38 || id==0x58 || id==0x29 || id==0x3b)return ivec3(32,0,-1);
   if(id==0x5c || id==0x5d)return ivec3(id,0,-1);
   if(k.y<0 && (id==6 || id==7 || id==0x12))return ivec3(9,10,-1);
   // 南端草岸只剩树冠时，沿原图的下缘、树干两行接回水面。
   if(k.y>at.y && at.y>0 && (id==6 || id==7)){
    int above=int(round(texelFetch(grid,at-ivec2(0,1),0).r*255.));
    if(above==0x39){
     if(k.y-at.y==1)return ivec3(4+parity,0,-1);
     if(k.y-at.y==2)return ivec3(12+(parity^1),0,-1);
     return ivec3(9,10,-1);
    }
   }
  }
  tile=(id==32 || (id>=55 && id<=58) || (id>=89 && id<=91))?32:paired_tile(2,id,parity,delta);
 }else if(kind==6 || kind==9){
  if(edge.y==10)return ivec3(99,10,-1);
  // 河坝北端的两格墙在俯视图是 82，倾斜图抽走立面后为 18。两侧均为水才续水。
  bool wall=id==0x82 || (id==0x18 && edge.y==0);
  if(bank_id==8 && k.y<0 && wall && at.x>=2 && at.x+2<textureSize(grid,0).x){
   int west=int(round(texelFetch(grid,at-ivec2(2,0),0).g*255.));
   int east=int(round(texelFetch(grid,at+ivec2(2,0),0).g*255.));
   if(west==10 && east==10)return ivec3(99,10,-1);
  }
  // 30/31 和 18/19 为同一对土色，按原格相位续接，避免每个 15 行分屏错一格。
  int earth=(id==48 || id==49)?id-24:id;
  if(id==0x4e && (bank_id==6 || bank_id==7))earth=24+((at.x+at.y%15)&1);
  tile=paired_tile(24,earth,parity,delta);
  if((bank_id==6 || bank_id==7) && id>=2 && id<=23 && id!=7 && id!=16)tile=2;
  if(bank_id==7 && (id==214 || id==215))tile=2;
  if((bank_id==6 || bank_id==7) && k.y!=at.y && k.x==at.x && at.x>0 && at.x+1<textureSize(grid,0).x){
   if(id==0x0a || id==0x12 || (bank_id==7 && id==0xd6))tile=id;
  }
  // 连片林地可以续铺，单株树和边缘的小树冠不能拉成整条林带。
  if(id==39 || (id>=52 && id<=59) || (id>=74 && id<=77))tile=39;
  if(bank_id==11 && (id==219 || id==214 || id==215))tile=219;
  if(bank_id==11 && (id==242 || id==243))tile=242;
 }else if(kind==12){
  tile=paired_tile(9,id,parity,delta);
  if(mountain_sky(kind,id))tile=0x20;
  if(id==2 || id==3)tile=paired_tile(2,id,parity,delta);
  if(id>=96 && id<=104)tile=96;
 }
 return ivec3(tile,0,-1);
}
