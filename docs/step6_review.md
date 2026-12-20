# Zombicide Godot — Step 6 Review Report (Two-Player Pass-and-Play)

> **Stop Boundary**: Step 6 ONLY (Two-Player Pass-and-Play on single iPad + Android 1P Solo regression). Stopped here for Frankie / Muse review before any next step. No GH/Western/White Death systems, no Roguelike/random-pick, no online/cloud sync, and Kid Mode remains strictly **OFF**.

---

## 1. Delivery Metadata

| Field | Value |
|---|---|
| Repository | `https://github.com/tomatoslam-coder/zombicide-godot` |
| Branch | `main` |
| Data Version | `2026-12-19.fe610ed3` (`data/data_version.json`) |
| Godot Version | `4.7.2-stable` (`ed1daf0bf`) |
| Offline Purity | 100% offline PCK (`0` network/HTTP/WebSocket/ENet calls) |
| Kid Mode | **OFF** (`kidModeEnabled = false`, no rule/difficulty modifications active) |
| Hands / Equipment Visibility | **Public** (`handsPublic = true`, co-op default; no hidden-hand lock screen) |

---

## 2. What Was Built & Changed

1. **Core Pass-and-Play Controller (`scripts/core/pass_and_play.gd`)** — pure `RefCounted`, zero `Node` dependency:
   - `validate_2p_assignment()` & `configure_2p_match()`: arbitrary per-survivor split (e.g. `2+2`, `3+1`, `4+2`; minimum 1 survivor per player; **never hardcoded 3+3**), persisted directly in atomic save.
   - `can_control_survivor()`: enforces `HANDOFF_GATE_LOCKED`, `SHARED_PHASE_ACTIVE` (explicitly naming `sharedDecisionOwner`), and `NOT_YOUR_SURVIVOR` (with `[P1]`/`[P2]` badge + player name message).
   - `end_player_turn()`, `confirm_handoff_start()`, `finish_shared_phases_next_round()`: deterministic turn cycle `P1 -> Handoff Gate (P2) -> P2 -> Shared Zombie/Spawn -> Round N+1 Handoff Gate (P1)`, clearing `undo_ring` across handoffs.
   - `can_undo()`: strict turn-only undo boundary (`crossHandoffUndoSupported = false`; cross-handoff undo strictly blocked with `CROSS_HANDOFF_UNDO_DISABLED_OR_EMPTY`).
   - `describe_trade_confirmation()`: explicitly names giver `[P1/P2]`, receiver `[P1/P2]`, item, and confirming player.
   - `migrate_save_payload()`: backward-compatible migration for legacy Step 0–5 1P saves (preserves `SOLO` mode and shows migration notice).
2. **Multi-Cue 2P Standee & Board UI (`scripts/ui/board_canvas.gd`, `scenes/tactical_board.tscn`, `scripts/ui/tactical_board.gd`)**:
   - **Never color-only**: every standee in 2P mode displays owner ring color (`#38BDF8` sky blue for P1, `#F472B6` coral pink for P2) **plus** explicit `P1` / `P2` badge (`P1 ACT` / `P2 ACT` on active survivor), synchronized with Top Bar, Card Drawer header (`[P2] Player 2 Cards (Public)`), and Bottom Action Bar.
   - **`Assign2POverlay`**: arbitrary per-survivor P1/P2 assignment with live validation (`min 1 each`).
   - **`HandoffGateOverlay`**: full-screen static lock (`mouse_filter = STOP`), huge `PASS DEVICE TO: [P2] Player 2` prompt, explicit undo boundary notice, and 56px `TAP TO START` button — **zero flashing, screen shake, or fast zoom**.
   - **Shared Phase Ownership**: explicit `SHARED PHASE (SHARED_ZOMBIE) — Decision Owner: [P1] Player 1 | Survivor controls locked` banner.
   - **1P Solo Regression Purity**: when `mode == "SOLO"` (default), all 2P buttons/overlays stay hidden and Android `844×390` layout is identical to Step 5.
