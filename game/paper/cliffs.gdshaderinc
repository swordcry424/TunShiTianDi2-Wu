// 山寨、村庄和关隘的浅色台地。沿墙体的同一条视线求交，按实际崖脚定位。
#include "cliff_mask.gdshaderinc"

// 原图的外缘描边只应该出现在悬崖边。抬高后两侧相接的部分要接回纯台顶，
// 前缘按落脚的两排岩石选择。相邻台面应保持连续。
int cliff_lid(ivec2 cell,vec2 q){
	bool west=cap(cell-ivec2(1,0))==0;
	bool east=cap(cell+ivec2(1,0))==0;
	bool north=cap(cell-ivec2(0,1))==0;
	bool south=cap(cell+ivec2(0,1))==0;
	if(bank_id!=11){
		// 村落把右手崖缘移到 D6/D7，原 12/13 在这个图集中是岩石。
		if(north)return east?11:(west?(bank_id==7?215:19):3);
		if(south)return east?5:(west && bank_id==6?6:4);
		return east?10:(west?(bank_id==7?214:18):2);
	}
	int edge=east?214:(west?215:219);
	if(south)return east?222:(west?223:219);
	if(!north || edge==219)return edge;
	int corner=east?240:241;
	// 原色一致时改用连续台面的同相位像素，保留真正的角部轮廓。
	int tag=int(round(texelFetch(atlas,texel(corner,q),0).r*255.));
	if((tag & 32) != 0)return edge;
	return corner;
}
int cliff_hit(vec2 ray,float denom,inout vec2 p,inout vec2 uv,inout float z,inout float slope){
	vec2 top=map_point(ray.x,(ray.y+cliff_rise)/denom);
	ivec2 cell;
	vec2 hit;
	float depth;
	int face;
	if(!trace_solid(top,p,cell,hit,depth,face))return 0;
	int id=cap(cell);
	if(face==0){
		p=top;
		uv=top;
		z=cliff_rise;
		return cliff_lid(cell,top);
	}
	bool lateral=face==2;
	bool left=top.x>p.x;
	int lower=bank_id==11?(left?220:221):20;
	if(!lateral && (id==17 || (id>=20 && id<=23) || id==220 || id==221))lower=id;
	float v=min(1.9999,depth*2.);
	uv=vec2(lateral?hit.y:hit.x,v);
	p=hit;
	z=cliff_rise*(1.-depth);
	slope=mix(1.,(lateral?.84:1.)-.21*depth,fx);
	return v<1.?lower-8:lower;
}
