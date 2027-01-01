// 0D 的台阶横跨 4..10 列。每八行像素一阶，亮边属于踏面，暗边属于立面。
// t 是从台面到底层的相对落差。台阶、边石均沿同一条视线取最近交点。
const int GROUND=0;
const int DECK=1;
const int TREAD=2;
const int RISER=3;
const int STONE_TOP=4;
const int STONE_END=5;
const int STONE_SIDE=6;

struct Surface {
	vec2 point;
	vec2 art;
	float t;
	int face;
};

void rail(vec2 top,vec2 base,float left,inout Surface s) {
	float t=max(0.,(top.y-9.)/(top.y-base.y));
	int face=t>0.?STONE_END:STONE_TOP;
	vec2 p=mix(top,base,t);
	if(p.x<left || p.x>=left+1.){
		float edge=p.x<left?left:left+1.;
		if(abs(base.x-top.x)<.000001)return;
		float side=(edge-top.x)/(base.x-top.x);
		if(side<t)return;
		t=side;
		p=mix(top,base,t);
		face=STONE_SIDE;
	}
	if(t<0. || t>s.t || p.y<3. || p.y>9.00001)return;
	s.point=p;
	s.t=t;
	s.face=face;
	// 用原图 5D 作贯通的石条顶面，5E 作前端和内外两侧。
	float u=clamp(p.x-left,0.,.99999);
	s.art=vec2(left+u,7.+fract(p.y));
	if(face==STONE_END)s.art.y=8.+min(t,.99999);
	if(face==STONE_SIDE)s.art=vec2(left+min(t,.99999),8.+fract(p.y));
}

Surface hall_surface(vec2 top,vec2 base) {
	Surface s=Surface(base,base,1.,GROUND);
	if(high<=0. || top.y<3. || base.y>=9. || max(top.x,base.x)<3. || min(top.x,base.x)>=12.)return s;
	for(int i=0;i<4;i++){
		float first=7.+float(i)*.5;
		float last=first+.5;
		float t=float(i)*.25;
		vec2 p=mix(top,base,t);
		vec2 src=p;
		int face=p.y<7.?DECK:TREAD;
		if(p.y>=last){
			if(mix(top.y,base.y,t+.25)>=last)continue;
			float edge=(top.y-last)/(top.y-base.y);
			p=mix(top,base,edge);
			// 原图每级第 5 至 8 行从踏步前沿向下铺到下一阶。
			src=vec2(p.x,first+.25+clamp(edge-t,0.,.24999));
			t=edge;
			face=RISER;
		} else if(face==TREAD) {
			src.y=first+(p.y-first)*.5;
		}
		if(p.x>=4. && p.x<11.)s=Surface(p,src,t,face);
		break;
	}
	rail(top,base,3.,s);
	rail(top,base,11.,s);
	return s;
}

float dais_shade(Surface s) {
	vec2 p=s.point;
	if(s.face==GROUND){
		// 阶脚与边石的接触阴影只落在底层。
		vec2 gap=max(vec2(abs(p.x-7.5)-4.5,p.y-9.),vec2(0.));
		return 1.-.40*exp(-6.7*length(gap));
	}
	if(s.face==STONE_TOP)return 1.03;
	if(s.face==STONE_END)return .96-.19*s.t;
	if(s.face==STONE_SIDE)return (p.x<7.5?.94:.79)-.22*s.t;
	float edge=min(p.x-4.,11.-p.x);
	float shade=1.-.32*smoothstep(.0,.7,s.t)*(1.-smoothstep(0.,.26,edge));
	if(s.face==RISER)shade*=.90-.19*fract(4.*s.t);
	if(s.face==TREAD){
		float u=fract(p.y*2.);
		if(p.y>=7.5)shade*=.76+.24*smoothstep(.0,.32,u);
		shade*=1.+.075*smoothstep(.74,.95,u);
	}
	return shade;
}

// 民居的两格木梯每四个原像素一级，两侧上四行为平台封边，下面二十行为竖板。
uniform vec4 loft;
Surface wood_surface(vec2 top,vec2 base){
	Surface s=Surface(base,base,1.,GROUND);
	float dy=top.y-base.y;
	if(top.y<2. || base.y>=loft.w+2. || max(top.x,base.x)<loft.x || min(top.x,base.x)>=loft.y)return s;
	bool gap=top.x>=loft.z && top.x<loft.z+1.;
	if(top.x>=loft.x && top.x<loft.y && top.y<loft.w+(gap?0.:.25))return Surface(top,top,0.,DECK);
	float face=(top.y-loft.w-.25)/dy;
	if(face>=0. && face<=1.){
		vec2 q=mix(top,base,face);
		if(q.x>=loft.x && q.x<loft.y && (q.x<loft.z || q.x>=loft.z+1.))
			s=Surface(q,vec2(q.x,loft.w+.25+1.24999*face),face,STONE_END);
	}
	if(max(top.x,base.x)<loft.z || min(top.x,base.x)>=loft.z+1.)return s;
	float dx=base.x-top.x;
	for(int i=0;i<8;i++){
		float first=loft.w+float(i)*.25;
		float last=first+.25;
		float start=float(i)*.125;
		float t=max(start,(top.y-last)/dy);
		int side=t>start?RISER:TREAD;
		float x=mix(top.x,base.x,t);
		if(x<loft.z || x>=loft.z+1.){
			if(abs(dx)<.000001)continue;
			float at=((x<loft.z?loft.z:loft.z+1.)-top.x)/dx;
			if(at<t)continue;
			t=at;
			side=STONE_SIDE;
		}
		if(t>s.t)continue;
		vec2 q=mix(top,base,t);
		if(q.y<first || q.y>last+.00001)continue;
		vec2 wood_uv=vec2(clamp(q.x,loft.z+.0001,loft.z+.9999),first);
		if(side==TREAD)wood_uv.y+=.0625+.5*(q.y-first);
		else if(side==RISER)wood_uv.y+=.1875+min(.0624,(t-start)*.5);
		else wood_uv.x=loft.z+.09;
		s=Surface(q,wood_uv,t,side);
	}
	return s;
}
float dais_shade_wood(Surface s){
	vec2 p=s.point;
	float gap=abs(p.x-loft.z-.5)-.5;
	float edge=min(p.x-loft.x,loft.y-p.x);
	if(s.face==DECK)return 1.-.27*exp(-7.*max(0.,edge));
	if(s.face==TREAD){
		float along=fract(p.y*4.);
		return (.74+.26*smoothstep(.0,.38,along))*(1.-.25*exp(14.*gap));
	}
	if(s.face==RISER)return .85-.24*fract(s.t*8.);
	if(s.face==STONE_SIDE)return .58;
	if(s.face==STONE_END){
		// 楼板封边下方、贴墙和楼梯接入竖板的阴角。
		float corner=min(edge,gap);
		return (.97-.32*s.t-.18*exp(-14.*s.t))*(1.-.36*exp(-5.*max(0.,corner)));
	}
	if(edge<0. || p.y<loft.w)return 1.;
	vec2 d=vec2(max(gap,0.),max(p.y-loft.w-2.,0.));
	float contact=min(p.y-loft.w-.25,length(d));
	return 1.-.58*exp(-4.4*max(0.,contact));
}
