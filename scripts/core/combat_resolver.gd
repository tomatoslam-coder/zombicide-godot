class_name CombatResolver
extends RefCounted
## Pure-logic Combat, Weapon Validation, Friendly Fire, Targeting Priority & Armor (Step 7 Rulebook Fixes).
## Zero Node dependency. Reads canonical weapon JSON verbatim; NEVER substitutes defaults for null stats.

const UNSUPPORTED_SYSTEM_KEYWORDS := ["vault", "magic", "familiar", "companion", "guard"]

## Official targeting priority tiers (lower tier = hit first):
## - CLASSIC_S1: Survivors FIRST (handled before zombies), then Walker (0) -> Fatty/Abomination (1, shooter chooses) -> Runner (2)
## - BLACK_PLAGUE: Walker (0) -> Fatty/Abomination (1, shooter chooses) -> Runner (2) -> Necromancer (3); misses hit allies!
const TIER_MAP := {
	"walker": 0,
	"fatty": 1,
	"abomination": 1,
	"runner": 2,
	"necromancer": 3,
}


static func validate_weapon(weapon: Dictionary) -> Dictionary:
	if weapon.is_empty():
		return {"ok": false, "reason": "WEAPON_EMPTY"}
	var wtype := str(weapon.get("type", "")).to_lower()
	var deck := str(weapon.get("deck", "")).to_lower()
	var keywords: Array = weapon.get("keywords", [])
	for kw in UNSUPPORTED_SYSTEM_KEYWORDS:
		if wtype.contains(kw) or deck == kw:
			return {"ok": false, "reason": "UNSUPPORTED_SYSTEM_MECHANIC:" + kw.to_upper()}
		for k in keywords:
			if str(k).to_lower().contains(kw):
				return {"ok": false, "reason": "UNSUPPORTED_SYSTEM_MECHANIC:" + kw.to_upper()}

	for req in ["range_min", "range_max", "dice", "accuracy", "damage"]:
		if not weapon.has(req) or weapon[req] == null:
			return {"ok": false, "reason": "UNSUPPORTED_WEAPON_NULL_STAT:" + req}
	return {"ok": true}


static func get_danger_level(max_xp: int) -> String:
	if max_xp >= 43:
		return "RED"
	if max_xp >= 19:
		return "ORANGE"
	if max_xp >= 7:
		return "YELLOW"
	return "BLUE"


