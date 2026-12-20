class_name PassAndPlay
extends RefCounted
## Pure-logic Two-Player Pass-and-Play Controller (Step 6 — zero Node dependency).
## Designed for Frankie + Daughter on one iPad, keeping Android 1P Solo 100% untouched.
## - Arbitrary survivor assignment (min 1 per player; NEVER hardcoded 3+3).
## - Multi-cue ownership: Color + Badge ("P1"/"P2") + Player Name (NEVER color-only).
## - Handoff Gate locks all board/action controls until next player taps Start.
## - Strict Undo boundary: current player's current turn ONLY (NO cross-handoff undo).
## - Kid Mode: OFF by default (no rule changes or difficulty reduction enabled in Step 6).

const PLAYER_PROFILES := {
	"p1": {"id": "p1", "name": "Player 1", "badge": "P1", "colorHex": "#38BDF8"},
	"p2": {"id": "p2", "name": "Player 2", "badge": "P2", "colorHex": "#F472B6"},
}


static func validate_2p_assignment(survivor_ids: Array, assignments: Dictionary) -> Dictionary:
	if survivor_ids.size() < 2:
		return {"ok": false, "reason": "NEED_AT_LEAST_2_SURVIVORS_FOR_2P"}
	var p1_list: Array[String] = []
	var p2_list: Array[String] = []
	for sid in survivor_ids:
		var s := str(sid)
		var owner := str(assignments.get(s, ""))
		if owner == "p1":
			p1_list.append(s)
		elif owner == "p2":
			p2_list.append(s)
		else:
			return {"ok": false, "reason": "UNASSIGNED_SURVIVOR:" + s}
	if p1_list.is_empty():
		return {"ok": false, "reason": "PLAYER_NEEDS_AT_LEAST_1_SURVIVOR:p1"}
	if p2_list.is_empty():
		return {"ok": false, "reason": "PLAYER_NEEDS_AT_LEAST_1_SURVIVOR:p2"}
	return {"ok": true, "p1": p1_list, "p2": p2_list}


static func configure_2p_match(
	state: Dictionary,
	assignments: Dictionary,
	p1_name: String = "Player 1",
	p2_name: String = "Player 2"
) -> Dictionary:
	var sids: Array[String] = []
	for s in state.get("survivors", []):
		sids.append(str(s["id"]))
	var val := validate_2p_assignment(sids, assignments)
	if not val["ok"]:
		return val

	for s in state["survivors"]:
		s["ownerPlayerId"] = str(assignments[str(s["id"])])

	state["mode"] = "PASS_AND_PLAY"
	state["activePlayerId"] = "p1"
	state["handoffGateOpen"] = false
	state["handoffPrompt"] = ""
	state["sharedDecisionOwner"] = "p1"
	state["handsPublic"] = true
	state["kidModeEnabled"] = false # Explicitly OFF — no difficulty/rule changes in Step 6
	state["crossHandoffUndoSupported"] = false
	state["players"] = [
		{"id": "p1", "name": p1_name, "badge": "P1", "colorHex": "#38BDF8", "survivorIds": val["p1"]},
		{"id": "p2", "name": p2_name, "badge": "P2", "colorHex": "#F472B6", "survivorIds": val["p2"]},
	]
	state["stepLog"].append("2P PASS-AND-PLAY START: P1(%s)=%d, P2(%s)=%d | Hands=Public | KidMode=OFF" % [
		p1_name, val["p1"].size(), p2_name, val["p2"].size()
	])
	return {"ok": true, "p1Count": val["p1"].size(), "p2Count": val["p2"].size()}


static func get_player_info(state: Dictionary, player_id: String) -> Dictionary:
	var fallback: Dictionary = PLAYER_PROFILES.get(
		player_id,
		{"id": player_id, "name": player_id, "badge": player_id.to_upper(), "colorHex": "#CBD5E1"}
	)
	for p in state.get("players", []):
		if str(p.get("id", "")) == player_id:
			return {
				"id": player_id,
				"name": str(p.get("name", fallback["name"])),
				"badge": str(p.get("badge", fallback["badge"])),
				"colorHex": str(p.get("colorHex", fallback["colorHex"])),
				"survivorIds": p.get("survivorIds", []),
			}
	return fallback


