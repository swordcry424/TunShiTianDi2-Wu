// 室内的投影和接触影独立于直射光。R 为柔影、G 为接触影，重合时限制最深处，
// 不读取时间、日照、灯数或法线。两种视角使用相同的衰减，地板原有颜色只会变暗。
uniform bool room_shadows=false;
#ifdef EXTERIOR_PASS
vec3 room_occlusion(vec2 mask){
	float soft=.46*mask.r;
	float contact=.56*mask.g;
	float depth=min(.70,soft+contact*(1.-soft));
	return vec3(1.)-vec3(.98,1.,.86)*depth;
}
#else
uniform int room_count=0;
uniform vec4 room_sources[9];

// xy 是地图格，z 为半径平方的倒数，w 为照度。光随场景而非镜头移动。
vec3 room_light(vec3 c,vec2 pos,float height){
	if(room_count==0)return c;
	float peak=max(c.r,max(c.g,c.b));
	if(peak<.045)return c;
	vec2 d0=pos-room_sources[0].xy;
	// 左上方来光斜掠地面，立面的受光带随高度后移。两侧回廊保留冷色环境光。
	float axis=d0.x-.68*d0.y+height*.52;
	float beam=exp(-.16*axis*axis)+.48*exp(-.36*(axis+4.5)*(axis+4.5));
	float key=0.;
	float pool=0.;
	for(int i=0;i<room_count;i++){
		vec4 source=room_sources[i];
		vec2 d=pos-source.xy;
		float energy=source.w*exp(-dot(d,d)*source.z);
		if(i==0)key=energy;
		else pool+=energy;
	}
	// 青石保留冷色反射，木色和织物分离暗纹，避免暖光将金饰冲成白色。
	float chroma=peak-min(c.r,min(c.g,c.b));
	float warm=smoothstep(.06,.32,c.r-c.b);
	float gold=warm*smoothstep(.44,.79,c.g);
	float blue=smoothstep(.04,.22,c.b-c.r);
	float value=dot(c,vec3(.23,.66,.11));
	float cloth=warm*(1.-smoothstep(.15,.34,c.g));
	vec3 body=mix(vec3(value),c,1.+.055*smoothstep(.035,.24,chroma)*(1.-gold-cloth));
	body+=vec3(-.014,.017,.028)*blue+vec3(.022,.008,-.014)*warm;
	body+=vec3(-.065,.002,.004)*cloth+vec3(.014,.022,-.02)*gold;
	float direct=clamp(beam*.64+key*1.72+pool*.48,0.,1.);
	vec3 shade=mix(vec3(.73,.79,.93),vec3(1.08,1.03,.95),direct);
	vec3 bounce=vec3(.009,.017,.033)*(1.-value);
	vec3 light=key*vec3(1.,.79,.46)+min(pool,.50)*vec3(1.,.56,.17);
	light+=vec3(1.,.78,.43)*(.27*beam+.074*clamp(height,0.,1.));
	// 主光在金线和暖色木材上反射，背光侧依然能读出纹理。
	vec3 lit=body*shade+bounce+light*(.11+body)*(1.-.94*body);
	lit=mix(lit,c,smoothstep(.72,1.,peak)*.55*direct);
	return mix(c,lit,smoothstep(.07,.32,peak));
}

vec3 room_occlusion(vec2 mask){
	float soft=(room_count>0?.39:.46)*mask.r;
	float contact=(room_count>0?.52:.56)*mask.g;
	float depth=min(room_count>0?.63:.70,soft+contact*(1.-soft));
	return vec3(1.)-vec3(.98,1.,.86)*depth;
}
#endif
