// 单格楼梯沿横向分四级，原画每级宽 4 像素。按图块的左右方向确定高端。
void stair_hit(vec2 g,vec2 v,inout Hit hit,inout float alpha){
	bool reverse=stair<0;
	if(reverse){g.x=16.-g.x;v.x=-v.x;}
	if(abs(stair)==1){
		// 上楼：踏面、每一级的前端、相邻阶的高差都可以被看到。
		for(int i=0;i<4;i++){
			float n=float(i);
			float height=(4.-n)*step_height;
			vec3 q;
			int face;
			if(!slab(g,v,vec3(n*4.,-13.,0.),vec3(n*4.+4.,0.,height),q,face))continue;
			float top=indoor?7.:9.;
			float u=clamp(q.x,4.*n,4.*n+3.999);
			float y=n*2.+(q.y+13.)*top/13.;
			float shade=1.17-.10*smoothstep(-13.,-10.,q.y);
			if(face!=0){
				float t=1.-q.z/height;
				y=mix(n*2.+top,15.99,t);
				shade=face==1?.91-.32*t:.56;
				if(face==2)u=4.*n+2.;
			}
			hit=Hit(vec2(u,y),q.z,shade);
			break;
		}
		if(hit.h < -80. && fx>0.){
			vec2 shift=vec2(reverse?-1.5:1.5,1.);
			vec2 gap=max(abs(g-vec2(8.,-6.5)-shift)-vec2(7.9,6.35),vec2(0.));
			alpha=.54*exp(-.18*dot(gap,gap));
			if(alpha>.01)hit=Hit(vec2(0.),0.,1.);
		}
	}else{
		// 下楼：从地面开孔向内求交，前沿遮住埋在地板以下的部分。
		if(g.x<0. || g.x>=16. || g.y< -16. || g.y>=0.)return;
		hit=Hit(vec2(g.x,g.y+16.),0.,g.y> -2.?1.18:1.);
		if(g.x>=1. && g.x<15. && g.y>=-14. && g.y< -2.){
			float back=(-14.-g.y)/v.y;
			float side=abs(v.x)<.00001?-99.:((v.x>0.?1.:15.)-g.x)/v.x;
			float limit=max(back,side);
			hit=Hit(vec2(clamp(g.x,1.,14.),.5),limit,.18+.30*exp(limit*.55));
			for(int i=0;i<4;i++){
				float n=float(i);
				float z=-(n+.5)*step_height;
				if(z<limit)break;
				vec2 q=g+v*z;
				float u=clamp((q.x-1.)/3.5,0.,3.9999);
				if(floor(u)!=n)continue;
				// 井口的亮框独立保留。每级取自己的浅色石纹，越深的踏面越暗。
				float tx=min(13.9,n*4.+(indoor?.1:1.1)+fract(u)*(indoor?3.8:3.1));
				float y0=2.+2.*n;
				float ty=mix(y0,indoor?11.99:13.99,(q.y+14.)/12.);
				float shade=(1.21-.16*n)*(.62+.38*smoothstep(0.,2.4,q.y+14.));
				hit=Hit(vec2(tx,ty),z,shade);
				break;
			}
		}
	}
	if(reverse)hit.art.x=16.-hit.art.x;
}
