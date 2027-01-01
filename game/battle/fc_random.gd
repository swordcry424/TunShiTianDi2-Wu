extends RefCounted
## 每次判定仍从本局随机源取数，判定内部按日版的 $AC…$AF 和进位运算。
## 现场操作时间不同，不要求复现另一局的随机序列。


static func unpack(roll: int) -> Array:
	return [roll & 255, (roll >> 8) & 255, (roll >> 16) & 255, (roll >> 24) & 255]


# $FF93 跨四字节右移，逐字节独立加常数，返回最后一次加法的进位。
static func advance(r: Array) -> int:
	var incoming: int = ((r[0] ^ r[1]) & 2) << 6
	var carry := 0
	for i in 4:
		var v: int = r[i]
		var total: int = ((v >> 1) | incoming) + [5, 7, 11, 13][i]
		incoming = (v & 1) << 7
		r[i] = total & 255
		carry = total >> 8
	return carry


# $B79F、$B840、$B85B。半数拦截、智力差判定、暗杀追判共用同一次输入。
static func strategy(roll: int, half: bool) -> Vector3i:
	var r := unpack(roll)
	if half:
		# CMP 相等带入进位 1。随后的 SBC 按前一次相加的进位借位。
		var total: int = r[1] + r[2] + 1
		if (total - r[3] - int(total < 256)) & 128:
			return Vector3i(1, 0, 0)
	var carry := advance(r)
	return Vector3i(0, (r[1] + r[2] + carry) & 15, (r[0] + r[3] + 1) & 255)


# $A492，命中演出后的数值波动另取一次。
static func spell_variation(roll: int) -> int:
	return (roll + (roll >> 24)) & 15
