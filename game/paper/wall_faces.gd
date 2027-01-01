extends RefCounted
## 按墙脚从远到近提交原墙格的可见面。顶边、门洞、帐门使用和遮挡查询相同的格网。
## 图块编号存于 UV，顶点保留地图坐标，镜头移动只需更新投影参数。
var vertices := PackedVector2Array()
var faces := PackedVector2Array()
var triangles := PackedInt32Array()


func _add(a: Vector2, b: Vector2, cell: Color, face: int):
	var start := vertices.size()
	var lid := cell.r8
	var id := cell.a8 if face >= 2 else cell.g8
	var top := Vector2(lid * 256 + id, face * 2 + 1)
	var bottom := top if face == 0 else top - Vector2.DOWN
	vertices.append(a)
	vertices.append(Vector2(b.x, a.y) if face == 0 else b)
	vertices.append(b)
	vertices.append(Vector2(a.x, b.y) if face == 0 else a)
	faces.append(top)
	faces.append(top)
	faces.append(bottom)
	faces.append(bottom)
	triangles.append(start)
	triangles.append(start + 1)
	triangles.append(start + 2)
	triangles.append(start)
	triangles.append(start + 2)
	triangles.append(start + 3)


func build(plan: Image, stride: Vector2i, top: int, bottom: int) -> ArrayMesh:
	var step := Vector2.ONE / Vector2(stride)
	var cols := plan.get_width()
	for y in range(top * stride.y, bottom * stride.y):
		for x in cols:
			var cell := plan.get_pixel(x, y)
			if cell.r8 == 0:
				continue
			var a := Vector2(x, y) * step
			var b := a + step
			_add(a, b, cell, 0)
			if y + 1 == plan.get_height() or plan.get_pixel(x, y + 1).r8 == 0:
				_add(Vector2(a.x, b.y), b, cell, 1)
			if x == 0 or plan.get_pixel(x - 1, y).r8 == 0:
				_add(a, Vector2(a.x, b.y), cell, 2)
			if x + 1 == cols or plan.get_pixel(x + 1, y).r8 == 0:
				_add(Vector2(b.x, a.y), b, cell, 3)
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = faces
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
