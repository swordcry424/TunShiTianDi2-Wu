extends RefCounted
## 黑幕跟随演出自己的时钟。按渲染时刻采样，换图、音效和输入仍由逻辑帧触发。


static func rise(time: float, start: float, finish: float) -> float:
	if time <= start:
		return 0.
	if time >= finish:
		return 1.
	return Tween.interpolate_value(0., 1., time - start, finish - start, Tween.TRANS_SINE, Tween.EASE_IN_OUT)


static func blackout(time: float, start: float, dark: float, reveal: float, clear: float) -> float:
	if time < dark:
		return rise(time, start, dark)
	return 1. - rise(time, reveal, clear)


# 原卡两段各四次写调色板。首次写入的前一帧是起点，末次写入时到达目标。
static func palette(time: float, keys: Array) -> float:
	return blackout(time, keys[0] - 1., keys[3], keys[4] - 1., keys[7])


static func cover(rect: ColorRect, alpha: float) -> void:
	rect.color = Color(0., 0., 0., alpha)
	rect.visible = alpha > 0.
