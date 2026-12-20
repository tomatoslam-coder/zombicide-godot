extends Node
## GameState Autoload — holds active match state, player ownership mapping (reserved for 2P pass-and-play),
## RNG seed/state, and undo snapshot ring. Step 0 skeleton (no gameplay rules yet).

const MAX_UNDO_STEPS := 10

var current_state: Dictionary = {
	"mode": "SOLO",
	"activePlayerId": "p1",
	"players": [
		{"id": "p1", "name": "Player 1", "survivorIds": []}
	],
	"rngSeed": 0,
	"rngState": 0,
	"turn": 0,
	"phase": "IDLE"
}
var undo_ring: Array[Dictionary] = []


func push_undo_snapshot(snapshot: Dictionary) -> void:
	undo_ring.append(snapshot.duplicate(true))
	while undo_ring.size() > MAX_UNDO_STEPS:
		undo_ring.pop_front()
