// 山道图集的 20 是天色，40–53、58–5B 是在同一底色上的白云。
// 中间的 54–57 另属道路、山石、洞口。保留原格号和原像素，不按碰撞属性抬高云。
bool mountain_sky(int map_kind,int id){
	return map_kind==12 && (id==0x20 || (id>=0x40 && id<=0x53) || (id>=0x58 && id<=0x5b));
}

// 只按原图的两色分界调光。远景不接收地面上的投影、水波或土石明暗。
vec3 sky_light(vec3 source,float screen_y,float dusk){
	float haze=smoothstep(0.,.85,screen_y);
	vec3 blue=mix(vec3(.31,.62,.88),vec3(.76,.9,.97),haze);
	vec3 white=mix(vec3(.96,.985,1.),vec3(1.,.98,.91),haze);
	return mix(blue,white,step(.90,source.r))*mix(vec3(1.),vec3(.61,.57,.72),dusk);
}
