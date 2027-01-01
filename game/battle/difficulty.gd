extends RefCounted
## 固定战与带新计策武将的极难野战使用增强选招。设置和存档使用同一编号，各档共用战役和数值表。
enum { EASY, HARD, EXPERT }
const NAMES := ["简单", "困难", "极难"]
const HELP := [
	"敌军按原版规则出招。",
	"回合开始时，敌军选定最佳行动。",
	"敌将出手前，按最新战况重选行动。"
]

const DESCRIPTIONS := [
	["敌军按 FC 原版规则，", "在回合开始时决定行动。"],
	["敌军在每回合开始时，", "根据当时战况选定最佳行动。"],
	["每名敌将出手前，", "都会按最新战况重选最佳行动。"]
]


static func read(cfg: ConfigFile) -> int:
	var value = cfg.get_value("ui", "difficulty", EASY)
	return value if value is int and value in [EASY, HARD, EXPERT] else EASY


# 早期的两种 AI 共用相同存档，没有可区分的标记。缺少字段统一按极难继续。
static func saved(record: Dictionary) -> int:
	var value = record.get("difficulty", EXPERT)
	return value if value is int and value in [EASY, HARD, EXPERT] else EXPERT