static func can_control_survivor(state: Dictionary, survivor_id: String) -> Dictionary:
	if bool(state.get("handoffGateOpen", false)):
		var act := get_player_info(state, str(state.get("activePlayerId", "p1")))
		return {
			"ok": false,
			"reason": "HANDOFF_GATE_LOCKED",
			"message": "Controls locked during handoff. Tap Start for [%s] %s." % [act["badge"], act["name"]],
		}

	var phase := str(state.get("phase", "PLAYER"))
	if phase != "PLAYER":
		var dec := get_player_info(state, str(state.get("sharedDecisionOwner", "p1")))
		return {
			"ok": false,
			"reason": "SHARED_PHASE_ACTIVE",
			"message": "Shared Phase (%s) — Decision Owner: [%s] %s" % [phase, dec["badge"], dec["name"]],
		}

	var target_surv: Dictionary = {}
	for s in state.get("survivors", []):
		if str(s.get("id", "")) == survivor_id:
			target_surv = s
			break
	if target_surv.is_empty():
		return {"ok": false, "reason": "SURVIVOR_NOT_FOUND", "message": "Survivor not found"}

	if str(state.get("mode", "SOLO")) == "SOLO":
		return {"ok": true}

	var owner_id := str(target_surv.get("ownerPlayerId", "p1"))
	var active_id := str(state.get("activePlayerId", "p1"))
	if owner_id != active_id:
		var owner_p := get_player_info(state, owner_id)
		var active_p := get_player_info(state, active_id)
		return {
			"ok": false,
			"reason": "NOT_YOUR_SURVIVOR",
			"message": "%s belongs to [%s] %s (current turn: [%s] %s)." % [
				str(target_surv.get("name", survivor_id)),
				owner_p["badge"], owner_p["name"],
				active_p["badge"], active_p["name"]
			],
		}
	return {"ok": true}


## Ends the current player's turn.
## - Clears undo_ring (STRICT: NO cross-handoff undo!).
## - P1 -> opens Handoff Gate for P2.
## - P2 -> transitions to SHARED_ZOMBIE phase (clearly marking sharedDecisionOwner).
static func end_player_turn(state: Dictionary, undo_ring: Array) -> Dictionary:
	undo_ring.clear() # Cross-handoff undo disabled so prior player's turn cannot be corrupted

	if str(state.get("mode", "SOLO")) == "SOLO":
		state["phase"] = "SHARED_ZOMBIE"
		state["sharedDecisionOwner"] = "p1"
		state["stepLog"].append("1P -> SHARED_ZOMBIE phase")
		return {"ok": true, "nextPhase": "SHARED_ZOMBIE", "handoffGateOpen": false}

	var cur_pid := str(state.get("activePlayerId", "p1"))
	if cur_pid == "p1":
		var p2 := get_player_info(state, "p2")
		state["activePlayerId"] = "p2"
		state["handoffGateOpen"] = true
		state["handoffPrompt"] = "PASS DEVICE TO [%s] %s — Tap Start to Begin Turn" % [p2["badge"], p2["name"]]
		state["stepLog"].append("HANDOFF GATE OPEN: P1 -> [%s] %s (controls locked)" % [p2["badge"], p2["name"]])
		return {"ok": true, "nextPhase": "PLAYER", "activePlayerId": "p2", "handoffGateOpen": true}
	else:
		var dec := get_player_info(state, str(state.get("sharedDecisionOwner", "p1")))
		state["phase"] = "SHARED_ZOMBIE"
		state["handoffGateOpen"] = false
		state["handoffPrompt"] = ""
		state["stepLog"].append("SHARED PHASE (ZOMBIE/SPAWN): Decision Owner = [%s] %s" % [dec["badge"], dec["name"]])
		return {"ok": true, "nextPhase": "SHARED_ZOMBIE", "sharedDecisionOwner": dec["id"], "handoffGateOpen": false}


static func confirm_handoff_start(state: Dictionary) -> Dictionary:
	if not bool(state.get("handoffGateOpen", false)):
		return {"ok": false, "reason": "NO_HANDOFF_GATE_OPEN"}
	state["handoffGateOpen"] = false
	var act := get_player_info(state, str(state.get("activePlayerId", "p1")))
	state["stepLog"].append("HANDOFF CONFIRMED: [%s] %s turn unlocked" % [act["badge"], act["name"]])
	return {"ok": true, "activePlayerId": act["id"]}


