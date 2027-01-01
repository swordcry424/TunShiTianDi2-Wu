extends Sprite2D
## 原卡的攻击和命中分两段播放。身体由阵位材质绘制，本节点只显示受击图块。
const XuShu = preload("res://game/state/xu_shu.gd")
const STEP = 8
const BACK = 8
const IMPACT = 14
const RUSH_RECOIL_TICKS := 4
var info: Dictionary
var arrow: ImageTexture
var origin := Vector2i(-1, -1)
var mirrored := false
var stride := 0.
var recoil := 0
var pending_loss := 0
var pending_hit := false
var damage := 0
var ambush_hit := false
var missed := false
var number_progress := 0.
var index := -1
var active := false
var _last_swing: Array = []
var _last_tick := -1
var _impact_remaining := 0.
var _recoil_tick := 0
var _recoil_pose := 0


func prepare() -> void:
	hide()
	if texture:
		return
	info = preload("res://data/battle/attack.json").data.duplicate(true)
	var atlas: Image = preload("res://assets/characters/attack.png")
	texture = ImageTexture.create_from_image(extended_atlas(atlas))
	# 黄忠 $65 拉弓首帧，保留弓弦外的原箭尖和箭杆。避免发射时从显存读回整张图集。
	var head := source(70, 0) + Vector2i(10, 9)
	arrow = ImageTexture.create_from_image(atlas.get_region(Rect2i(head, Vector2i(7, 7))))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	region_enabled = true
	scale = Vector2(3, 3)


func extended_atlas(atlas: Image) -> Image:
	# 两处空位只放同一套诸葛亮帧的换色副本。保留 256、257 号命中特效。
	if info.poses.size() == XuShu.ID:
		info.poses.append(info.poses[XuShu.BASE])
	var poses := Rect2i(source(XuShu.BASE, 0), Vector2i(144, 32))
	var fallen := Rect2i(fallen_origin(XuShu.BASE), Vector2i(48, 32))
	var copy := atlas.duplicate() as Image
	copy.blit_rect(
		XuShu.recolor(atlas.get_region(poses)),
		Rect2i(Vector2i.ZERO, poses.size),
		source(XuShu.ATTACK_SLOT, 0)
	)
	copy.blit_rect(
		XuShu.recolor(atlas.get_region(fallen)), Rect2i(Vector2i.ZERO, fallen.size), fallen_origin(XuShu.ID)
	)
	return copy


func source(slot: int, frame: int) -> Vector2i:
	return Vector2i((slot % 8) * 144 + frame * 48, (slot / 8) * 32)


func fallen_origin(id: int) -> Vector2i:
	# 倒地帧和出招帧共用 48×32 的画格与脚点。每行 24 名武将。
	return Vector2i((id % 24) * 48, (int(info.fallen_row) + id / 24) * 32)


func actor_frame(id: int, frame: int) -> Vector2i:
	return source(XuShu.ATTACK_SLOT if id == XuShu.ID else id, frame)


# 曹仁等六个反向图的第二帧有两块刀身错位。朝右统一镜像完整原帧。
func _attack_pose(b, id: int, frame: int, tick: int):
	var unit: Dictionary = b.actor
	var state: Dictionary = b.playback.feedback.shown(unit, unit.side * 5 + unit.slot, tick, b.playback.change_at)
	var right: bool = (unit.side == 0) != (state.has(37) or state.has(38))
	mirrored = right
	origin = actor_frame(id, frame)


func cycle(id: int) -> int:
	# 原卡首帧 8 tick，之后每帧 9 tick。空编号没有兵器图块。
	return maxi(2, info.poses[id]) * 9 - 1 + IMPACT


func ticks(b) -> int:
	return STEP + cycle(b.actor.id) * b.strikes.size() + BACK


func hit_frame(critical: bool, age: int, left: bool):
	flip_h = left
	region_rect = Rect2(source(257 if critical else 256, (age + 1) / 5), Vector2(48, 32))
	show()


# $A9BE 按出手方 $7A 取位移增量。八卦反击和策返换受击者，不换方向表。
func _recoil_at(side: int, age: int) -> int:
	var path: Array = info.recoil[side]
	if age < 0 or age >= path.size():
		return 0
	var x := 0
	for i in age + 1:
		x += int(path[i])
	return x


# 总攻的演出帧会跳过整段受击。从每击首次显示命中起，按实际用时抖动 4/60 秒。
# 低帧率只在绘出下一帧时换一次方向，避免 30 帧时始终取到同一侧。
func _rush_recoil(side: int, remaining: float, first: bool) -> int:
	if first:
		_impact_remaining = remaining
		_recoil_tick = 0
		_recoil_pose = 0
	var tick := floori((_impact_remaining - remaining) * 60. + .00001)
	if tick >= RUSH_RECOIL_TICKS:
		return 0
	if tick > _recoil_tick:
		_recoil_tick = tick
		_recoil_pose += 1
	return _recoil_at(side, _recoil_pose)


