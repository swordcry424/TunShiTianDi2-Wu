// 和一代 HdScenery.Surface、二代 shadow_relief.gd 共用相同编号。
const int LEAVES=1, ROOF=2, WALL=3, BRIDGE=4, RIDGE=5, STONE=6, FURNITURE=7;
const int CANVAS=8, PILLAR=9, RAMPART=10, HALL_PROP=11, CHEST=12;
const int CITY_WALL=13, WALL_WALK=14, HALL_SCREEN=15, BRAZIER=16;
uniform sampler2D shadow_atlas : filter_nearest, repeat_disable;

vec4 shadow_data(int id,vec2 p){
 if(id<0)return vec4(0.);
 ivec2 uv=ivec2(id%16,id/16)*16+ivec2(mod(floor(p),16.));
 return texelFetch(shadow_atlas,uv,0);
}
vec4 shadow_pixel(int id,vec2 p){
 vec4 data=shadow_data(id,p);
 return data.a>0.?data:vec4(0.);
}

int surface_id(vec4 s){return int(round(s.r*255.));}
float strip_start(vec4 s){return (round(s.a*255.)-1.)/16.;}
float height_at(vec4 s,float row){
 if(s.a==0.)return 0.;
 return max(0.,s.g*4.+(fract(row)-strip_start(s))*(s.b*8.-4.));
}
