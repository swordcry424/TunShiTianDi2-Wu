// 仅在有多层高度图的洞窟使用。7E 为平台后沿，其余为台沿立面和转角。
bool terrace_face(int id){
	return id==0x7e || id==0x0c || id==0x0d || id==0x59 || (id>=0x90 && id<=0x9b);
}
