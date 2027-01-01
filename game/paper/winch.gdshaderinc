// 横轴的各段沿 X 轴同心。与实体圆柱求交后回到原画横截面取色，端面沿用对应的轮缘像素。
void axle_section(vec2 g,vec2 v,float lo,float hi,float radius,float row,inout Hit hit){
	vec2 ray=vec2(v.y,1.);
	vec2 offset=vec2(g.y+16.,-16.);
	float inv=inversesqrt(dot(ray,ray));
	float across=(offset.x-offset.y*v.y)*inv;
	float chord=radius*radius-across*across;
	if(chord<0.)return;
	float t=-dot(offset,ray)*inv*inv;
	float reach=sqrt(chord)*inv;
	float vx=abs(v.x)>.00001?v.x:.00001;
	vec2 ends=(vec2(lo,hi)-g.x)/vx;
	float z=min(t+reach,max(ends.x,ends.y));
	if(z<max(t-reach,min(ends.x,ends.y)) || z<=hit.h)return;
	bool end_face=z<t+reach-.0001;
	vec2 n=(offset+z*ray)/radius;
	float shade=.73+.55*n.y-.19*n.x;
	float u=clamp(g.x+v.x*z,lo+.01,hi-.01);
	if(end_face){
		// 端面从对应金属轮缘向内取色，避开原图两侧的地毯、缝隙和黑底。
		float bevel=smoothstep(.82,1.,length(n));
		shade=(v.x<0.?.77:.50)+.18*n.y+bevel*.24;
		if(radius>8.){
			if(lo>=48.)u=v.x<0.?49.5:54.5;
			else u=v.x<0.?6.5:8.5;
		}
	}
	hit=Hit(vec2(u,row+across),z,clamp(shade,.49,1.38));
}

void winch_hit(vec2 g,vec2 v,float rows,inout Hit hit){
	vec3 p;
	int face;
	// 外侧纵杆接入轮心。杆顶和两侧分别采样原图 49 的三列。
	if(slab(g,v,vec3(51.,8.-rows,14.5),vec3(54.,-16.,17.5),p,face)){
		vec2 uv=vec2(clamp(p.x,51.01,53.99),p.y+rows-8.);
		hit=Hit(uv,p.z,face==0?1.13:.62);
	}
	float row=rows-24.;
	axle_section(g,v,0.,4.,2.,row,hit);
	axle_section(g,v,4.,6.,10.5,row-.5,hit);
	axle_section(g,v,6.,10.,15.5,row-.5,hit);
	axle_section(g,v,10.,13.,2.,row,hit);
	axle_section(g,v,13.,48.,3.5,row+.5,hit);
	axle_section(g,v,48.,56.,13.,row,hit);
}