static func finish_shared_phases_next_round(state: Dictionary, undo_ring: Array) -> Dictionary:
	undo_ring.clear()
	state["turn"] = int(state.get("turn", 1)) + 1
	state["phase"] = "PLAYER"
	for s in state.get("survivors", []):
		if not bool(s.get("eliminated", false)):
			s["ap"] = int(s.get("maxAp", 3))
			s["searchedThisTurn"] = false
	ZombieAI.clear_round_noise_tokens(state)
	if str(state.get("mode", "SOLO")) == "PASS_AND_PLAY":
		var p1 := get_player_info(state, "p1")
		state["activePlayerId"] = "p1"
		state["handoffGateOpen"] = true
		state["handoffPrompt"] = "ROUND %d — PASS DEVICE TO [%s] %s" % [int(state["turn"]), p1["badge"], p1["name"]]
		state["stepLog"].append("T%d HANDOFF GATE OPEN: [%s] %s" % [int(state["turn"]), p1["badge"], p1["name"]])
		return {"ok": true, "turn": int(state["turn"]), "handoffGateOpen": true}
	return {"ok": true, "turn": int(state["turn"]), "handoffGateOpen": false}


static func can_undo(state: Dictionary, undo_ring: Array) -> Dictionary:
	if bool(state.get("handoffGateOpen", false)):
		return {"ok": false, "reason": "HANDOFF_GATE_LOCKED"}
	if str(state.get("phase", "PLAYER")) != "PLAYER":
		return {"ok": false, "reason": "UNDO_NOT_ALLOWED_IN_SHARED_PHASE"}
	if undo_ring.is_empty():
		return {"ok": false, "reason": "CROSS_HANDOFF_UNDO_DISABLED_OR_EMPTY"}
	return {"ok": true, "availableSteps": undo_ring.size()}


static func describe_trade_confirmation(state: Dictionary, giver_idx: int, receiver_idx: int, item_name: String) -> Dictionary:
	var survs: Array = state.get("survivors", [])
	if giver_idx < 0 or giver_idx >= survs.size() or receiver_idx < 0 or receiver_idx >= survs.size():
		return {"ok": false, "reason": "INVALID_SURVIVOR"}
	var g: Dictionary = survs[giver_idx]
	var r: Dictionary = survs[receiver_idx]
	var gp := get_player_info(state, str(g.get("ownerPlayerId", "p1")))
	var rp := get_player_info(state, str(r.get("ownerPlayerId", "p1")))
	var ap := get_player_info(state, str(state.get("activePlayerId", "p1")))
	return {
		"ok": true,
		"giverOwner": gp["badge"],
		"receiverOwner": rp["badge"],
		"confirmingPlayer": ap["badge"],
		"prompt": "[%s] %s gives '%s' to [%s] %s (Confirmed by [%s] %s)" % [
			gp["badge"], str(g["name"]), item_name,
			rp["badge"], str(r["name"]),
			ap["badge"], ap["name"]
		],
	}


## Migrates legacy Step 0–5 1P save payloads cleanly without losing any data.
static func migrate_save_payload(payload: Dictionary) -> Dictionary:
	var migrated := false
	if not payload.has("mode"):
		payload["mode"] = "SOLO"
		migrated = true
	if not payload.has("activePlayerId"):
		payload["activePlayerId"] = "p1"
		migrated = true
	if not payload.has("handoffGateOpen"):
		payload["handoffGateOpen"] = false
		migrated = true
	if not payload.has("kidModeEnabled"):
		payload["kidModeEnabled"] = false
		migrated = true
	if not payload.has("handsPublic"):
		payload["handsPublic"] = true
		migrated = true
	if not payload.has("crossHandoffUndoSupported"):
		payload["crossHandoffUndoSupported"] = false
		migrated = true
	for s in payload.get("survivors", []):
		if not s.has("ownerPlayerId"):
			s["ownerPlayerId"] = "p1"
			migrated = true
	return {
		"migrated": migrated,
		"notice": "Migrated legacy 1P save to Step 6 schema (SOLO mode preserved)" if migrated else "",
		"payload": payload,
	}
