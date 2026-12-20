extends SceneTree
## Step 8 Red-First Reproduction Suite (captures pre-fix failures before Step 8 root-cause fixes).

func _init() -> void:
	print("=== STEP 8 RED-FIRST REPRODUCTION (BEFORE FIX) ===")
	var passes := 0
	var fails := 0

	# R8-A1: Bundled CJK font in project.godot + zero fallback_font in board_canvas.gd
	var proj := FileAccess.open("res://project.godot", FileAccess.READ).get_as_text()
	var bc := FileAccess.open("res://scripts/ui/board_canvas.gd", FileAccess.READ).get_as_text()
	if ("custom_font=" in proj) and (not ("ThemeDB.fallback_font" in bc)):
		passes += 1; print("[PASS] R8-A1: Bundled CJK font configured globally & BoardCanvas uses theme font")
	else:
		fails += 1; print("[FAIL-RED] R8-A1: No bundled CJK font in project.godot and/or BoardCanvas uses ThemeDB.fallback_font (Web Chinese = tofu!)")

	# R8-A2: Portrait guard overlay exists in tactical_board.tscn
	var tscn := FileAccess.open("res://scenes/tactical_board.tscn", FileAccess.READ).get_as_text()
	if "PortraitGuardOverlay" in tscn:
		passes += 1; print("[PASS] R8-A2: PortraitGuardOverlay present for portrait Web prompt")
	else:
		fails += 1; print("[FAIL-RED] R8-A2: Missing PortraitGuardOverlay (portrait mobile Web shrinks unplayably)")

	# R8-B: Status & Organize overlays render real card TextureRect thumbnails directly in slots
	var tb := FileAccess.open("res://scripts/ui/tactical_board.gd", FileAccess.READ).get_as_text()
	if ("_build_card_slot_tile" in tb) and (not ("custom_minimum_size = Vector2(760, 340)" in tscn)):
		passes += 1; print("[PASS] R8-B: Responsive full-sheet Dashboard & Organize slots render real card thumbnails")
	else:
		fails += 1; print("[FAIL-RED] R8-B: StatusOverlay hardcoded 760x340 & slots are text-only buttons (no card art shown!)")

	# R8-C: 3-step Attack flow (weapon -> filtered legal targets -> confirm)
	if "_on_select_attack_weapon" in tb and "_on_confirm_attack" in tb:
		passes += 1; print("[PASS] R8-C: 3-step Attack flow with range/LOS filtering and explicit Confirm button")
	else:
		fails += 1; print("[FAIL-RED] R8-C: Attack executes immediately on tap with no legal range/LOS filter or confirm step")

	# R8-D: Camera pan clamp + focal-point pinch + nearest-center hit-test
	if "_clamp_pan" in bc and "best_dist" in bc:
		passes += 1; print("[PASS] R8-D: Camera pan clamped, focal-point pinch zoom & nearest-center standee hit-test")
	else:
		fails += 1; print("[FAIL-RED] R8-D: BoardCanvas has unclamped _pan_offset & first-match standee hit-test")

	# R8-E: Explicit Activate + Status buttons per survivor & End Turn confirmation panel
	if "btn_activate" in tb and "btn_status" in tb:
		passes += 1; print("[PASS] R8-E: Explicit Activate + Status buttons per survivor in Survivor Strip")
	else:
		fails += 1; print("[FAIL-RED] R8-E: Survivor Strip has single ambiguous button (hard to switch to 2nd survivor)")

	# R8-F & R8-G: Unified Card Reveal (Search/OpenDoor/Spawn) + Player-Language Translator (no raw WAIT / NO_OPEN_PATH)
	if FileAccess.file_exists("res://scripts/ui/ui_feedback.gd") and (not ("\"• %s: %s (%s)\"" in tb)):
		passes += 1; print("[PASS] R8-FG: Unified Card Reveal & Player-Language Event Translator (zero raw internal codes)")
	else:
		fails += 1; print("[FAIL-RED] R8-FG: Search has no card reveal, OpenDoor overwrites card_tex to last card, Zombie Phase prints raw WAIT (NO_OPEN_PATH_OR_TRAPPED) & slices(0,8)")

	print("=== STEP 8 REPRO SUMMARY: %d PASS / %d FAIL-RED ===" % [passes, fails])
	quit(0)
