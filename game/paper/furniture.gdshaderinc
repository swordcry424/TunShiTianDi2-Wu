// 陶罐和圆凳绕各自的竖轴取截面。口沿、罐肩与罐底半径不同，口内保留原图的深色。
float radius_at(float h){
	if(shape==2)return 4.55-.95*(1.-smoothstep(0.,3.,h))-.48*smoothstep(3.,5.,h)*(1.-smoothstep(6.,8.,h));
	return 3.25+4.1*sqrt(max(0.,1.-pow(abs(h-6.)/6.,2.)))+2.*smoothstep(11.5,13.,h);
}

void round_hit(vec2 g,vec2 v,inout Hit hit){
	bool jar=shape==1;
	float cx=jar?7.5:(bank==2 || bank==14?5.5:6.5);
	vec2 axis=vec2(cx,jar?-4.6:-3.5);
	g-=axis;
	float high=jar?14.5:10.;
	vec2 q=g+v*high;
	float rad=radius_at(high);
	float depth=jar?.78:.91;
	vec2 uv=q/vec2(rad,rad*depth);
	if(dot(uv,uv)<=1.){
		float row=(jar?3.:3.95)+uv.y*(jar?2.8:2.9);
		float edge=smoothstep(.62,1.,length(uv));
		hit=Hit(vec2(cx+uv.x*(jar?5.1:4.35),row),high,1.16+.14*edge-.10*uv.x);
		return;
	}
	// 从上往下搜索第一个壶身截面。半像素采样只用于求交，花纹仍按整像素读取。
	if(abs(g.x)>16. || g.y>8. || g.y+v.y*high< -8.)return;
	// 罐肩和圆凳的外接椭圆限制能命中的高度。仍按原来 32 个截面取样，保留首个交点。
	vec2 a=g/vec2(1.,depth);
	vec2 b=v/vec2(1.,depth);
	float inv=1./dot(b,b);
	float mid=-dot(a,b)*inv;
	vec2 near_p=a+b*mid;
	float margin=(jar?56.25:21.16)-dot(near_p,near_p);
	if(margin<0.)return;
	float span=sqrt(margin*inv);
	int first=max(1,int(floor(32.*(1.-(mid+span)/high))));
	int last=min(32,int(ceil(32.*(1.-(mid-span)/high))));
	for(int i=first;i<=last;i++){
		float h=high*(1.-float(i)/32.);
		vec2 pos=g+v*h;
		rad=radius_at(h);
		uv=pos/vec2(rad,rad*depth);
		if(dot(uv,uv)>1.)continue;
		float y=mix(art_rows-.1,jar?5.:6.,h/high);
		float u=cx+pos.x;
		float light=.76+.28*max(0.,.82*uv.y-.76*uv.x)-.19*uv.x;
		light+=.16*exp(-36.*pow(abs(uv.x+.38),2.))*smoothstep(1.,6.,h);
		light*=.64+.36*smoothstep(0.,2.9,h);
		if(jar && h>12.){y=5.;light*=.83;}
		hit=Hit(vec2(u,y),h,floor(light*12.+.5)/12.);
		return;
	}
}

// 原始桌面、桌沿和桌腿分开投影。长桌共用完整贴图，侧面只取端头木纹。
void table_hit(vec2 g,vec2 v,vec2 size,inout Hit hit){
	bool wide=size.y>16.;
	bool tray=shape==7;
	float w=size.x-(shape==4 && !wide?0.:1.);
	float cut=wide?19.:(tray && bank==2?8.:9.);
	float edge=wide?23.:(tray?art_rows:(bank==3?13.:12.));
	float high=wide?15.:(tray?6.5:8.5);
	float low=wide?10.:(tray?0.:4.5);
	float rear=wide?-24.:-12.;
	vec3 q;
	int face;
	if(slab(g,v,vec3(0.,rear,low),vec3(w,-1.,high),q,face)){
		float u=clamp(q.x,0.,w-.01);
		float y=min(cut-.001,(q.y-rear)/(-1.-rear)*cut);
		float light=1.09+.035*q.y/(-rear);
		if(face!=0){
			float t=(high-q.z)/(high-low);
			y=mix(cut,edge-.01,t);
			light=face==1?.92-.18*t:.62;
			if(face==2)u=q.x<w*.5?1.:w-2.;
		}
		hit=Hit(vec2(u,y),q.z,light);
		return;
	}
	// 镂空桌脚沿用原 alpha，留出桌下的地面。
	for(int j=0;j<2;j++){
		float y=j==0?-1.78:rear+1.6;
		float z=(y-g.y)/v.y;
		vec2 at=g+v*z;
		if(z<0. || z>low || at.x<0. || at.x>=w)continue;
		if(tray)continue;
		float ty=mix(edge,art_rows-.01,1.-z/low);
		hit=Hit(vec2(at.x,ty),z,j==0?.83:.54);
		return;
	}
}

