// 用精灵本地顶点取向，左右翻转、切换行走帧时受光面仍朝向原来的灯。
uniform vec3 torch_light=vec3(0.);
varying vec2 torch_local;
vec3 lit_by_torch(vec3 color){
	if(torch_light.z<.001)return color;
	vec2 face=clamp(torch_local,vec2(-1.),vec2(1.));
	float amount=max(0.,.55*torch_light.z+.54*dot(face,torch_light.xy));
	// 只照亮有色像素，保留原黑色轮廓与衣服暗纹。
	float ink=smoothstep(.05,.25,max(color.r,max(color.g,color.b)));
	return color+ink*amount*(vec3(.32,.129,.022)*(1.-color)+color*vec3(.18,.005,-.17));
}
