// 地面和火焰共用崖顶范围与射线相交规则。
#include "cliff_tiles.gdshaderinc"
uniform float cliff_rise;
int cap(ivec2 cell){
	int id=plan_cell((vec2(cell)+.5)*16.).x;
	return cliff_tile(bank_id,id);
}
#include "trace_solid.gdshaderinc"

