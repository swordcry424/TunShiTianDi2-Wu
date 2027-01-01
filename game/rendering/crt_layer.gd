extends CanvasLayer
## 开场和主场景共用这层。临时隐藏画面时保留所选效果。

enum Mode { OFF, CLASSIC, MONITOR, TV }
const LABELS := ["关闭", "经典扫描线", "平面彩监", "曲面彩电"]
const PHOSPHOR := preload("crt_phosphor.gdshader")

var mode: int = Mode.OFF
var _phosphor: ShaderMaterial
@onready var _screen: ColorRect = $Filter
@onready var _classic: Material = _screen.material


func load_preferences(cfg: ConfigFile) -> void:
	# 旧版只存了开关。原来开启的玩家继续使用同一套扫描线。
	var old = cfg.get_value("ui", "crt", false)
	var fallback := Mode.CLASSIC if old is bool and old else Mode.OFF
	var saved = cfg.get_value("ui", "crt_mode", fallback)
	select(saved if saved is int and saved >= 0 and saved < LABELS.size() else fallback)


func cycle(direction: int) -> void:
	select(wrapi(mode + direction, 0, LABELS.size()))


func select(value: int) -> void:
	mode = value
	visible = mode != Mode.OFF
	if not visible:
		return
	if mode == Mode.CLASSIC:
		_screen.material = _classic
		return

	# 每个场景只在首次启用荧光时分配一个材质，切换平面和曲面复用它。
	if _phosphor == null:
		_phosphor = ShaderMaterial.new()
		_phosphor.shader = PHOSPHOR
	_phosphor.set_shader_parameter("tube", 1.0 if mode == Mode.TV else 0.0)
	_screen.material = _phosphor
