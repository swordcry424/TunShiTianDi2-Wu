extends Node2D
## 六甲天书的雨。用战场时钟采样三层雨滴粒子，换页、暂停与窗口缩放均不重发。
## 按落点深度分层，近滴更快。只在实际撞到地表时溅起水珠。
const COUNT := [235, 174, 57]
const SPEED := [655., 978., 1470.]
const LANDS := [Vector2(119, 364), Vector2(293, 708), Vector2(554, 964)]
const WIDTH := [1., 1.45, 2.]
const INK := [Color("b4dcff43"), Color("c4e7ff59"), Color("e1f5ff47")]
const LIFE := .102
var drops: Array[PackedVector4Array] = []
var extent := 640.
var seconds := 0.
var _drawn_extent := -1.


func prepare():
	if not drops.is_empty():
		return
	# 不消耗战斗的随机数。每滴记录落点、深度、进入时刻和速度差。
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x722
	for layer in COUNT.size():
		var row := PackedVector4Array()
		for i in COUNT[layer]:
			var depth: Vector2 = LANDS[layer]
			row.append(
				Vector4(
					rng.randf(), rng.randf_range(depth.x, depth.y), rng.randf(), rng.randf_range(.8, 1.22)
				)
			)
		drops.append(row)


func advance(elapsed: float, strength: float):
	if strength <= 0.:
		hide()
		return
	prepare()
	modulate.a = smoothstep(.015, .92, strength)
	var same_frame := visible and elapsed == seconds and extent == _drawn_extent
	show()
	if same_frame:
		return
	seconds = elapsed
	queue_redraw()


func _draw():
	_drawn_extent = extent
	var span := extent * 2. + 256.
	for layer in drops.size():
		var tails := PackedVector2Array()
		var tips := PackedVector2Array()
		var spray := PackedVector2Array()
		var row := drops[layer]
		var count := 0
		tails.resize(row.size() * 2)
		tips.resize(row.size() * 2)
		var length_factor := .014 + .002 * layer
		for d: Vector4 in row:
			var speed: float = SPEED[layer] * d.w
			var fall := (d.y + 32.) / speed
			var cycle := fall + LIFE
			var age := seconds + d.z * cycle
			var turn := floorf(age / cycle)
			age -= turn * cycle
			if age > seconds or (age >= fall and (d.y >= 723. or d.w <= .94)):
				continue
			var x := 640. - extent - 176. + fposmod(d.x + turn * .618034, 1.) * span
			var wind := .215 + .045 * sin((seconds - age) * 3.) + .085 * (d.w - 1.)
			if age < fall:
				var dy := speed * (fall - age)
				var head := Vector2(x + wind * dy, d.y - dy)
				var trail := Vector2(wind, -1.) * speed * length_factor
				var middle := head + trail * .48
				tips[count] = head
				tips[count + 1] = middle
				tails[count] = middle
				tails[count + 1] = head + trail
				count += 2
			else:
				var t := (age - fall) / LIFE
				var reach := (3. + 1.6 * layer) * t
				var lift := (2.3 + layer) * 4. * t * (1. - t)
				for side in [-1., 1.]:
					var drop := Vector2(x - wind * reach + side * reach, d.y - lift)
					spray.append(drop)
					spray.append(drop + Vector2(side, -.45) * (1. - t) * (2.6 + layer))
		var color: Color = INK[layer]
		if count:
			tips.resize(count)
			tails.resize(count)
			draw_multiline(tips, color, WIDTH[layer], true)
			draw_multiline(tails, Color(color, color.a * .43), WIDTH[layer], true)
		if not spray.is_empty():
			draw_multiline(spray, Color(color, color.a * .77), WIDTH[layer], true)