// 布面以原图像素为单位。先求包围盒，再从边缘收进到褥面，沿视线找首个交点。
// 上表面与垂下的边沿共用原来一幅图，枕芯单独贴合床头。
uniform float bed_height;
uniform bool tucked=false;

bool cloth_hit(vec2 g,vec2 v,vec2 lo,vec2 hi,float base_z,float height,float radius,out vec3 q){
	int face;
	if(!slab(g,v,vec3(lo,base_z),vec3(hi,height),q,face))return false;
	vec2 inset=min(q.xy-lo,hi-q.xy);
	if(min(inset.x,inset.y)>=radius)return true;
	// 只在软边内步进。转动镜头时轮廓与被面一同移动，不增加新纹理。
	vec2 edge=vec2(radius);
	float z=q.z;
	for(int i=0;i<12;i++){
		q=vec3(g+v*z,z);
		inset=min(q.xy-lo,hi-q.xy);
		if(z<base_z || min(inset.x,inset.y)<-.001)break;
		vec2 fold=max(edge-inset,vec2(0.));
		float rise=max(0.,z-height+radius);
		if(dot(fold,fold)+rise*rise<=radius*radius+.001){
			if(i>0){
				float step_z=.125;
				for(int j=0;j<3;j++){
					vec2 a=g+v*(z+step_z);
					vec2 f=max(edge-min(a-lo,hi-a),vec2(0.));
					float dz=max(0.,z+step_z-height+radius);
					if(dot(f,f)+dz*dz<=radius*radius)z+=step_z;
					step_z*=.5;
				}
				q=vec3(g+v*z,z);
			}
			return true;
		}
		z-=.25;
	}
	return false;
}

void bed_hit(vec2 g,vec2 v,bool along,inout Hit hit){
	vec2 span=along?vec2(15.,30.):vec2(31.,14.);
	g.y+=span.y+1.;
	vec3 q;
	int face;
	float top_rows=along?29.:12.;
	vec2 to_art=vec2(1.,top_rows/span.y);
	float deck=bed_height-2.65;
	vec2 pillow_a=along?vec2(4.,2.):vec2(2.,1.);
	vec2 pillow_b=along?vec2(11.,6.):vec2(8.,9.);
	if(cloth_hit(g,v,pillow_a/to_art,pillow_b/to_art,deck,bed_height+.75,1.7,q)){
		vec2 uv=clamp(q.xy*to_art,pillow_a,pillow_b-.01);
		float len=pillow_b.y-pillow_a.y;
		float run=q.y*to_art.y-pillow_a.y-.6+(bed_height+.75-q.z)*.94;
		uv.y=pillow_a.y+len*clamp(run/(len-.6+.94*(bed_height+.75-deck)),0.,.999);
		hit=Hit(uv,q.z,1.);
		return;
	}
	vec2 start=along?vec2(0.,7.):vec2(8.,0.);
	// 有人卧床时抬起原图的被面，枕芯、床架和空床保持原高度。
	float quilt=bed_height+(tucked?2.8:0.);
	vec2 lip=start;
	if(tucked)lip.x=11.;
	if(cloth_hit(g,v,lip/to_art,span,deck-.45,quilt,2.8,q)){
		vec2 uv=clamp(q.xy*to_art,start,vec2(span.x,top_rows)-.01);
		if(tucked)uv.x=mix(start.x,span.x,(uv.x-lip.x)/(span.x-lip.x));
		// 用床尾原本的包边接到垂面，避免连续拉长最亮的一行。
		float run=q.y*to_art.y-start.y-.9+(quilt-q.z)*.95;
		float total=top_rows-start.y-.9+(quilt-deck+.45)*.95;
		uv.y=start.y+(top_rows-start.y+.9)*clamp(run/total,0.,1.);
		hit=Hit(uv,q.z,1.);
		return;
	}
	// 床架缩进包边以内。沿用原画底部的红边或木纹，透明角保持镂空。
	if(!slab(g,v,vec3(.6,.7,0.),vec3(span-vec2(.75,.55),deck),q,face))return;
	vec2 uv=clamp(q.xy*to_art,vec2(0.),vec2(span.x,top_rows)-.01);
	if(face==1)uv.y=mix(top_rows,along?29.99:14.99,1.-q.z/deck);
	if(face==2)uv.x=q.x<span.x*.5?.5:span.x-.5;
	hit=Hit(uv,q.z,1.);
}

