// 仅对岩墙遮光率做线性采样。沿火源到地面片元的路径积累遮挡，岩壁边缘渐暗，墙后留少量反射光。
// origin、delta 均为世界格坐标。用固定世界坐标防止移动镜头时阴影跳动。
uniform sampler2D fire_walls : filter_linear, repeat_disable;
uniform int wall_fire_mask=0;
bool wall_lamp(int index){
	return (wall_fire_mask & (1<<index))!=0;
}
// 一对壁灯共用一束较窄的下射光，盆火向四周扩散。两种视角按同一世界坐标取样。
float fixture_light(vec2 d,int index,float flicker){
	bool wall=wall_lamp(index);
	float r2=dot(d,d);
	float spill=wall?mix(.46,1.,smoothstep(-.65,.3,d.y)):1.;
	float spread=wall?2.55:1.92;
	return (wall?.86:.95)*spill*exp2(-r2/(spread*flicker));
}
float fire_visibility(vec2 origin,vec2 delta) {
	vec2 unit=1./vec2(textureSize(fire_walls,0));
	float coverage=0.;
	for(int j=1;j<=6;j++){
		vec2 q=origin+delta*(float(j)/7.);
		coverage=max(coverage,textureLod(fire_walls,q*unit,0.).r);
	}
	float block=smoothstep(.12,.95,coverage);
	return 1.-block*mix(.24,.82,smoothstep(.25,5.,dot(delta,delta)));
}

// 原图支架的两只脚分别落在距中线约 6.5 像素处，暗部只贴住支点和两脚之间。
float brazier_contact(vec2 local) {
	vec2 support=(vec2(abs(local.x),local.y)-vec2(6.5/16.,.01))/vec2(.145,.068);
	vec2 under=local/vec2(.46,.104);
	return .48*exp(-dot(support,support))+.24*exp(-dot(under,under));
}
