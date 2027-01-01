bool is_bridge(int t){
	return (kind==0 && (t==64 || t==65)) || (city && (t==96 || t==97 || t==104 || t==105)) || (bank_id==8 && (t==138 || t==201))
		|| (bank_id==15 && (t==29 || t==30)) || (bank_id==17 && (t==62 || t==63));
}
// 村落、港口和邪马台共用 66 土岸与 6F、7B 两个转角，其他图集的同号图块不参与。
bool dirt_bank(){return bank_id==7 || bank_id==8 || bank_id==15;}
// 只给原版的独立转角图块开口。按行从外缘扫到第一个实色像素，内侧深色纹理保留。
// 只裁相应的 8×8 象限。水与地、岸壁和水面反光都查询同一条轮廓。
bool bank_corner(int id){
	if(city)return id==0x59 || id==0x5b || id==0x94;
	if(kind==5)return id==46 || id==47;
	if(kind==4 && bank_id==16)return id>=60 && id<=63;
	return dirt_bank() && (id==0x6f || id==0x7b);
}
bool bank_left(int id){
	return id==0x59 || id==46 || id==60 || id==62 || id==111;
}
// FC 近岸水纹在同一格中预画了半格或四分之一格黑影。倾斜视图的岸脚已单独投影，
// 水层改取本图集、同一动画帧的净水。保留原始地形索引计算边界、桥梁和通行。
int clear_water(int id){
	if(bank_corner(id)){
		if(city)return 0x54;
		if(kind==5)return 0x60;
		return dirt_bank()?0x63:0x30;
	}
	if(kind==5){
		if(id>=96 && id<=101)return 96;
		if(id==22 || id==23 || id==28 || id==29 || id==54 || id==82)return 9;
	}
	if(kind==4 && (bank_id==16 || bank_id==9)){
		if(id>=48 && id<=53)return 48;
		if(id>=176 && id<=182)return 176;
	}
	if(bank_id==15 && (id==100 || id==101 || id==128 || id==129 || id==151))return 99;
	return id;
}
bool cave_bank(){return kind==4 && bank_id==16;}
bool natural_bank(){return kind==5 || cave_bank() || dirt_bank() || (kind==4 && bank_id==9);}

