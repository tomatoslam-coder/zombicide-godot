class_name PackComposer
extends RefCounted
## Pure-logic PackComposer (zero Node dependency).
## Validates manifests before mission load, enforces strict pack isolation
## (no auto-injected special zombies, no unclassified cards like King's Mace),
## and builds equipment decks strictly from count_total / deck fields.


static func validate_mission_preflight(
	mission: Dictionary,
	selected_pack_ids: Array,
	tiles_manifest: Dictionary,
	equipment_manifest: Dictionary,
	spawn_manifest: Dictionary,
	tokens_manifest: Dictionary
) -> Dictionary:
	var blockers: Array[String] = []
	var warnings: Array[String] = []
	var missing_assets: Array[String] = []
	var uncertain_tokens := 0
	var null_zone_tokens := 0

	var tile_map: Dictionary = tiles_manifest.get("tiles", {})
	var layout: Array = mission.get("tileLayout", [])
	for entry in layout:
		var t_code := str(entry.get("tile", ""))
		var matched_key := _find_tile_key(t_code, selected_pack_ids, tile_map)
		if matched_key.is_empty():
			blockers.append("TILE_NOT_IN_SELECTED_PACKS:" + t_code)
			continue
		var t_meta: Dictionary = tile_map[matched_key]
		if not bool(t_meta.get("supported", false)):
			blockers.append("TILE_UNSUPPORTED_NO_ZONE_JSON:" + matched_key)
		if t_meta.get("image", null) == null or not ResourceLoader.exists(str(t_meta.get("image", ""))):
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

	# Count missing equipment card art inside selected packs only
	var equip_map: Dictionary = equipment_manifest.get("items", {})
	for eid in equip_map:
		var item: Dictionary = equip_map[eid]
		if not selected_pack_ids.has(str(item.get("packId", ""))):
			continue
		if item.get("card", null) == null:
			missing_assets.append("equipment_card:" + str(eid))

	# Check spawn deck completeness for selected packs
	var spawn_packs: Dictionary = spawn_manifest.get("packs", {})
	for pid in selected_pack_ids:
		if spawn_packs.has(pid):
			var sp: Dictionary = spawn_packs[pid]
			if not bool(sp.get("verifiedComplete", false)):
				warnings.append("SPAWN_DECK_UNVERIFIED:" + str(pid))

	return {
		"canStart": blockers.is_empty(),
		"blockers": blockers,
		"warnings": warnings,
		"missingAssets": missing_assets,
		"uncertainTokens": uncertain_tokens,
		"nullZoneTokens": null_zone_tokens,
		"tokenCountPolicy": "MISSION_SETUP_ONLY (tokens.json count=null)"
	}


## Builds equipment deck strictly using verified count_total for selected packs.
## Excludes unclassified items (e.g. King's Mace) and skips items with null count_total.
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
		"excludedUnclassified": excluded_unclassified
	}


static func _find_tile_key(tile_code: String, selected_pack_ids: Array, tile_map: Dictionary) -> String:
	for pid in selected_pack_ids:
		var candidate := "%s_%s" % [str(pid), tile_code]
		if tile_map.has(candidate):
			return candidate
	return ""