3. **Main Menu Mode Selector (`scenes/main_menu.tscn`, `scripts/ui/main_menu.gd`)**:
   - Added compact `Mode: 1P Solo / 2P Pass-and-Play` toggle button in `HeaderBar` and legacy 1P save migration on resume.

---

## 3. Automated Headless Test Results (Step 0–6 Separated — 56/56 PASS)

| Suite | Command | Result | Log |
|---|---|---|---|
| **Step 0–1 (Save/RNG/Manifests/Offline)** | `godot --headless --path . --script res://tests/run_tests.gd` | **12 passed, 0 failed** | [step0_1_regression.log](test-results/step6/step0_1_regression.log) |
| **Step 2 (MovementGraph/Terrain/Stitch)** | `godot --headless --path . --script res://tests/run_step2_tests.gd` | **10 passed, 0 failed** | [step2_regression.log](test-results/step6/step2_regression.log) |
| **Step 3 (ZombieAI/SpawnManager)** | `godot --headless --path . --script res://tests/run_step3_tests.gd` | **10 passed, 0 failed** | [step3_regression.log](test-results/step6/step3_regression.log) |
| **Step 4 (33 Missions/PackComposer)** | `godot --headless --path . --script res://tests/run_step4_tests.gd` | **7 passed, 0 failed** | [step4_regression.log](test-results/step6/step4_regression.log) |
| **Step 5 (Combat/Full Match/Undo/Bak)** | `godot --headless --path . --script res://tests/run_step5_tests.gd` | **9 passed, 0 failed** | [step5_regression.log](test-results/step6/step5_regression.log) |
| **Step 6 (2P Pass-and-Play + 1P Reg)** | `godot --headless --path . --script res://tests/run_step6_tests.gd` | **8 passed, 0 failed** | [step6_pass_and_play_tests.log](test-results/step6/step6_pass_and_play_tests.log) |
| **Total** | — | **56 passed, 0 failed** | — |

### Step 6 Test Breakdown (`S6-1` to `S6-8`)
- `S6-1`: Arbitrary 2P split (`2+2`, `3+1`, `4+2` accepted; `4+0` rejected), `handsPublic=true`, `kidModeEnabled=false`, `crossHandoffUndoSupported=false`.
- `S6-2`: Mis-tap & ownership lock (`NOT_YOUR_SURVIVOR`, `HANDOFF_GATE_LOCKED`, `SHARED_PHASE_ACTIVE` with explicit `[P1]` decision owner).
- `S6-3`: Full 2P half-match handoff cycle (`P1 -> Handoff Gate -> P2 -> Shared Zombie/Spawn -> Round 2 Handoff Gate -> P1`) with multi-cue `P1`/`P2` + color + name.
- `S6-4`: 3-point atomic save & cold reload (pre-handoff, while `handoffGateOpen == true`, and mid-Shared Spawn Phase) — never skips handoff, never redraws already-drawn spawn card, never reverts to 1P.
- `S6-5`: Undo boundary — same-turn undo works; gate-open and cross-handoff undo strictly blocked.
- `S6-6`: Trade confirmation explicitly states giver `[P1]`, receiver `[P2]`, item, and confirming player.
- `S6-7`: Legacy Step 0–5 1P save migrates cleanly to `SOLO` with user notice and zero breakage.
- `S6-8`: 100% offline purity (`0` network/online APIs in Step 6 scripts) & Kid Mode OFF.

---

## 4. Verification Screenshots (iPad `1180×820` 2P Sequence + Android `844×390` 1P Regression)

All screenshots verified with `Viewport == Window` (`1:1` native scaling, zero clipping, zero emoji):

1. **iPad `1180×820` — 2P Arbitrary Survivor Assignment (`3+1` split, Kid Mode OFF, Hands Public)**  
   ![iPad 2P Assign](screenshots/step6/step6_2p_assign_ipad_1180x820.png)

2. **iPad `1180×820` — Full-Screen Static Handoff Gate (Board & Actions Locked for `[P2] Player 2`)**  
   ![iPad 2P Handoff Gate](screenshots/step6/step6_2p_handoff_gate_ipad_1180x820.png)

