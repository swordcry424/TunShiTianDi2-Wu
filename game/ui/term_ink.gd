extends RefCounted
## 对白、调查提示和战报共用的词名与配色。只索引实际可显示的道具和计策。
const Chinese = preload("res://game/ui/chinese.gd")
const MarkedText = preload("res://game/ui/marked_text.gd")
const SUPPLY := Color("86edaa")
const GEAR := Color("87bcff")
const KEY_ITEM := Color("ffda57")
const TACTIC := Color("60e9ec")
const DAMAGE := Color("ffa363")
const CONTROL := Color("dba1ff")
const AFFLICTION := Color("ff8396")
const QUOTES := {"「": "」", "『": "』", "《": "》", "“": "”"}
const ITEM_ACTIONS := [
	"得到",
	"得到了",
	"找到",
	"找到了",
	"获得",
	"获得了",
	"收下",
	"收下了",
	"接过了",
	"使用",
	"使用了",
	"交出",
	"交给",
	"带着",
	"取出",
	"装备",
	"装备了",
	"卸下",
	"购得",
	"再买",
	"出售",
	"转交",
	"舍弃了",
	"出示",
	"放入辎重",
	"买了",
	"买入",
	"卖出",
	"放弃了"
]
var _hans := Chinese.new()
var _hant := Chinese.new()
var _canonical := {}
var _words := {}
var _colors := {}
var _items := {}


static func item_color(army, k: int) -> Color:
	if army.slot(k) >= 0:
		return GEAR
	# 锦囊、秘法书和六甲天书由武将随身携带，仍属于剧情道具。
	if army.important(k) or k in army.Items.STORY_ITEMS:
		return KEY_ITEM
	return SUPPLY


static func spell_color(k: int) -> Color:
	if (k >= 1 and k <= 15) or k in [35, 47]:
		return DAMAGE
	if k in [36, 37, 38, 39, 41, 42, 44]:
		return CONTROL
	return TACTIC


func setup(army):
	_hant.select(Chinese.TRADITIONAL)
	_canonical.clear()
	_words.clear()
	_colors.clear()
	_items.clear()
	# 0 是空位，1 到 7 是数额不同的金钱。
	for k in range(8, army.db.items.size()) + [army.IMPERIAL_SEAL, army.TWIN_SWORDS] + army.EnemyGear.ITEMS.keys():
		var key := _hans.display(army.item(k).name)
		var ink := item_color(army, k)
		_items[k] = [key, ink]
		_register(army.item(k).name, ink)
	for k in range(1, army.db.spells.size()):
		_register(army.spell(k).name, spell_color(k))
	# 剧情计策不占军师的可选指令栏。
	_register("落雷计", DAMAGE)
	_register("火计", DAMAGE)
	_register("连环计", CONTROL)
	_register("陷阱计", DAMAGE)
	# 对白常写成“一百万支箭”，不能让数量的“一”留在括号外或上一行。
	_register("一百万支箭", KEY_ITEM)
	# 军令单独保存在东征进度里，不占背包格。
	_register("夹石军令", KEY_ITEM)
	for candidates in _words.values():
		candidates.sort_custom(func(a, b): return a.length() > b.length())


func _register(value: String, color: Color):
	var key := _hans.display(value)
	if key.is_empty() or _colors.has(key):
		return
	_colors[key] = color
	# 游戏字库的简体规则只校正少量异体字，不能用来反向转换繁体整句。
	for form: String in [key, _hant.display(value), value]:
		if _canonical.has(form):
			continue
		_canonical[form] = key
		if not _words.has(form[0]):
			_words[form[0]] = []
		_words[form[0]].append(form)


# 已知编号时以数据库为准。纯台词中的单字只在明确指物时才标记。
func _context_color(key: String, before: String, after: String, item_id: int) -> Color:
	if item_id and _items.has(item_id) and _items[item_id][0] == key:
		return _items[item_id][1]
	var color: Color = _colors[key]
	if key.ends_with("计") and (before.ends_with("中了") or before.ends_with("身中")):
		return AFFLICTION
	if before.is_empty() and after.is_empty():
		return color
	match key:
		"信", "酒", "茶", "白马":
			if key == "白马" and (after.begins_with("坡") or after.begins_with("之")):
				return Color.TRANSPARENT
			if key == "信" and after.left(1) in ["任", "心", "使", "息", "义", "義", "物", "号", "號", "奉"]:
				return Color.TRANSPARENT
			if key == "酒" and after.left(1) in ["店", "馆", "館", "宴", "楼", "樓", "席", "鬼", "壶", "壺"]:
				return Color.TRANSPARENT
			if key == "茶" and after.left(1) in ["商", "叶", "葉", "楼", "樓", "馆", "館"]:
				return Color.TRANSPARENT
			for action in ITEM_ACTIONS:
				if before.ends_with(action) or before.ends_with(_hant.display(action)):
					return color
			if key == "信":
				var ending := after.is_empty() or after[0] in "，。！？、"
				if before.ends_with("封") or (before.ends_with("的") and ending):
					return color
			if key == "酒" and before.right(1) in ["壶", "壺"]:
				return color
			if key == "茶" and (before.ends_with("好") or after.left(4) in ["还没拿来", "還沒拿來"]):
				return color
			return Color.TRANSPARENT
		"养由弓":
			if (
				"黄忠" in before
				or "黃忠" in before
				or before.ends_with("便是")
				or before.right(1) in ["寻", "尋"]
				or before.right(2) in ["寻得", "尋得"]
			):
				return KEY_ITEM
		"地图":
			if after.begins_with("界面") or before.ends_with("大"):
				return Color.TRANSPARENT
	return color


func _find(text: String, item_id := 0) -> Array[MarkedText.Mark]:
	var marks: Array[MarkedText.Mark] = []
	var i := 0
	while i < text.length():
		var start := i
		if _words.has(text[i]):
			for form: String in _words[text[i]]:
				if text.substr(i, form.length()) != form:
					continue
				var key: String = _canonical[form]
				var end := i + form.length()
				var quoted: bool = i > 0 and end < text.length() and QUOTES.get(text[i - 1]) == text[end]
				var first := i - int(quoted)
				var last := end + int(quoted)
				var ink := _context_color(key, text.left(first), text.substr(last), item_id)
				if quoted and ink == Color.TRANSPARENT:
					ink = _colors[key]
				if ink != Color.TRANSPARENT:
					marks.append(MarkedText.Mark.new(first, last, ink, quoted))
				i = last
				break
		if start == i:
			i += 1
	return marks


func page(rows: PackedStringArray, item_id := 0) -> MarkedText:
	return MarkedText.new(rows, _find("".join(rows), item_id))


func wrap_at(value: String, width: int) -> int:
	if value.length() > width:
		for mark in _find(value):
			if mark.start > 0 and mark.start < width and mark.end > width:
				return mark.start
	return width
