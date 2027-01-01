extends RefCounted
## FC 汉化卡的「快」档在 $9034 写入 0，$DD99 每帧印半个汉字。
## 一秒 60 帧，完成一个汉字用两帧。换行只占原文下标，不消耗出字时间。
const FRAMES_PER_CHAR := 2
const RATE := 60. / FRAMES_PER_CHAR


static func prefix(text: String, letters: float, kept := 0) -> int:
	var remaining := maxi(0, floori(letters + .000001))
	var i := kept
	while i < text.length():
		if text[i] != "\n" and text[i] != "　":
			if not remaining:
				break
			remaining -= 1
		i += 1
	return i


static func at_frame(text: String, frames: float, kept := 0) -> int:
	return prefix(text, frames / FRAMES_PER_CHAR, kept)


# 自动切换的短战报仍按实秒逐字显示。换页前只剩一个字的时间时补齐，
# 避免快速战斗、总攻下漏掉结尾，也不延长动作。-1 表示绘制全文。
static func timed(text: String, elapsed: float, remaining: float, kept := 0) -> int:
	if remaining <= 1. / RATE + .000001:
		return -1
	var count := prefix(text, elapsed * RATE, kept)
	return count if count < text.length() else -1


# 沿用普通对白每三字一声。跳过、补全、换行和末字不额外发声。
static func type_sound(sfx, text: String, before: int, count: int):
	if count <= before or count >= text.length():
		return
	var printed := 0
	for i in count:
		if text[i] == "\n" or text[i] == "　":
			continue
		printed += 1
		if i >= before and printed % 3 == 0:
			sfx.play(0x29)
			return