3. **iPad `1180×820` — `[P2] Player 2` Active Turn (Multi-Cue `P1`/`P2` Standee Badges + Top Bar + Card Drawer + Action Bar)**  
   ![iPad 2P P2 Turn](screenshots/step6/step6_2p_p2_turn_ipad_1180x820.png)

4. **iPad `1180×820` — Shared Zombie/Spawn Phase (Explicit Decision Owner `[P1] Player 1`, Survivor Controls Locked)**  
   ![iPad 2P Shared Phase](screenshots/step6/step6_2p_shared_phase_ipad_1180x820.png)

5. **Android `844×390` — 1P Solo Regression Proof (Unchanged Step 5 Layout, `Viewport 844x390 == Window 844x390`)**  
   ![Android 1P Regression](screenshots/step6/step6_1p_regression_mobile_844x390.png)

---

## 5. Transparent Gap List (Unimplemented / Null / Uncertain — Zero Guessing)

- **8 Special Zombie Behaviors (`UNIMPLEMENTED_ZOMBIE_BEHAVIOR:*`)**: `Spectral`, `Wolfz`, `Ratz`, `Crowz`, `Skinner`, `Toxic`, `Berserker`, `Seeker` remain explicitly flagged unimplemented (never silently treated as Walkers).
- **Unimplemented Mechanics**: `Vault`, `Magic`, `Familiar`, `Companion`, `Guard` remain explicitly flagged unsupported.
- **Missing Card Art (Placeholder Only)**: `Aaahh!!` and `Aaahh!! Orc Walker` display explicit `MISSING ART` placeholder (no AI art or borrowed art).
- **Unclassified Card**: `King's Mace` excluded from all decks until canonical pack is confirmed.
- **Character Dashboards**: all 157 character `dashboard` fields are `null` (using custom `2 HAND + 1 BODY + 5 BAG + 3 HP` layout; never guessed).
- **Mission Setup Tokens**: across 33 missions (`cls_s1` 11, `cls_s2` 11, `fan_bp` 11), `263` tokens remain marked `uncertain` (`?`) and `75` remain `zoneId: null` (`NULL` badge) — displayed transparently, never deleted or guessed.
- **Kid Mode**: architecture has `kidModeEnabled` boolean defaulting to `false`; **zero rule/difficulty changes implemented or active** until Frankie specifies and approves exact rules.

---

## 6. Android & iPad Build Status + Signing Division

### Android Build (Verified in Linux VM)
- **File**: `build/zombicide_step6_debug.apk` (excluded from Git via `.gitignore`; never committed)
- **Size**: `67 MB`
- **SHA-256**: `2cd07c707d4f5036078b46645538d13298e54904fd6d283d95abb46af866c340`
- **Signature**: `apksigner verify --verbose` -> **PASS** (APK Signature Scheme v2 + v3, 1 signer)
- **Android SDK**: `minSdk 24 (Android 7.0)` / `targetSdk 36`

### iPad / iOS Build & MacBook M1 Xcode Signing Division
- **Completed in Linux VM**: Godot 4.7.2 project (`project.godot`), all offline PCK assets, 2P Pass-and-Play UI (`1180×820` verified), and atomic `user://` save storage (`Application Support` on iOS).
- **Requires Frankie's MacBook M1 + Xcode**:
  1. `git pull origin main` in `zombicide-godot`.
  2. Open in Godot 4.7.2 on macOS -> `Project -> Export -> iOS` (export Xcode project, **do not commit certificates or Apple ID**).
  3. Open `.xcodeproj` in Xcode -> set Bundle Identifier & Signing Team (Apple Developer / Personal Team) -> connect iPad via USB -> `Run (Cmd+R)`.
  4. **Overwrite Install Save Preservation Check**: play 1 turn in 2P mode until Handoff Gate opens -> kill app -> reinstall over existing app from Xcode with the same Bundle ID -> launch app -> verify `Resume [2P] fan_bp_q1` restores exact Handoff Gate state and survivor ownership from `user://`.
