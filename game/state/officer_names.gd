extends RefCounted
## 原卡会省略说话人的姓。只补行首署名，保留“亮乃一耕夫”等自称。
# 张昭的现有头像不适用。场景对话和武将界面均只显示姓名，保留小人。
const TEXT_ONLY := [0xec]
const SPEAKERS := {
	"亮": "诸葛亮",
	"孔明": "诸葛亮",
	"诸葛孔明": "诸葛亮",
	"均": "诸葛均",
	"备": "刘备",
	"操": "曹操",
	"昭": "张昭",
	"表": "刘表",
	"良": "马良",
	"司马微": "司马徽",
	"夏候惇": "夏侯惇",
	"蒋婉": "蒋琬"
}


static func dialogue(line: String) -> String:
	if not line.contains("："):
		return line
	var pages := line.split("\f")
	for i in pages.size():
		var rows := pages[i].split("\n")
		for j in rows.size():
			var colon := rows[j].find("：")
			if colon <= 0 or colon > 4:
				continue
			var who := rows[j].left(colon)
			if SPEAKERS.has(who):
				rows[j] = SPEAKERS[who] + rows[j].substr(colon)
		pages[i] = "\n".join(rows)
	return "\f".join(pages)
