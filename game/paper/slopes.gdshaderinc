// R 由山林的原始逐像素遮罩或洞窟内台面距离生成。G 是水域覆盖率或石台原图块号。
// 只对地形进行线性采样，原始图块和动画始终按 FC 像素取样。
uniform bool world_slopes;
// 松树、矮丘和石堆在每行脚点处等比投影。靠近画面两侧时，树尖和树根仍用同一横坐标。
bool stands(int t,ivec3 part){
	// 52 是独立石堆；2E、2F、3E、3F 是平铺的沼泽纹理，沿用地面透视。
	return (part.x==7 && (part.z==6 || t==0x52))
		|| (part.x==8 && t!=0x2e && t!=0x2f && t!=0x3e && t!=0x3f);
}
bool world_upright(vec2 ray,float denom,inout vec2 p){
	// 一个原图块高 1 格。由贴地交点向前查到最高能覆盖该像素的一行，从近到远取第一个实像素。
	// 相机限制了最远处的 denom >= .15，最多覆盖 7 行。
	float reach=floor(p.y+1./denom);
	for(int i=0;i<7;i++){
		float base=reach-float(i);
		if(base<=p.y)break;
		vec2 uv=vec2(p.x-(falloff*ray.x+angle)*(base-p.y),base-(base-p.y)*denom);
		int id=scenery(uv*16.).x;
		ivec3 part=layer(id,uv);
		if(!stands(id,part))continue;
		// 林内图块上缘是满格的续接叶片。投影重叠时用原图 14 的树尖遮罩露出后排，避免平直横缝。
		if(part.x==8 && base-p.y>1. && fract(uv.y)<.5 && layer(0x14,uv).x!=8)continue;
		p=uv;
		return true;
	}
	return false;
}

float stone_tone(float z){
	float t=clamp(z/stone_rise,0.,1.);
	return mix(1.,mix(.92,1.08,smoothstep(0.,.92,t)),fx);
}

float stone_shadow(vec2 p){
	// 在坡脚下方投射短软影，影子沿实际坡线绕过转角。
	float contact=profile_at(p-vec2(.18,.22)*stone_rise).r;
	float broad=profile_at(p-vec2(.36,.42)*stone_rise).r;
	return .32*smoothstep(0.,.58,contact)+.16*smoothstep(.05,.90,broad);
}

// 正坡按坡长铺原图。多出的半格接原石面末行，梯子按原来每四像素一横档延续。
void stone_coords(inout int tile, inout vec2 uv, float height){
	bool front=tile==12 || tile==13 || tile==89 || tile==127;
	if(!front)return;
	float v=.75*fract(uv.y)+1.-height;
	if(tile!=127){
		v-=.75;
		if(v<0.)tile=6+(int(floor(uv.x))&1);
	}
	uv.y=floor(uv.y)+fract(v);
}
