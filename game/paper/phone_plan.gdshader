shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 城镇和第 7、8 图块库以外无需查询相邻格的岸线。
#define SINGLE_CELL_PLAN
#include "terrain_plan.gdshaderinc"
