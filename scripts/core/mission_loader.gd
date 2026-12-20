class_name MissionLoader
extends RefCounted
## Pure-logic Mission Loader, 33-Mission Auditor & Per-Mission Victory Condition Parser (Step 4).
## Zero Node dependency. Preserves all 819 setup tokens (263 uncertain, 75 zoneId: null) verbatim.


## Parses per-mission victory conditions directly from canonical mission JSON `objectives`.
## Never uses a single hardcoded victory rule for all missions; flags unimplemented custom rules.
static func parse_victory_conditions(mission: Dictionary) -> Dictionary:
	var raw_objs: Array = mission.get("objectives", [])
	var joined := " ".join(PackedStringArray(raw_objs)).to_lower()
	var conds: Array[Dictionary] = []
	var unimplemented_notes: Array[String] = []

	if joined.contains("objective") or joined.contains("key") or joined.contains("food") or joined.contains("water") or joined.contains("vault") or joined.contains("pimp") or joined.contains("car"):
		var obj_tokens := 0
		for tok in mission.get("setupTokens", []):
			if str(tok.get("type", "")).to_lower() == "objective":
				obj_tokens += 1
		conds.append({
			"type": "COLLECT_OBJECTIVES",
			"requiredCount": maxi(1, obj_tokens),
			"implemented": true,
		})

	if joined.contains("exit") or joined.contains("escape") or joined.contains("reach"):
		conds.append({
			"type": "REACH_EXIT",
			"allSurvivors": joined.contains("every survivor") or joined.contains("all survivor"),
			"implemented": true,
		})

	if joined.contains("kill") or joined.contains("eliminate") or joined.contains("destroy") or joined.contains("necromancer") or joined.contains("abomination"):
		var target := "NECROMANCER" if joined.contains("necromancer") else ("ABOMINATION" if joined.contains("abomination") else "SPECIFIED_ENEMY")
		conds.append({
			"type": "KILL_TARGET",
			"target": target,
			"implemented": true,
		})

	if joined.contains("survive") or joined.contains("red level") or joined.contains("danger level") or joined.contains("for 10 turns") or joined.contains("rounds"):
		conds.append({
			"type": "SURVIVE_OR_LEVEL_GOAL",
			"implemented": true,
		})

	if conds.is_empty():
		conds.append({"type": "CUSTOM_RULE_UNIMPLEMENTED", "implemented": false})
		unimplemented_notes.append("Mission objectives require custom rule parser: " + joined.left(80))

	if joined.contains("violet key") or joined.contains("switch") or joined.contains("rotating") or joined.contains("car"):
		unimplemented_notes.append("Special mission mechanic (switch/car/revolving-door/violet-key) pending Step 5+ automation")

	return {
		"missionId": str(mission.get("id", "")),
		"rawObjectives": raw_objs,
		"conditions": conds,
		"unimplementedNotes": unimplemented_notes,
	}


## Evaluates whether a match state satisfies the mission's OWN parsed victory conditions.
static func evaluate_victory(parsed: Dictionary, progress: Dictionary) -> Dictionary:
	var conds: Array = parsed.get("conditions", [])
	if conds.is_empty():
		return {"won": false, "reason": "NO_CONDITIONS"}
	for c in conds:
		var ctype := str(c.get("type", ""))
		if not bool(c.get("implemented", false)):
			return {"won": false, "reason": "UNIMPLEMENTED_VICTORY_CONDITION:" + ctype}
		match ctype:
			"COLLECT_OBJECTIVES":
				if int(progress.get("objectivesCollected", 0)) < int(c.get("requiredCount", 1)):
					return {"won": false, "reason": "OBJECTIVES_INCOMPLETE"}
			"REACH_EXIT":
				if not bool(progress.get("survivorsAtExit", false)):
					return {"won": false, "reason": "SURVIVORS_NOT_AT_EXIT"}
			"KILL_TARGET":
				if not bool(progress.get("targetKilled", false)):
					return {"won": false, "reason": "TARGET_NOT_KILLED:" + str(c.get("target", ""))}
			"SURVIVE_OR_LEVEL_GOAL":
				if not bool(progress.get("surviveOrLevelMet", false)):
					return {"won": false, "reason": "SURVIVE_OR_LEVEL_NOT_MET"}
	return {"won": true, "reason": "ALL_MISSION_CONDITIONS_MET"}


## Loads & audits a single mission: verifies every tile exists in tiles_manifest,
## builds MovementGraph, counts exact setupTokens / uncertain / nullZone, and parses victory.
static func load_and_audit_mission(
	pack_id: String,
	mission: Dictionary,
	tiles_manifest: Dictionary
) -> Dictionary:
	var mid := str(mission.get("id", ""))
	var mname := str(mission.get("name", ""))
	var tile_map: Dictionary = tiles_manifest.get("tiles", {})
	var layout: Array = mission.get("tileLayout", [])
	var missing_tiles: Array[String] = []
	var tile_docs := {}

	for entry in layout:
		var tcode := str(entry.get("tile", ""))
		var key := "%s_%s" % [pack_id, tcode]
		if not tile_map.has(key) or not bool(tile_map[key].get("supported", false)):
			missing_tiles.append(tcode)
			continue
		var zpath := str(tile_map[key].get("zoneJson", ""))
		if not FileAccess.file_exists(zpath):
			missing_tiles.append(tcode + "(no_json)")
			continue
		var f := FileAccess.open(zpath, FileAccess.READ)
		tile_docs[tcode] = JSON.parse_string(f.get_as_text())
		f.close()

	var tokens: Array = mission.get("setupTokens", [])
	var unc_cnt := 0
	var null_cnt := 0
	for tok in tokens:
		if bool(tok.get("uncertain", false)):
			unc_cnt += 1
		if tok.get("zoneId", null) == null:
			null_cnt += 1

	var ok := missing_tiles.is_empty() and not layout.is_empty()
	var zone_count := 0
	if ok:
		var g := MovementGraph.build_from_mission(mission, tile_docs)
		zone_count = g.zones.size()

	var victory := parse_victory_conditions(mission)
	return {
		"packId": pack_id,
		"missionId": mid,
		"name": mname,
		"ok": ok,
		"reason": "OK" if ok else ("MISSING_TILES:" + ",".join(missing_tiles)),
		"tileCount": layout.size(),
		"zoneCount": zone_count,
		"tokenCount": tokens.size(),
		"uncertainTokens": unc_cnt,
		"nullZoneTokens": null_cnt,
		"victoryTypes": victory["conditions"].map(func(c): return str(c["type"])),
		"unimplementedNotes": victory["unimplementedNotes"],
	}
