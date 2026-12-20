class_name CombatResolver
extends RefCounted
## Pure-logic Combat, Weapon Validation, Friendly Fire, Targeting Priority & Armor (Step 5).
## Zero Node dependency. Reads canonical weapon JSON verbatim; NEVER substitutes defaults for null stats.

const UNSUPPORTED_SYSTEM_KEYWORDS := ["vault", "magic", "familiar", "companion", "guard"]

## Official targeting priority order (lower index = hit first)
const BP_TARGET_PRIORITY := ["walker", "fatty", "abomination", "runner", "necromancer"]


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
## friendly fire results, killed zombies, XP gained, and updated rngState (String).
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
	rng_state_str: String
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

	var is_ranged := rmax > 0 and distance > 0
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

	# Friendly fire & target priority resolution
	var friendly_hits := 0
	var remaining_hits := hits
	var other_survivors: Array = []
	for s in survivors_in_target:
		if not bool(s.get("eliminated", false)) and str(s.get("id", "")) != str(attacker.get("id", "")):
			other_survivors.append(s)

	if is_ranged and not other_survivors.is_empty():
		if ruleset == "CLASSIC_S1":
			# Classic S1: hits allocate to Survivors in target zone FIRST!
			friendly_hits = mini(remaining_hits, other_survivors.size())
			remaining_hits -= friendly_hits
		else:
			# Black Plague: ON_MISS friendly fire (missed dice hit teammates!)
			friendly_hits = misses

	# Allocate friendly fire wounds (respecting armor roll in BP)
	var ff_log: Array[Dictionary] = []
	for fi in range(friendly_hits):
		if other_survivors.is_empty():
			break
		var victim: Dictionary = other_survivors[fi % other_survivors.size()]
		var armor_val = victim.get("armor", null)
		var saved := false
		var armor_roll := 0
		if ruleset != "CLASSIC_S1" and armor_val != null and int(armor_val) > 0:
			armor_roll = rng.randi_range(1, 6)
			saved = armor_roll >= int(armor_val)
		if not saved:
			victim["wounds"] = int(victim.get("wounds", 0)) + 1
			if int(victim["wounds"]) >= int(victim.get("maxHp", 3)):
				victim["eliminated"] = true
		ff_log.append({"victimId": str(victim.get("id", "")), "armorRoll": armor_roll, "saved": saved})

	# Allocate remaining hits to zombies strictly by official priority order (NEVER random!)
	var sorted_z := zombies_in_target.duplicate()
	sorted_z.sort_custom(func(a, b):
		var ia := BP_TARGET_PRIORITY.find(str(a.get("type", "walker")).to_lower())
		var ib := BP_TARGET_PRIORITY.find(str(b.get("type", "walker")).to_lower())
		if ia == -1: ia = 99
		if ib == -1: ib = 99
		return ia < ib
	)

	var killed: Array[Dictionary] = []
	var immune_notes: Array[String] = []
	var xp_gained := 0
	for z in sorted_z:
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