## Resolves an attack with deterministic RNG, returning every individual die roll,
## friendly fire results (full weapon damage, real armor roll in BP, player-chosen allocation),
## melee free allocation, S1/BP targeting priority (Fatty/Abomination tied tier choice),
## killed zombies, XP gained, and updated rngState (String).
## target_options keys (optional):
## - "ffTargetIds": Array[String] (player-chosen order for friendly fire wounds)
## - "tiedPriorityOrder": Array[String] (e.g. ["abomination", "fatty"] for BP/S1 tied Fatty/Abom tier)
## - "meleeTargetIds": Array[String] (player-chosen zombie IDs for free melee hit allocation)
static func resolve_attack(
	attacker: Dictionary,
	weapon: Dictionary,
	offhand_weapon: Dictionary,
	target_zone_id: String,
	distance: int,
	has_los: bool,
	zombies_in_target: Array,
	survivors_in_target: Array,
	ruleset: String,
	rng_seed: int,
	rng_state_str: String,
	target_options: Dictionary = {}
) -> Dictionary:
	var val := validate_weapon(weapon)
	if not val["ok"]:
		return val

	# Reload check
	if bool(weapon.get("reload", false)) and not bool(weapon.get("loaded", true)):
		return {"ok": false, "reason": "WEAPON_REQUIRES_RELOAD"}

	var rmin := int(weapon["range_min"])
	var rmax := int(weapon["range_max"])
	if distance < rmin or distance > rmax:
		return {"ok": false, "reason": "OUT_OF_RANGE:%d_NOT_IN_%d_%d" % [distance, rmin, rmax]}
	if distance > 0 and not has_los:
		return {"ok": false, "reason": "NO_LINE_OF_SIGHT"}

	var is_ranged := rmax > 0
	var dice_count := int(weapon["dice"])
	var is_dual := false
	if bool(weapon.get("dual", false)) and not offhand_weapon.is_empty():
		if str(offhand_weapon.get("id", "")) == str(weapon.get("id", "")) and bool(offhand_weapon.get("dual", false)):
			dice_count *= 2
			is_dual = true

	var acc := int(weapon["accuracy"])
	var dmg := int(weapon["damage"])

	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	if not rng_state_str.is_empty():
		rng.state = int(rng_state_str)

	var rolls: Array[int] = []
	var hits := 0
	var misses := 0
	for _i in range(dice_count):
		var r := rng.randi_range(1, 6)
		rolls.append(r)
		if r >= acc:
			hits += 1
		else:
			misses += 1

	# Consume reload if applicable
	if bool(weapon.get("reload", false)):
		weapon["loaded"] = false

	# Collect alive other survivors in target zone
	var other_survivors: Array = []
	for s in survivors_in_target:
		if not bool(s.get("eliminated", false)) and str(s.get("id", "")) != str(attacker.get("id", "")):
			other_survivors.append(s)

	# Order friendly-fire recipients by player choice if provided
	var ff_order: Array = target_options.get("ffTargetIds", [])
	if not ff_order.is_empty():
		other_survivors.sort_custom(func(a, b):
			var ia := ff_order.find(str(a.get("id", "")))
			var ib := ff_order.find(str(b.get("id", "")))
			if ia == -1: ia = 999
			if ib == -1: ib = 999
			return ia < ib
		)

	var friendly_hits := 0
	var remaining_hits := hits
	var ff_log: Array[Dictionary] = []

	if is_ranged and not other_survivors.is_empty():
		if ruleset == "CLASSIC_S1":
			# Classic S1: hits allocate to Survivors in target zone FIRST (can stack multiple hits on same survivor until eliminated!)
			while remaining_hits > 0:
				var victim := _pick_first_alive_survivor(other_survivors)
				if victim.is_empty():
					break
				remaining_hits -= 1
				friendly_hits += 1
				victim["wounds"] = int(victim.get("wounds", 0)) + dmg
				if int(victim["wounds"]) >= int(victim.get("maxHp", 2)):
					victim["eliminated"] = true
				ff_log.append({
					"victimId": str(victim.get("id", "")),
					"damage": dmg,
					"armorRoll": 0,
					"saved": false,
					"eliminated": bool(victim.get("eliminated", false)),
				})
		else:
			# Black Plague: ON_MISS friendly fire (each missed die deals full weapon dmg, armor roll allowed!)
			friendly_hits = misses
			for _fi in range(friendly_hits):
				var victim := _pick_first_alive_survivor(other_survivors)
				if victim.is_empty():
					break
				var armor_val = victim.get("armor", null)
				var saved := false
				var armor_roll := 0
				if armor_val != null and int(armor_val) > 0:
					armor_roll = rng.randi_range(1, 6)
					saved = armor_roll >= int(armor_val)
				if not saved:
					victim["wounds"] = int(victim.get("wounds", 0)) + dmg
					if int(victim["wounds"]) >= int(victim.get("maxHp", 3)):
						victim["eliminated"] = true
				ff_log.append({
					"victimId": str(victim.get("id", "")),
					"damage": 0 if saved else dmg,
					"armorRoll": armor_roll,
					"saved": saved,
					"eliminated": bool(victim.get("eliminated", false)),
				})

	# Build target order for zombies:
	# - MELEE (not is_ranged): attacker freely chooses target order (meleeTargetIds)
	# - RANGED (is_ranged): official targeting priority, with Fatty/Abomination tied tier chosen by shooter
	var alive_z: Array = []
	for z in zombies_in_target:
		if not bool(z.get("dead", false)):
			alive_z.append(z)

	var ordered_z: Array = alive_z.duplicate()
	if not is_ranged:
		var melee_ids: Array = target_options.get("meleeTargetIds", [])
		if not melee_ids.is_empty():
			ordered_z.sort_custom(func(a, b):
				var ia := melee_ids.find(str(a.get("id", "")))
				var ib := melee_ids.find(str(b.get("id", "")))
				if ia == -1: ia = 999
				if ib == -1: ib = 999
				return ia < ib
			)
	else:
		var tied_pref: Array = target_options.get("tiedPriorityOrder", ["fatty", "abomination"])
		ordered_z.sort_custom(func(a, b):
			var ta := str(a.get("type", "walker")).to_lower()
			var tb := str(b.get("type", "walker")).to_lower()
			var tier_a: int = int(TIER_MAP.get(ta, 99))
			var tier_b: int = int(TIER_MAP.get(tb, 99))
			if tier_a != tier_b:
				return tier_a < tier_b
			var pa := tied_pref.find(ta)
			var pb := tied_pref.find(tb)
			if pa == -1: pa = 99
			if pb == -1: pb = 99
			return pa < pb
		)

	var killed: Array[Dictionary] = []
	var immune_notes: Array[String] = []
	var xp_gained := 0
	for z in ordered_z:
		if remaining_hits <= 0:
			break
		remaining_hits -= 1
		var ztype := str(z.get("type", "walker")).to_lower()
		var res := ZombieAI.evaluate_damage_against_zombie(ztype, dmg)
		if res["killed"]:
			z["dead"] = true
			xp_gained += int(res["xp"])
			killed.append({"id": str(z.get("id", "")), "type": ztype, "xp": int(res["xp"])})
		else:
			immune_notes.append("%s: %s" % [ztype, str(res["reason"])])

	return {
		"ok": true,
		"weaponId": str(weapon.get("id", "")),
		"targetZoneId": target_zone_id,
		"isDual": is_dual,
		"isRanged": is_ranged,
		"noisy": bool(weapon.get("noisy", false)),
		"diceRolls": rolls,
		"accuracy": acc,
		"damage": dmg,
		"hits": hits,
		"misses": misses,
		"friendlyFireCount": friendly_hits,
		"friendlyFireLog": ff_log,
		"killed": killed,
		"immuneNotes": immune_notes,
		"xpGained": xp_gained,
		"rngState": str(rng.state),
		"requiresConfirmWarning": is_ranged and not other_survivors.is_empty(),
	}


static func _pick_first_alive_survivor(list: Array) -> Dictionary:
	for s in list:
		if not bool(s.get("eliminated", false)):
			return s
	return {}
