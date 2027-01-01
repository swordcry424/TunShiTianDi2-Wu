// 上半张为同库横栅，下半张为本格纵栅。每格的两根木桩沿纵深排布。
uniform float post_x;
void fence_hit(vec2 g,vec2 v,inout Hit hit){
	bool village=bank==7;
	float width=village?4.:5.;
	float start=village?2.:0.;
	vec3 q;
	int face;
	for(int i=0;i<2;i++){
		float y=float(i)*8.-16.;
		if(!slab(g,v,vec3(post_x,y,0.),vec3(post_x+width,y+width,16.),q,face))continue;
		if(q.z<=hit.h)continue;
		float x=clamp(q.x-post_x,0.,width-.001);
		float depth=clamp(q.y-y,0.,width-.001);
		// 俯视桩头保留原格中两段各自的纹理，侧面与正面使用同一根立柱。
		vec2 cap=vec2(post_x+x,16.+float(i)*8.+depth);
		vec2 front=vec2(start+float(i)*8.+(face==1?x:depth),16.-q.z);
		hit=Hit(face==0?cap:front,q.z,face==0?1.13:(face==1?.91:.70));
	}
	// 关寨横木紧贴原图第 4..6 和 10..12 行，村篱只有第 8..10 行的一根。
	for(int i=0;i<2;i++){
		if(village && i>0)break;
		float high=village?8.:12.-6.*float(i);
		if(!slab(g,v,vec3(post_x+1.,-16.,high-3.),vec3(post_x+3.,0.,high),q,face))continue;
		if(q.z<=hit.h)continue;
		float u=mod(q.y+16.+start,16.);
		float row=clamp(16.-q.z,16.-high,18.999-high);
		hit=Hit(vec2(u,row),q.z,face==0?1.02:.68);
	}
}
