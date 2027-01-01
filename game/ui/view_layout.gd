extends RefCounted
## 256×240 的 FC 画面在 720 高时占 768 宽。屏幕较宽时延展两侧，
## 较窄时只按 256 的完整宽度等比适配。菜单与战斗不改变地图的镜头。
const DESIGN := Vector2(1280., 720.)
const FC_WIDTH := 256. * 3.


static func fc_scale(view: Vector2) -> float:
	return minf(view.x / FC_WIDTH, view.y / DESIGN.y)


static func centered(view: Vector2, ratio: float) -> Vector2:
	return ((view - DESIGN * ratio) * .5).round()


static func bottom(view: Vector2, ratio: float) -> Vector2:
	return ((view - DESIGN * ratio) * Vector2(.5, 1.)).round()


static func span(view: Vector2) -> float:
	return clampf(view.x * DESIGN.y / maxf(1., view.y), FC_WIDTH, DESIGN.x)
