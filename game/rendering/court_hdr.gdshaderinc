uniform bool room_rgb=false;
// 真彩室内和原色大殿的两种视角共用。仅从原画的亮部取光，半径随 FC 像素倍率缩放。
vec3 court_highlights(vec2 uv,float lod) {
	vec3 v=linear_color(textureLod(screen,uv,lod).rgb);
	float energy=dot(v,vec3(.28,.66,.06));
	return v*smoothstep(.36,.83,energy);
}

vec3 court_hdr(vec3 base,vec2 uv,float scale) {
	// 室外的纯黑和人物黑色描边不接收扩散。
	float value=max(base.r,max(base.g,base.b));
	if(value<.025)return base;
	float lod=max(0.,log2(max(1.,scale)));
	vec3 halo=.21*court_highlights(uv,lod+1.)+.12*court_highlights(uv,lod+2.7);
	vec3 c=linear_color(base);
	float luma=dot(c,vec3(.2126,.7152,.0722));
	// 暖色金饰保留反光，浅灰砖石减少扩散。
	float warm=smoothstep(.05,.28,base.r-base.b);
	vec3 exposed=c*mix(.82,1.+.19*warm,smoothstep(.035,.63,luma));
	if(room_rgb){
		// 中灰提亮，压缩留给白砖与金线。微弱的邻近反射只取实景颜色。
		vec3 nearby=linear_color(textureLod(screen,uv,lod+2.1).rgb);
		exposed=c*(1.+.17*(1.-smoothstep(.09,.63,luma))*(1.-smoothstep(.70,.98,value)));
		exposed+=nearby*.048*smoothstep(.09,.40,value)*(1.-luma);
	}
	exposed+=halo*vec3(1.,.85,.62)*smoothstep(.06,.47,value)*mix(.47,1.,warm);
	// 用峰值压缩高光，三个通道同倍率，保留金线、浅黄与白色之间的色差。
	float peak=max(exposed.r,max(exposed.g,exposed.b));
	if(peak>.76)exposed*=(.76+.24*(1.-exp(-4.16667*(peak-.76))))/peak;
	return to_display(exposed);
}
