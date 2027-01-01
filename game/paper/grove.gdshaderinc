// 林地的高度取自原图分区。木色只在 0C–0F、50、51，59–5B 为石兵八阵。
bool tree_base(int id){
	return (id>=12 && id<=15) || id==80 || id==81;
}
bool treetop(int id){
	return (id>=2 && id<=7) || id==10 || id==11 || (id>=16 && id<=21) ||
		(id>=24 && id<=27) || id==30 || id==31 || id==38 || id==39 || (id>=50 && id<=53);
}
const float CANOPY=1.21;
const float BOLE=.46;
struct Grove {
	vec2 point;
	vec2 uv;
	float z;
	int tile;
	float shade;
};

// 自树顶向脚下逐格求交。临树干的最后一行叶片向前折，根须落地。
// 纵向遮挡和着色使用完全相同的交点，不在侧转时叠印或拉长最后一行像素。
Grove grove_hit(vec2 ray,float denom,vec2 ground){
	vec2 path=vec2(-falloff*ray.x-angle,1.)/denom;
	float canopy_z=CANOPY*lift;
	vec2 start=ground+path*canopy_z;
	vec2 cell=floor(start);
	vec2 step_dir=sign(-path);
	vec2 stride=1./max(abs(path),vec2(.000001));
	vec2 next=(step(vec2(0.),-path)-fract(start))*step_dir*stride;
	if(abs(path.x)<.000001)next.x=canopy_z+1.;
	float enter=0.;
	bool side=false;
	for(int i=0;i<14;i++){
		float leave=min(min(next.x,next.y),canopy_z);
		int id=plan_cell((cell+.5)*16.).x;
		bool root=tree_base(id);
		if(root || treetop(id)){
			int below=plan_cell((cell+vec2(.5,1.5))*16.).x;
			float top=root?BOLE:CANOPY;
			float fall=root?BOLE:(tree_base(below)?CANOPY-BOLE:0.);
			float hit=lift*(top-fall*(ground.y-cell.y))/(1.+lift*fall*path.y);
			// 后一格仍是树冠或根须时，前排的透明缺口必须能看见林下草地。
			// 仅对缺少前排的截断林缘使用原图的正面，避免在树旁再立一堵树皮墙。
			bool flank=hit>canopy_z-enter+.0001;
			bool exposed=!root && !side && !tree_base(below) && !treetop(below);
			if(hit>=canopy_z-leave-.00001 && (!flank || exposed)){
				float z=min(canopy_z-enter,hit);
				vec2 at=cell+clamp(ground+path*z-cell,vec2(.00001),vec2(.99999));
				vec2 uv=at;
				if(flank){
					int parity=int(cell.x)&1;
					if(z>BOLE*lift){
						id=4+parity;
						uv.y=clamp((CANOPY-z/lift)/(CANOPY-BOLE),0.,.9999);
					}else{
						id=12+parity;
						uv.y=clamp(1.-z/(BOLE*lift),0.,.9999);
					}
				}
				if(layer(id,uv).x==8)return Grove(at,uv,max(z,.00001),id,flank?.84:1.);
			}
		}
		if(leave>=canopy_z)break;
		side=next.x<next.y;
		vec2 axis=side?vec2(1.,0.):vec2(0.,1.);
		cell+=axis*step_dir;
		next+=axis*stride;
		enter=leave;
	}
	return Grove(ground,ground,0.,-1,1.);
}
