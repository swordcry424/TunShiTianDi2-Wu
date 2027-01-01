shader_type canvas_item;
render_mode unshaded;
// 大殿的屏风只使用原有折屏分支，不编译其它家具的求交程序。
#define ONLY_FOLDING_SCREEN
#include "solid_hit.gdshaderinc"
