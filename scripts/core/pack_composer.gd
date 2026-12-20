class_name PackComposer
extends RefCounted
## Pure-logic PackComposer (Step 4 — zero Node dependency).
## Merges selected packs (tiles, equipment deck by count_total, spawn deck, characters),
## strictly isolates unselected packs & special zombies (e.g. Rat King never auto-injected),
## excludes unclassified items (King's Mace), and validates manifests before mission start.

const FANTASY_AVAILABLE_PACKS := ["fan_bp", "fan_wb", "fan_gh", "fan_ff", "fan_hb", "fan_wd", "fan_ee"]


static func compose_packs(
	selected_pack_ids: Array,
	tiles_manifest: Dictionary,
	characters_manifest: Dictionary,
	equipment_manifest: Dictionary,
	spawn_manifest: Dictionary,
	mission_required_specials: Array = []
) -> Dictionary:
	# 1. Merge tiles strictly from selected_pack_ids
	var merged_tiles := {}
	var unsupported_tiles: Array[String] = []
	var tile_map: Dictionary = tiles_manifest.get("tiles", {})
	for tkey in tile_map:
		var tmeta: Dictionary = tile_map[tkey]
		var pid := str(tmeta.get("packId", ""))
		if not selected_pack_ids.has(pid):
			continue
		if not bool(tmeta.get("supported", false)):
			unsupported_tiles.append(str(tkey))
		merged_tiles[str(tkey)] = tmeta

	# 2. Merge equipment deck strictly by count_total (excludes unclassified like King's Mace)
	var equip_res := build_equipment_deck(selected_pack_ids, equipment_manifest)

	# 3. Merge spawn deck: base pack cards + expansion special spawn cards ONLY if pack selected or mission requires
	var spawn_cards: Array[Dictionary] = []
	var unverified_spawn_packs: Array[String] = []
	var spawn_packs: Dictionary = spawn_manifest.get("packs", {})
	for pid in selected_pack_ids:
		var pid_s := str(pid)
		if not spawn_packs.has(pid_s):
			continue
		var sp: Dictionary = spawn_packs[pid_s]
		if not bool(sp.get("verifiedComplete", false)):
			unverified_spawn_packs.append(pid_s)
		for card in sp.get("cards", []):
			spawn_cards.append(card)

	# Special zombies (e.g. Rat King) ONLY added if explicitly listed in mission_required_specials
	var injected_specials: Array[String] = []
	for sp_id in mission_required_specials:
		injected_specials.append(str(sp_id))

	# 4. Merge characters strictly from selected_pack_ids
	var merged_chars: Array[Dictionary] = []
	var chars_map: Dictionary = characters_manifest.get("characters", {})
	var ckeys: Array = chars_map.keys()
	ckeys.sort()
	for cid in ckeys:
		var c: Dictionary = chars_map[cid]
		if selected_pack_ids.has(str(c.get("packId", ""))):
			merged_chars.append(c)

	return {
		"selectedPacks": selected_pack_ids.duplicate(),
		"tiles": merged_tiles,
		"tileCount": merged_tiles.size(),
		"unsupportedTiles": unsupported_tiles,
		"equipmentDeck": equip_res["deck"],
		"equipmentCardCount": equip_res["cardCount"],
		"equipmentSkippedNullCount": equip_res["skippedNullCount"],
		"excludedUnclassified": equip_res["excludedUnclassified"],
		"spawnCards": spawn_cards,
		"spawnCardCount": spawn_cards.size(),
		"unverifiedSpawnPacks": unverified_spawn_packs,
		"injectedSpecialZombies": injected_specials,
		"characters": merged_chars,
		"characterCount": merged_chars.size(),
	}