# $A946–$A9BE 先显示挥击，再播命中图块，最后结算兵力。
# 攻击动画和兵力写回之间仍用原来的兵数，第二击也有自己的位置和时钟。
func recorded(b, now: int, rush: bool, remaining: float):
	var id: int = b.actor.id
	for j in b.playback.swings.size():
		var event: Array = b.playback.swings[j]
		var hit: Vector2i = b.strikes[j]
		if now < event[2]:
			pending_loss += hit.y
			pending_hit = pending_hit or hit.x != 0x3d
		elif now < event[4]:
			pending_loss += b.strike_details[j].y
		if now >= event[0]:
			index = j
	if index < 0:
		return
	var event: Array = b.playback.swings[index]
	var age: int = now - event[1]
	var hit: Vector2i = b.strikes[index]
	var local: int = now - event[0]
	var count: int = info.poses[id]
	# 快速总攻或低帧率时，两次绘制之间可能已跨过整段挥击或命中。
	# 只在跨过的这一帧补取原图，不重播音效。连击各有独立的 event。
	var previous := _last_tick if is_same(_last_swing, event) else -1
	_last_swing = event
	_last_tick = now
	var show_pose := local < count * 9 - 1
	if rush:
		show_pose = age < 0 or previous < event[0] + (count - 1) * 9 - 1
	if event[3] > 0 and count > 0 and show_pose:
		_attack_pose(b, id, mini(count - 1, (local + 1) / 9), now)
	if hit.x == 0x3d:
		# 逐击在落点显示，快速总攻跨过落点时仍保留一帧。
		missed = age >= 0 and (now < event[2] + 20 or (rush and previous < event[1]))
		number_progress = clampf(float(age) / (event[2] + 19 - event[1]), 0., 1.)
		return
	# 总攻从命中开始显示伤害，兵力仍在原有写回点变动。普攻保持原时序。
	var number_at: int = event[1] if rush else event[2]
	var ambush: int = event[4]
	var extra: int = b.strike_details[index].y
	if ambush >= 0 and now >= ambush:
		if now < ambush + 20 or (rush and previous < ambush):
			ambush_hit = true
			damage = extra
			number_progress = minf(1., (now - ambush) / 19.)
	elif now >= number_at and (now < event[2] + 20 or (rush and previous < number_at)):
		damage = hit.y - extra
		# 总攻将命中、扣兵之间的等待压短。弹起和回落分别跟随两段，第二击独立计时。
		if rush:
			var rise := clampf(age / 14., 0., 1.)
			var drop := clampf((now - event[2]) / 19., 0., 1.)
			number_progress = .4 * rise + .6 * drop
		else:
			number_progress = (now - number_at) / 19.
	if age >= 0 and age < IMPACT:
		hit_frame(b.is_critical(hit.x), age, b.victim.side == 1)
	elif rush and age >= IMPACT and previous < event[1]:
		hit_frame(b.is_critical(hit.x), IMPACT / 2, b.victim.side == 1)
	if rush and age >= 0:
		recoil = _rush_recoil(b.actor.side, remaining, previous < event[1])
	else:
		recoil = _recoil_at(b.actor.side, age - 17)


func sample(b, playing: bool, t: float, at_tick := -1, rush := false, remaining := 0.):
	hide()
	origin = Vector2i(-1, -1)
	index = -1
	pending_loss = 0
	pending_hit = false
	damage = 0
	ambush_hit = false
	missed = false
	number_progress = 0.
	recoil = 0
	active = playing and not b.strikes.is_empty()
	if not active:
		if playing and b.playback.spell_impact >= 0:
			recoil = _recoil_at(b.actor.side, at_tick - b.playback.spell_impact)
		return
	if not b.playback.swings.is_empty() and at_tick >= 0:
		stride = b.playback.item_stride(at_tick)
		recorded(b, at_tick, rush, remaining)
		return
	var id: int = b.actor.id
	var total := ticks(b)
	var now := clampi(int(t * total), 0, total - 1)
	stride = minf(1., minf(now / float(STEP), (total - now) / float(BACK)))
	var length := cycle(id)
	index = clampi((now - STEP) / length, 0, b.strikes.size() - 1)
	var local := now - STEP - index * length
	var age := local - (length - IMPACT)
	var count: int = info.poses[id]
	if local >= 0 and count > 0 and age < 6:
		_attack_pose(b, id, mini(count - 1, (local + 1) / 9), at_tick)
	for j in b.strikes.size():
		if j > index or (j == index and age < 0):
			pending_loss += b.strikes[j].y
			if b.strikes[j].x != 0x3d:
				pending_hit = true
	if age < 0:
		return
	var hit: Vector2i = b.strikes[index]
	if hit.x == 0x3d:
		missed = true
		number_progress = clampf(float(age) / (IMPACT - 1), 0., 1.)
		return
	damage = hit.y
	number_progress = clampf(float(age) / (IMPACT - 1), 0., 1.)
	if age < IMPACT:
		hit_frame(b.is_critical(hit.x), age, b.victim.side == 1)
		recoil = _recoil_at(b.actor.side, age)
