int cliff_tile(int bank,int id){
	if(bank==11){
		return ((id>=212 && id<=215) || (id>=219 && id<=223) || id==240 || id==241)?id:0;
	}
	return ((id>=2 && id<=6) || (id>=9 && id<=15) || (id>=17 && id<=23) || id==214 || id==215)?id:0;
}