static func get_available_fantasy_37(characters_manifest: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chars_map: Dictionary = characters_manifest.get("characters", {})
	var ckeys: Array = chars_map.keys()
	ckeys.sort()
	for cid in ckeys:
		var c: Dictionary = chars_map[cid]
		if FANTASY_AVAILABLE_PACKS.has(str(c.get("packId", ""))):
			out.append(c)
	return out


static func validate_mission_preflight(
	mission: Dictionary,
	selected_pack_ids: Array,
	tiles_manifest: Dictionary,
	equipment_manifest: Dictionary,
	spawn_manifest: Dictionary,
	_tokens_manifest: Dictionary
) -> Dictionary:
	var blockers: Array[String] = []
	var warnings: Array[String] = []
	var missing_assets: Array[String] = []
	var uncertain_tokens := 0
	var null_zone_tokens := 0

	var tile_map: Dictionary = tiles_manifest.get("tiles", {})
	for entry in mission.get("tileLayout", []):
		var t_code := str(entry.get("tile", ""))
		var matched_key := _find_tile_key(t_code, selected_pack_ids, tile_map)
		if matched_key.is_empty():
			blockers.append("TILE_NOT_IN_SELECTED_PACKS:" + t_code)
			continue
		var t_meta: Dictionary = tile_map[matched_key]
		if not bool(t_meta.get("supported", false)):
			blockers.append("TILE_UNSUPPORTED_NO_ZONE_JSON:" + matched_key)
		var img_p = t_meta.get("image", null)
		if img_p == null or not FileAccess.file_exists(str(img_p)):
			missing_assets.append("tile_image:" + matched_key)

	for tok in mission.get("setupTokens", []):
		if bool(tok.get("uncertain", false)):
			uncertain_tokens += 1
		if tok.get("zoneId", null) == null:
			null_zone_tokens += 1

	if uncertain_tokens > 0:
		warnings.append("UNCERTAIN_SETUP_TOKENS:%d" % uncertain_tokens)
	if null_zone_tokens > 0:
		warnings.append("NULL_ZONE_SETUP_TOKENS:%d" % null_zone_tokens)

	var equip_map: Dictionary = equipment_manifest.get("items", {})
	for eid in equip_map:
		var item: Dictionary = equip_map[eid]
		if not selected_pack_ids.has(str(item.get("packId", ""))):
			continue
		if item.get("card", null) == null:
			missing_assets.append("equipment_card:" + str(eid))

	var spawn_packs: Dictionary = spawn_manifest.get("packs", {})
	for pid in selected_pack_ids:
		if spawn_packs.has(pid):
			var sp: Dictionary = spawn_packs[pid]
			if not bool(sp.get("verifiedComplete", false)):
				warnings.append("SPAWN_DECK_UNVERIFIED:" + str(pid))

	# Block packs explicitly marked unsupported in tiles_manifest.unsupportedPacks
	for up in tiles_manifest.get("unsupportedPacks", []):
		var up_id := str(up.get("packId", ""))
		if selected_pack_ids.has(up_id) and str(up.get("reason", "")) == "NO_ZONE_JSON":
			blockers.append("PACK_UNSUPPORTED_NO_ZONE_JSON:" + up_id)

	return {
		"canStart": blockers.is_empty(),
		"blockers": blockers,
		"warnings": warnings,
		"missingAssets": missing_assets,
		"uncertainTokens": uncertain_tokens,
		"nullZoneTokens": null_zone_tokens,
		"tokenCountPolicy": "MISSION_SETUP_ONLY (tokens.json count=null)",
	}


static func build_equipment_deck(selected_pack_ids: Array, equipment_manifest: Dictionary) -> Dictionary:
	var deck: Array[String] = []
	var skipped_null_count: Array[String] = []
	var excluded_unclassified: Array[String] = []
	var items: Dictionary = equipment_manifest.get("items", {})
	var keys: Array = items.keys()
	keys.sort()

	for eid in keys:
		var item: Dictionary = items[eid]
		var pid := str(item.get("packId", ""))
		if pid == "unclassified" or pid.is_empty():
			excluded_unclassified.append(str(eid))
			continue
		if not selected_pack_ids.has(pid):
			continue
		if str(item.get("deck", "")).to_lower() == "vault":
			continue
		var cnt = item.get("count_total", null)
		if cnt == null or int(cnt) <= 0:
			skipped_null_count.append(str(eid))
			continue
		for _i in range(int(cnt)):
			deck.append(str(eid))

	return {
		"deck": deck,
		"cardCount": deck.size(),
		"skippedNullCount": skipped_null_count,
		"excludedUnclassified": excluded_unclassified,
	}


static func _find_tile_key(tile_code: String, selected_pack_ids: Array, tile_map: Dictionary) -> String:
	for pid in selected_pack_ids:
		var candidate := "%s_%s" % [str(pid), tile_code]
		if tile_map.has(candidate):
			return candidate
	return ""
