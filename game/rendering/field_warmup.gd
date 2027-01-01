extends SubViewport
## 每帧最多提交一种材质。手机只准备首屏真正需要的程序，避免在对话中编译城镇和战场。
## 只在独立的小视口绘制，不接入玩家视口，不推进剧情和声音。

const CLOUD_NOISE := preload("cloud_noise.tres")
const BATTLE := preload("res://game/battle/canvas_battlefield.gdshader")
const WEATHER := preload("drift.gdshader")
const FIELD_AIR := preload("field_drift.gdshader")
const MobileSurface = preload("mobile_surface.gd")
const WORLD_PROGRAMS := [MobileSurface.OUTDOOR, MobileSurface.WORLD, MobileSurface.OPEN_PROPS]
const SHADOWS := [
	preload("shadow_mask.gdshader"), preload("shadow_blur.gdshader"), preload("shadow_scroll.gdshader")
]
const BATTLE_START := [
	BATTLE,
	preload("res://game/battle/battle_unit.gdshader"),
	preload("res://game/battle/battle_contact.gdshader"),
]

var _remaining: Array = []
var _started := false
var _world_index := 0
var ui


func _ready():
	size = Vector2i(4, 4)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)


func follow(front) -> void:
	ui = front
	set_process(true)


# 飘叶和尘光用实例化绘制。普通矩形不会建立同一套着色程序。
func _air_sample() -> MultiMeshInstance2D:
	var sample := MultiMeshInstance2D.new()
	var mesh := MultiMesh.new()
	mesh.mesh = QuadMesh.new()
	mesh.instance_count = 1
	mesh.set_instance_transform_2d(0, Transform2D.IDENTITY)
	sample.multimesh = mesh
	return sample


func _submit(shader: Shader):
	var material := ShaderMaterial.new()
	material.shader = shader
	if shader == BATTLE:
		material.set_shader_parameter("span", Vector2(1280. / 3., 240.))
		material.set_shader_parameter("horizon", 35.)
	var cell: CanvasItem
	if shader == WEATHER or shader == FIELD_AIR:
		material.set_shader_parameter("extent", Vector2(size))
		material.set_shader_parameter("period", Vector2(size))
		material.set_shader_parameter("squash", 1.)
		cell = _air_sample()
	else:
		var rect := ColorRect.new()
		rect.size = Vector2(size)
		cell = rect
	cell.material = material
	add_child(cell)
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _plan(tilted: bool, loading: bool) -> void:
	var phone := MobileSurface.enabled()
	if phone:
		# 透视下，大殿和大地图共用地形计划、人物和后处理。普通地面和城门并不参与大殿绘制。
		if tilted:
			(
				_remaining
				. append_array(
					[
						MobileSurface.SIMPLE_PLAN,
						preload("res://game/paper/pieces.gdshader"),
						MobileSurface.FINISH,
					]
				)
			)
			if not loading:
				(
					_remaining
					. append_array(
						[
							MobileSurface.SCREEN,
							preload("res://game/paper/room_ground.gdshader"),
							preload("res://game/paper/room_pieces.gdshader"),
							preload("res://game/paper/phone_walls.gdshader"),
							preload("res://game/paper/throne.gdshader"),
						]
					)
				)
		else:
			_remaining.append_array(
				[preload("sprite_light.gdshader"), MobileSurface.FLAT, preload("depth.gdshader")]
			)
			_remaining.append_array(SHADOWS)
		return
	_remaining.append(preload("sprite_light.gdshader"))
	if tilted:
		# 大殿、徐州城、城外依次出现。正俯视没有立面和地形求交。
		_remaining.append(preload("res://game/paper/room_ground.gdshader"))
		_remaining.append(preload("res://game/paper/throne.gdshader"))
		_remaining.append(preload("res://game/paper/room_pieces.gdshader"))
		_remaining.append(preload("res://game/paper/walls.gdshader"))
		_remaining.append(preload("res://game/paper/terrain_plan.gdshader"))
		_remaining.append(preload("res://game/paper/ground.gdshader"))
		_remaining.append(preload("res://game/paper/pieces.gdshader"))
		_remaining.append(preload("res://game/paper/solids.gdshader"))
	else:
		_remaining.append(MobileSurface.FLAT if MobileSurface.split_flat() else preload("land.gdshader"))
		_remaining.append(preload("depth.gdshader"))
	_remaining.append(preload("res://game/paper/finish.gdshader"))
	_remaining.append_array(SHADOWS)
	_remaining.append(FIELD_AIR)
	_remaining.append_array(BATTLE_START)
	_remaining.append(WEATHER)
	if loading:
		_remaining.append(preload("res://game/paper/fleet.gdshader"))
		_remaining.append(preload("res://game/paper/wildfire.gdshader"))
		_remaining.append(preload("res://game/battle/battle_fire.gdshader"))
		_remaining.append(preload("res://game/battle/battle_tactics.gdshader"))


# 读档菜单指向大地图时，逐帧建立材质参数表。不把三次首次绑定挤在确认读档那一帧，
# 也不向主视口提交绘制。城内存档或新开游戏不做这一步。
func prepare_record(field) -> void:
	if not field or _world_index >= WORLD_PROGRAMS.size():
		return
	var slot: int = field.saved_slot - 1
	if slot < 0 or slot >= field.slots.size() or field.slots[slot].is_empty():
		return
	if field.slots[slot].at[0] not in ["00", "01"]:
		return
	var probe := ShaderMaterial.new()
	probe.shader = WORLD_PROGRAMS[_world_index]
	probe.get_rid()
	_world_index += 1


func prepare_start(tilted: bool, intro: bool, loading: bool, playing: bool) -> void:
	if _started and _remaining.is_empty():
		return
	if MobileSurface.enabled():
		if not loading and (intro or playing):
			prepare_next(tilted, false)
	elif loading or playing:
		prepare_next(tilted, loading)


func prepare_next(tilted: bool, loading: bool) -> void:
	if not _started:
		_started = true
		_plan(tilted, loading)
	for cell in get_children():
		cell.queue_free()
	if not _remaining.is_empty():
		_submit(_remaining.pop_front())


func _process(_dt: float) -> void:
	if ui.host.grid or (_started and _remaining.is_empty()):
		queue_free()
		return
	var loading: bool = (
		ui.mode == ui.Mode.COMMAND
		and ui.field.home_load
		and not ui.field.pages.is_empty()
		and ui.field.pages[0].title == "读取记录"
	)
	prepare_start(ui.host.tilted, false, loading, ui.mode == ui.Mode.PROLOGUE)
