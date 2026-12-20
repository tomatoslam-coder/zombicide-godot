class_name UiFeedback
extends RefCounted
## Unified Player-Language Event Translator & Summary Builder (Step 8 Section G).
## Translates EVERY internal core enum/reason into clear Traditional Chinese player sentences.
## NEVER falls back to printing raw internal codes like WAIT or NO_OPEN_PATH_OR_TRAPPED!

const ZOMBIE_NAMES := {
	"walker": "行屍 Walker",
	"runner": "跑者 Runner",
	"fatty": "胖子 Fatty",
	"abomination": "憎惡 Abomination",
	"necromancer": "死靈法師 Necromancer",
}

const REASON_TRANSLATIONS := {
	"LOS_SURVIVOR": "見到倖存者並追擊",
	"HIGHEST_NOISE": "朝向最大噪音位置前進",
	"NO_OPEN_PATH_OR_TRAPPED": "冇開通嘅路去到倖存者或噪音位置",
	"NO_PATH": "前方被牆壁或關門阻擋",
	"SURVIVOR_IN_SAME_ZONE": "同格內有倖存者",
	"DOOR_CLOSED": "被關住嘅門阻擋",
	"WALL": "被牆壁阻擋",
	"THICK_WALL": "被厚牆阻擋",
	"BARBED_WIRE_BLOCKS_ZOMBIE": "被鐵絲網阻擋",
	"ZOMBIE_CANNOT_EXIT_VIA_LEDGE": "被水坑石階困住",
}

const FORBIDDEN_INTERNAL_TOKENS := [
	"NO_OPEN_PATH_OR_TRAPPED",
	"SURVIVOR_IN_SAME_ZONE",
	"HIGHEST_NOISE",
	"LOS_SURVIVOR",
	"FLEE_MOVE",
	"WAIT (",
	"UNIMPLEMENTED_ZOMBIE_BEHAVIOR:",
]


static func zombie_label(ztype: String) -> String:
	var k := ztype.to_lower()
	if ZOMBIE_NAMES.has(k):
		return str(ZOMBIE_NAMES[k])
	return ztype.capitalize()


static func translate_reason(reason: String) -> String:
	if REASON_TRANSLATIONS.has(reason):
		return str(REASON_TRANSLATIONS[reason])
	if reason.begins_with("UNIMPLEMENTED_ZOMBIE_BEHAVIOR:"):
		var zt := reason.substr("UNIMPLEMENTED_ZOMBIE_BEHAVIOR:".length())
		return "特殊喪屍（%s）行為尚未實作，今回合略過" % zt
	return "無法前進或沒有合法目標"


static func translate_zombie_event(ev: Dictionary) -> String:
	var zname := zombie_label(str(ev.get("type", "walker")))
	var act := str(ev.get("action", ""))
	match act:
		"MOVE":
			var why := translate_reason(str(ev.get("reason", "")))
			return "%s 向前移動一格（%s）" % [zname, why]
		"FLEE_MOVE":
			return "%s 朝向最近嘅屍群重生點逃走一格" % zname
		"ESCAPED":
			return "%s 已逃離戰場！" % zname
		"ATTACK":
			var vname := str(ev.get("victimName", "倖存者"))
			if bool(ev.get("blockedByArmor", false)):
				return "%s 攻擊 %s，但護甲擲出 %d 點成功擋住！" % [zname, vname, int(ev.get("armorRoll", 0))]
			var elim_txt := "（已淘汰！）" if bool(ev.get("eliminated", false)) else "（累計受 %d 傷）" % int(ev.get("wounds", 1))
			return "%s 攻擊 %s 造成傷害%s" % [zname, vname, elim_txt]
		"WAIT":
			var why := translate_reason(str(ev.get("reason", "")))
			return "%s 原地唔郁：%s" % [zname, why]
		"SKIPPED":
			var why := translate_reason(str(ev.get("reason", "")))
			return "%s 未行動：%s" % [zname, why]
		_:
			return "%s 完成本階段檢查" % zname


static func summarize_zombie_phase(events: Array) -> Dictionary:
	var moved := 0
	var attacked := 0
	var waited := 0
	var escaped := 0
	var skipped := 0
	var attack_notes: Array[String] = []
	var lines: Array[String] = []

	for ev in events:
		var act := str(ev.get("action", ""))
		if act == "MOVE" or act == "FLEE_MOVE":
			moved += 1
		elif act == "ATTACK":
			attacked += 1
			var vname := str(ev.get("victimName", "倖存者"))
			if bool(ev.get("blockedByArmor", false)):
				attack_notes.append("%s 護甲擋住" % vname)
			else:
				attack_notes.append("%s 受傷" % vname)
		elif act == "WAIT":
			waited += 1
		elif act == "ESCAPED":
			escaped += 1
		elif act == "SKIPPED":
			skipped += 1
		lines.append("• " + translate_zombie_event(ev))

	var summary_parts: Array[String] = []
	if moved > 0:
		summary_parts.append("%d 隻移動" % moved)
	if attacked > 0:
		summary_parts.append("%d 次攻擊（%s）" % [attacked, "、".join(attack_notes)])
	if waited > 0:
		summary_parts.append("%d 隻冇路原地唔郁" % waited)
	if escaped > 0:
		summary_parts.append("%d 隻逃離" % escaped)
	if skipped > 0:
		summary_parts.append("%d 隻特殊怪未實作略過" % skipped)

	var summary := "喪屍階段總結：場上目前沒有存活喪屍。"
	if not summary_parts.is_empty():
		summary = "喪屍階段總結（共 %d 項行動）：%s" % [events.size(), "、".join(summary_parts)]

	return {
		"summary": summary,
		"lines": lines,
		"totalEvents": events.size(),
		"moved": moved,
		"attacked": attacked,
		"waited": waited,
	}


static func translate_spawn_event(ev: Dictionary, room_label: String = "") -> String:
	var etype := str(ev.get("type", ""))
	var loc := room_label if not room_label.is_empty() else "指定重生點"
	if etype == "DOUBLE_SPAWN":
		return "%s 抽到雙倍重生卡：下一個重生點將連續抽兩張！" % loc
	if etype == "EXTRA_ACTIVATION":
		var zname := zombie_label(str(ev.get("zombieType", "walker")))
		return "%s 抽到額外行動卡：場上所有 %s 立即額外行動一次！" % [loc, zname]
	if etype == "AAAHH_AMBUSH":
		return "搜索觸發伏擊！立即喺當前位置生成 1 隻行屍 Walker！"
	if etype == "DECK_EMPTY":
		return "%s：牌組已空。" % loc
	var cnt := int(ev.get("count", 0))
	var zname := zombie_label(str(ev.get("zombieType", "walker")))
	if cnt <= 0:
		return "%s：安全，今次冇生出喪屍。" % loc
	return "%s：生成 %d 隻 %s！" % [loc, cnt, zname]
