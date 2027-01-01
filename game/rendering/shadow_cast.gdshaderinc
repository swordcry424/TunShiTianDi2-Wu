// 在世界坐标中求遮挡，地图照明与离屏投影共用同一高度轮廓。
#include "res://game/rendering/shadow_height.gdshaderinc"
uniform bool mountain_relief=false;
bool tomb_landing(int id,vec2 p){
 return (id==0x7e || id==0x7f || id==0x84 || id==0x87) && mod(p.y,16.)>=8.;
}
vec4 tile_relief(ivec3 tile,vec2 p){
 if(tile.x<0 || tile.z==255 || mountain_sky(kind,tile.x))return vec4(0.);
 // 洞窟和山道的岩层由属性标出。火盆、墓室器物按各自的透明轮廓采样。
 // 轮廓外的透明像素仍记录所属材质。仅无轮廓数据的岩壁使用整格高度。
 // 景帝陵后墙 7E/7F、84/87 下半格已经是石台，不把它当成整格岩墙向台面投影。
 if(bank_id==19 && tomb_landing(tile.x,p))return vec4(0.);
 // 六甲天书、兵粮洞的 90 是左坡，7E 是后沿。它们向右、向下接上层地面，
 // 顶部和地面齐平，不能当成独立石柱再往台面上投影。94 和 0C/0D 仍朝低处投影。
 if(bank_id==16 && (tile.x==0x90 || tile.x==0x91 || tile.x==0x7e || tile.x==0x95 || tile.x==0x9b))return vec4(0.);
 vec4 s=shadow_data(tile.x,p);
 // 山道的崖面由连续标高投影。碎石则只用前景轮廓，切勿把整片台面投成黑边。
 if(mountain_relief && tile.y==13 && s.r==0.)return vec4(0.);
 if((kind==4 || kind==8 || kind==12) && tile.y==13 && s.r==0.)
  return vec4(float(STONE)/255.,.83*.25,.5,1./255.);
 if(s.a==0.)return vec4(0.);
 if((bank_id==8 || bank_id==11) && tile.x==130){
  int below=cell(p+vec2(0.,16.)).x;
  if(below==131 || below==132)s.r=float(CITY_WALL)/255.;
 }
 // 同一株树、同一座峰使用世界坐标，滚动镜头时高度不变。
 int type=surface_id(s);
 vec2 at=floor(p/16.);
 if(type==RIDGE && s.g>.25){
  float change=.19*sin(dot(at,vec2(3.7,.8)));
  s.gb+=vec2(change*.25,-change*.125);
 }else if(type==LEAVES && city && strip_start(s)==0.){
  float change=.05*sin(dot(at,vec2(21.,2.7)));
  s.gb+=vec2(change*.25,-change/3.);
 }
 return s;
}

vec4 relief_at(vec2 p){
 return tile_relief(scenery(p),p);
}

