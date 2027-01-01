extends RefCounted
## 独立扩展号。原卡 0xD6 是朱光，攻击图集第 256 格则是命中特效。
const ID := 256
const BASE := 8
const ATTACK_SLOT := 270
const FACE := preload("res://assets/characters/portraits/xu_shu.png")
# 只换诸葛亮袍、巾的蓝色阶，保留扇、肤色、线条和每个像素的透明度。
const ROBE := {
	0x103474: 0x2e463d,
	0x1469c2: 0x287054,
	0x1b6cc4: 0x32805e,
	0x3aa8f1: 0x6ab280,
	0x3cabf7: 0x78bb89,
	0x6bcdff: 0xb7dfa0,
	0x85d8fb: 0xcfeab3,
	0xa2d6e9: 0xbdd8ad,
	0xa9ddf0: 0xd6e5bd
}


static func officer(template: Dictionary) -> Dictionary:
	# 武、智、速按一代徐庶。兵力成长和计策系沿用二代剑系军师。
	return template.merged({"name": "徐庶", "strength": 73, "iq": 220, "speed": 171, "image": "xu_shu"}, true)


static func recolor(img: Image) -> Image:
	for y in img.get_height():
		for x in img.get_width():
			var color := img.get_pixel(x, y)
			var key := color.to_rgba32() >> 8
			if ROBE.has(key):
				img.set_pixel(x, y, Color.hex((ROBE[key] << 8) | color.a8))
	return img