// 同一排柜台只取一次交点。顶面读原画的木纹和陈列品，前沿与支脚读下半幅。
void counter_hit(vec2 g,vec2 v,sampler2D sheet,inout Hit hit){
	ivec2 dims=textureSize(sheet,0);
	float w=float(dims.x);
	float left_leg=texelFetch(sheet,ivec2(1,14),0).a<.5?2.:1.;
	bool wooden=shape==10;
	bool shelf=shape==11;
	float cut=shelf?4.:9.;
	float low=wooden?8.:0.;
	float high=shelf?18.:(wooden?14.5:13.);
	float rear=shelf?-13.:-15.;
	bool goods=wooden && dims.y>16;
	if(goods){
		// 物品按原像素取样，薄侧面取同一图案的边缘，台面承接紧贴物品的短阴影。
		for(int i=0;i<4;i++){
			float z=high+1.5-float(i)*.45;
			vec2 a=g+v*z;
			vec2 uv=vec2(a.x,16.+(a.y-rear)*16./(-1.-rear));
			if(a.x<0. || a.x>=w || uv.y<16. || uv.y>=32.)continue;
			if(texelFetch(sheet,ivec2(uv),0).a>.5){
				hit=Hit(uv,z,i==0?1.15:.68);
				return;
			}
		}
	}
	vec3 q;
	int face;
	if(slab(g,v,vec3(0.,rear,low),vec3(w-1.,-1.,high),q,face)){
		float u=clamp(q.x,0.,w-1.01);
		float row=min(cut-.001,(q.y-rear)*cut/(-rear-1.));
		float shade=1.16+.12*(q.y+1.)/(-rear-1.);
		if(goods && face==0){
			ivec2 uv=ivec2(vec2(max(0.,u-.65),16.+max(0.,(q.y-rear)*16./(-1.-rear)-.7)));
			shade*=1.-.36*texelFetch(sheet,uv,0).a;
		}
		if(face!=0){
			float t=(high-q.z)/(high-low);
			row=mix(wooden?8.45:cut,wooden?11.99:15.99,t);
			if(face==2)u=q.x<w*.5?2.:w-3.;
			shade=(face==1?.98:.71)-.21*t;
		}
		hit=Hit(vec2(u,row),q.z,shade);
		return;
	}
	if(!wooden)return;
	// 两端各一对木脚，前后脚都取自对应端头的 12..15 行，脚间透出木地板。
	for(int i=0;i<4;i++){
		float x=(i&1)==0?left_leg:w-5.;
		float y=i<2?-4.25:rear+.65;
		if(slab(g,v,vec3(x,y,0.),vec3(x+3.,y+3.,low),q,face) && q.z>hit.h){
			float u=clamp(q.x,x,x+2.99);
			float shade=(i<2?.88:.60)*(face==2?.74:1.)*(.71+.29*q.z/low);
			hit=Hit(vec2(u,15.99-3.99*q.z/low),q.z,shade);
		}
	}
}

// 折屏中片为正面，两边向室内折入。缝、顶沿和脚均从同一幅原画取样。
void fold_hit(vec2 g,vec2 v,float width,inout Hit hit){
	float wing=bank==14?7.:8.;
	float fold=on_dais?2.2:4.7;
	float mid=on_dais?1.2:-6.5;
	float height=on_dais?16.:13.;
	for(int i=0;i<3;i++){
		float left=i==0?0.:(i==1?wing:width-wing);
		float right=i==0?wing:(i==1?width-wing:width);
		float m=float(i-1)*fold/wing;
		float start=mid+(i==0?fold:0.);
		float div=v.y-m*v.x;
		float h=(start+m*(g.x-left)-g.y)/div;
		float u=g.x+v.x*h;
		float shade=i==1?1.02:(i==0?.79:1.13);
		if(h>height){
			h=height;
			vec2 cap=g+v*h;
			float gap=start+m*(cap.x-left)-cap.y;
			if(gap>1.55 || gap<0.)continue;
			if(cap.x>=left && cap.x<right && h>hit.h)hit=Hit(vec2(cap.x,0.),height,1.24);
		}else if(u>=left && u<right && h>=0. && h>hit.h){
			float y=1.-h/height;
			shade*=.83+.17*smoothstep(0.,3.,h);
			hit=Hit(vec2(u,y),h,shade);
		}
	}
}

// 单格扶手椅。椅背、座面和前沿在同一条视线上相接，侧边用原有扶手的颜色。
void chair_hit(vec2 g,vec2 v,inout Hit hit){
	float h=(-11.-g.y)/v.y;
	float x=g.x+v.x*h;
	if(h>=5. && h<=14. && x>=0. && x<16.)hit=Hit(vec2(x,(14.-h)*7./9.),h,1.);
	vec3 q;
	int face;
	if(slab(g,v,vec3(0.,-11.,0.),vec3(16.,-1.,5.),q,face) && q.z>hit.h){
		float y=face==0?7.+(q.y+11.)*.59:13.+(5.-q.z)*.59;
		hit=Hit(vec2(q.x,y),q.z,face==0?1.11:.81);
	}
	for(int i=0;i<2;i++){
		float u=float(i)*14.;
		if(slab(g,v,vec3(u,-11.,0.),vec3(u+2.,-1.,7.),q,face) && q.z>hit.h)
			hit=Hit(vec2(u+.8,face==0?7.:15.-q.z),q.z,face==0?1.08:.88);
	}
}