// 沿日光反向采样，树冠、屋檐的投影朝底座收拢，山石的投影则贴近地面。
float occlusion(vec2 point, float receiver, float distance, inout float contact) {
 bool overworld = kind == 0;
 vec2 pos = point - vec2(0.756, overworld ? 0.44 : 0.71) * distance;
 vec4 blocker = relief_at(pos * 16.0);
 if (blocker.a == 0.0) return 0.0;
 int surface = surface_id(blocker);
 if (surface == HALL_SCREEN || surface == BRAZIER) return 0.0;
 float h = height_at(blocker, pos.y);
 // 柱、家具和墙脚的近影在灯下仍然可见。沿轮廓向右下延伸，矮件最多四像素。
 if (surface == PILLAR || surface == HALL_PROP || surface == FURNITURE || surface == STONE) {
  float reach = surface == PILLAR ? 0.78 : (surface == STONE ? 0.58 : 0.41);
  if(mountain_relief && surface==STONE)reach=.32;
  if(surface==STONE && blocker.g<.06)reach=.18;
  float shade = 1.0 - smoothstep(reach - 0.25, reach + 0.09, distance + receiver);
  contact = max(contact, (surface == STONE ? 0.47 : 0.60) * shade);
  return shade;
 }
 if (surface == CHEST) {
  // 箱脚离格边 1 像素。按到箱脚的距离渐淡，避免按采样步长留下阶梯状色带。
  if (receiver > 0.0 || distance > 0.7) return 0.0;
  vec2 edge = max((point - floor(pos)) * 16.0 - vec2(15.0), vec2(0.0));
  float reach = length(edge * vec2(0.9, 1.08));
  float shade = 1.0 - smoothstep(1.5, 5.4 + 2.8 * h, reach);
  // 火把、帐灯照亮的地面也要保留贴地的实影。
  contact = max(contact, 0.79 * shade);
  return shade;
 }
 if (surface == CITY_WALL || surface == WALL_WALK) {
  // 连续砖墙的投影从墙脚开始，按实际像素距离衰减，避免沿长墙出现分段的影带。
  vec2 gap = max(point - (floor(pos) + vec2(1.0)), vec2(0.0)) / vec2(0.756, 0.71);
  float reach = max(gap.x, gap.y);
  if(gap.x>0. && gap.y>0.){
   // 采样跨到斜上方一格时，连续墙体仍用最近墙脚，只有真正的墙角按两轴衰减。
   vec2 beside=(gap.x<gap.y?vec2(pos.x,point.y):vec2(point.x,pos.y))*16.;
   int neighbor=surface_id(shadow_pixel(cell(beside).x,beside));
   if(neighbor==CITY_WALL || neighbor==WALL_WALK)reach=min(gap.x,gap.y);
  }
  reach+=receiver;
  contact = max(contact, 0.46 * (1.0 - smoothstep(0.0, 0.36, reach)));
  return 1.0 - smoothstep(0.08, 1.05, reach);
 }
 // 贴着树干、墙根和帐脚的窄影单独保留。屋檐和悬空树冠只投宽影。
 if(!overworld && (surface==LEAVES || surface==WALL || surface==CANVAS)){
  float foot=(1.-smoothstep(.08,.48,h))*(1.-smoothstep(.12,.31,distance));
  contact=max(contact,.26*foot);
 }
 if (surface == RIDGE) h = 0.26 + min(h, 1.0) * 0.16;
 else if (surface == LEAVES && overworld) h = 0.16 + 0.23 * h;
 else if (surface == LEAVES) {
  // 林间有透光的空隙，只在光线穿过树冠时投影，避免描出三角形的实心侧壁。
  float canopy = h * 0.8 - receiver - distance;
  return smoothstep(-0.19, 0.04, canopy) * (1.0 - smoothstep(0.13, 0.34, canopy));
 }
 else if (surface == RAMPART) h = 0.36;
 else if (surface == ROOF || surface == WALL || surface == CANVAS) h *= 0.8;
 return smoothstep(-0.10, 0.19, h - receiver - distance);
}

// 沟底只贴着坡脚变暗，内、外角取两条边的最近距离，不叠加黑角。
float lower_contact(int tile,vec2 p){
 if(tile<0x70 || tile>0x75)return 0.;
 vec2 gap=16.-mod(p,16.);
 float d=8.;
 if(gap.x<d){
  int right=scenery(p+vec2(16.,0.)).x;
  if(right==0x90 || right==0x91 || right==0x98)d=gap.x;
 }
 if(gap.y<d){
  int below=scenery(p+vec2(0.,16.)).x;
  if(below==0x7e || below==0x91 || below==0x95)d=gap.y;
 }
 return 1.-smoothstep(0.,8.,d);
}

float ground_occlusion(int tile,vec2 p,float h,out float contact){
 vec2 point=p/16.;
 contact=0.;
 // 贴墙石台与墙沿齐高，既不接收上半墙的落影，也不影响台上宝箱的接触影。
 if(bank_id==19 && tomb_landing(tile,p))return 0.;
 if(kind==12 && mountain_sky(kind,tile))return 0.;
 // 后沿接竖壁时，94 的投影只能落到沟底，不能从墙端越过转角压住红色高光。
 if(bank_id==16 && tile==0x7e)return 0.;
 float shade=0.;
 if(bank_id==16){
  float foot=lower_contact(tile,p);
  contact=max(contact,.45*foot);
  shade=max(shade,.55*foot);
 }
 // 最左一列墙脚也有贴地暗部，斜上方的采样线会错过这段墙的端点。
 if(city && mod(p.y,16.)<4.){
  int above=surface_id(relief_at(p-vec2(0.,16.)));
  if(above==CITY_WALL || above==WALL_WALK){
   float foot=1.-smoothstep(0.,4.,mod(p.y,16.));
   contact=max(contact,.46*foot);
   shade=max(shade,foot);
  }
 }
 // 每步沿光线前进约一个原像素，避免隔几格复制一次树冠和屋檐的轮廓。
 int steps=kind==0?7:15;
 for(int i=0;i<=steps;i++){
  float t=mix(.12,kind==0?.67:1.34,float(i)/float(steps));
  shade=max(shade,occlusion(point,h,t,contact));
 }
 return shade;
}
