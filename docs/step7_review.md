# Zombicide Godot — Step 7 Review Report (Playtest Fixes, Core Rulebook Audit & Full Turn Loop)

> **Stop Boundary**: Step 7 ONLY (UI rewired 100% to `MatchEngine`, full Player → Zombie → Spawn → Next Round turn loop, Section D rulebook formula fixes, full-screen clean map + 7-button Action Bar + separate Status/Organize/Attack/Phase panels, single-thread Web playtest build + Step 7 Android Debug APK). **等 Frankie 再試玩** — stopped here for Frankie / Muse review; NO GH/Western/White Death/NRftW systems, NO Roguelike/random-pick, NO online/cloud sync, and Kid Mode remains **OFF**.

---

## 1. Delivery Metadata

| Field | Value |
|---|---|
| Repository | `https://github.com/tomatoslam-coder/zombicide-godot` |
| Branch | `main` |
| Data Version | `2026-12-19.fe610ed3` (`data/data_version.json`) |
| Godot Version | `4.7.2-stable` (`ed1daf0bf`) |
| **Web Playtest URL (GitHub Pages)** | `https://tomatoslam-coder.github.io/zombicide-godot/play/` |
| **Android Debug APK (Google Drive)** | `https://drive.google.com/file/d/1KxQoSZp3q2dPt8lm_FnHfMKSTvNkwQGM/view?usp=drivesdk` (`zombicide_step7_debug.apk`, `67 MB`, SHA-256 `c4b51db4712f672c4db1c52bfa6d783e0265b7070b4e14e7a4c45c7718e5779d`, `minSdk 24` / `targetSdk 36`, v2+v3 verified) |
| Offline Purity | 100% offline PCK (`0` runtime network calls; Web build is a static playtest channel sharing identical core/UI code) |
| Kid Mode | **OFF** (`kidModeEnabled = false`) |

---

## 2. Root Cause Audit & Fixes (Every P0 Bug Documented — Red Before Fix → Green After Fix)

Pre-fix reproduction log (`6 FAIL-RED` → `7 PASS / 0 FAIL-RED` after fix):
- Before fix: [step7_repro_before_fix.log](test-results/step7/step7_repro_before_fix.log)
- After fix: [step7_repro_after_fix.log](test-results/step7/step7_repro_after_fix.log)

| # | Symptom (Frankie Playtest / Muse Audit) | Exact Root Cause | Step 7 Fix |
|---|---|---|---|
| **A / C** | 4 survivors moved together; shared AP; UI disconnected from engine | `tactical_board.gd` never called `MatchEngine.create_new_match()`; `board_canvas.gd` stored one scalar `active_survivor_zone` and drew all 4 standees at that same zone; `_ap_left` was one shared int | Rewired `tactical_board.gd` & `board_canvas.gd` to read/write **exclusively** via `MatchEngine` (`create_new_match`, `select_active_survivor`, `action_move`, `action_end_survivor_turn`). Each survivor now has independent `zoneId`, `ap`, `maxAp`, `actedDone`, `hp`, `xp`, `slots`, `skills`. |
| **I1** | Cannot open any doors; building spawn never triggered; Undo missed doors | No `Open Door` button in UI; no `MatchEngine.action_open_door()`; `board_canvas.gd` drew static setup tokens instead of live `graph.edges`; `open_door()` lacked `openedBuildings` anti-duplicate guard; `push_undo`/`pop_undo` did not serialize `doorStates` | Added `BtnOpenDoor` (`開門 Door`) + `MatchEngine.action_open_door()` checking adjacent `DOOR_CLOSED`, 1 AP, weapon `door_open` rules (incl. `requires_roll` & `noisy`), `openedBuildings` anti-duplicate spawn guard, dynamic `DOOR`/`OPEN` map rendering, and `doorStates` in Save/Undo. |
| **I2** | Opening gave `Bag of Rice` (S1) / `Apples` (BP) instead of rulebook gear; max 4 survivors | `tactical_board.gd:_populate_real_cards()` grabbed the alphabetically first equipment item with art (`bag_of_rice` in S1, `apples` in BP) and displayed it in the right drawer; `create_new_match()` capped survivors at 4 and left slots `null` | Removed `_populate_real_cards()` and permanent right drawer. Implemented `_deal_starting_equipment()` (S1 Tutorial = `Pan` + `Pistol` on top of deck; S1 standard = 1 `Pistol` + `Pan`; BP = finite starting weapons removed from deck, logged in `startingEquipmentLog`). Raised mission roster support to 6 survivors. |
| **I3** | Spawn Card #01 displayed on screen at match start | `_populate_real_cards()` unconditionally loaded `spawn_cards[0]` into `tex_spawn_card` on mission open | Removed pre-display logic completely. `lastDrawnSpawnCard` starts `null`; top bar shows only remaining count (`Spawn: 54 (棄:0)`). Spawn card face displays **only** upon actual draw (Open Door / Aaahh!! / Spawn Phase). |
| **B** | Solo 1P had no End Turn; Zombie/Spawn phases had no execution loop; 1 dead = defeat | `BtnEndTurn` was hidden in 1P and `_on_end_turn()` returned early if not 2P; `ZombieAI` lacked a full activation loop; `SpawnManager` returned events without placing zombies; `check_match_end()` returned `DEFEAT` on any single death | `BtnEnd` (`結束 End`) works in both 1P and 2P; added `ZombieAI.run_zombie_phase()` (real armor d6 roll, Runner 2 actions, Necromancer flee), `MatchEngine.execute_zombie_phase()`, `execute_spawn_phase()` (places real zombies, Double Spawn wrap-around, Extra Activation), `advance_next_round()`, and default all-dead defeat rule. |
| **D** | Rulebook formula bugs (leaving zombie AP, FF damage, S1/BP priority, Melee alloc, LOS, Organize AP, Search reshuffle, Skill queue) | `compute_reachable()` ignored zombies; FF dealt hardcoded `+1`; S1 capped FF at 1/ally; BP forced Fatty before Abomination; Melee used ranged priority; LOS allowed diagonals; `action_swap_slots()` was free; empty search deck errored; Blue→Red overwrote Orange choice | Fixed all 12 Section D formulas across `movement_graph.gd`, `combat_resolver.gd`, `zombie_ai.gd`, and `match_engine.gd`. |
| **E / F** | Tiny map with giant black bars; cyan/orange borders covering clean tiles; tiny text; permanent right card strip | `board_canvas.gd` defaulted `_show_zones = true` and used strict `min(fit_w, fit_h)` shrinking vertical maps; right `CardDrawer` & debug footer consumed screen space | Default `_show_zones = false` (clean tiles; debug grid toggle in `設定`). Auto-fill camera centers on active survivor + pinch/drag + `-/+/全圖`. Removed right drawer & debug footer; added 7-button bottom Action Bar (`<=52px`, `>=14px` text) + left Survivor Strip + on-demand Status/Organize/Attack/Phase/Info overlays. |

### Note on 2.5D Perspective (Section F.3) & Map Tile Audit (Section F.1)
- **Planar Auto-Fill vs 2.5D Tilt**: We kept planar top-down auto-fill so canonical polygon hit-testing (including polygon holes) remains **100.0% pixel-exact (`0 px` Y-axis tap drift)** on both `844×390` phones and `1180×820` iPads without risking mis-taps on tight rooms.
- **Map Tile Manifest Audit**: All 18 Classic S1 (`assets/packs/cls_s1/maps/*.webp`) and 18 Black Plague (`assets/packs/fan_bp/maps/*.webp`) map textures are verified clean source tiles with zero baked zone borders; the borders seen previously were 100% programmatic (`_show_zones = true` in `board_canvas.gd`), now `false` by default.

### LOS Rulebook Test Matrix (Section D.8)
| Case | Expected | Result |
|---|---|---|
| Same zone (`a -> a`) | `true` | `true` |
| Direct open edge (`a -> b`) | `true` | `true` |
| Straight rectilinear corridor (`(0,0) -> (1,0) -> (2,0)`) | `true` | `true` |
| Diagonal / L-turn corner (`(0,0) -> (1,1)`) | `false` | `false` |
| Wall / Thick Wall / Closed Door / Hedge | `false` | `false` |
| Through-building (`Building -> Building` non-adjacent or `Street -> Building -> Street`) | `false` | `false` |

*(Approximation note: rectilinear axis alignment uses `0.25` tile-unit centroid perpendicular tolerance to accommodate irregular hand-traced polygon centroids on real Zombicide tiles.)*

---

## 3. Automated Headless Test Results (Step 0–7 Separated — **66/66 PASS**)

*(Legacy test updates per Section I: updated `tests/run_step5_tests.gd` `S5-5` to reflect the rulebook fix where `action_swap_slots` costs 1 AP and `s2` starts with rulebook starting gear in `hand1`; updated `tests/run_step6_tests.gd` `_build_bp_q1_state()` to pass `survivor_count = 4` explicitly now that standard missions default to 6 survivors.)*

| Suite | Command | Result | Log |
|---|---|---|---|
| **Step 0–1 (Save/RNG/Manifests/Offline)** | `godot --headless --path . --script res://tests/run_tests.gd` | **12 passed, 0 failed** | [step0_1_regression.log](test-results/step7/step0_1_regression.log) |
| **Step 2 (MovementGraph/Terrain/Stitch)** | `godot --headless --path . --script res://tests/run_step2_tests.gd` | **10 passed, 0 failed** | [step2_regression.log](test-results/step7/step2_regression.log) |
| **Step 3 (ZombieAI/SpawnManager)** | `godot --headless --path . --script res://tests/run_step3_tests.gd` | **10 passed, 0 failed** | [step3_regression.log](test-results/step7/step3_regression.log) |
| **Step 4 (33 Missions/PackComposer)** | `godot --headless --path . --script res://tests/run_step4_tests.gd` | **7 passed, 0 failed** | [step4_regression.log](test-results/step7/step4_regression.log) |
| **Step 5 (Combat/Full Match/Undo/Bak)** | `godot --headless --path . --script res://tests/run_step5_tests.gd` | **9 passed, 0 failed** | [step5_regression.log](test-results/step7/step5_regression.log) |
| **Step 6 (2P Pass-and-Play + 1P Reg)** | `godot --headless --path . --script res://tests/run_step6_tests.gd` | **8 passed, 0 failed** | [step6_regression.log](test-results/step7/step6_regression.log) |
| **Step 7 (Rulebook Fixes + Turn 1→2)** | `godot --headless --path . --script res://tests/run_step7_tests.gd` | **10 passed, 0 failed** | [step7_comprehensive_tests.log](test-results/step7/step7_comprehensive_tests.log) |
| **Total** | — | **66 passed, 0 failed** | — |

---

## 4. Verification Screenshots (All `Viewport == Window`)

1. **Mobile `844×390` — S1 Tutorial Opening**: Proves full-screen clean map (no black bars, no zone borders), rulebook starting gear (`Pan`, 0 Bag of Rice), no undrawn Spawn Card (`Spawn: 42 (棄:0)`), 7-button Action Bar, left Survivor Strip with independent AP.  
   ![S1 Tutorial Mobile Start](screenshots/step7/step7_s1_tutorial_start_mobile_844x390.png)

2. **Mobile `844×390` — Move Preview with Leaving Zombie `+1 AP` Cost**: Proves leaving a zone containing 1 zombie (`Z x1`) costs `2 AP` (`1 + 1`) and clearly displays the reason.  
   ![Move Zombie Cost](screenshots/step7/step7_move_zombie_cost_mobile_844x390.png)

3. **Mobile `844×390` — Open Door (Before)**: Proves standing next to closed door highlights yellow `DOOR` and shows large inline `確認開門 (扣 1 AP)` button.  
   ![Open Door Before](screenshots/step7/step7_open_door_before_mobile_844x390.png)

4. **Mobile `844×390` — Open Door (After Building Per-Room Spawn)**: Proves door opens, triggers per-room building spawn, and displays freshly drawn Spawn Card (`#12 Runner x1`) with room-by-room spawn log.  
   ![Open Door After Spawn](screenshots/step7/step7_open_door_after_spawn_mobile_844x390.png)

5. **Mobile `844×390` — Separate Character Status Panel**: Proves permanent right drawer is gone; tapping survivor opens 8-slot BP panel (`2 HAND + 1 BODY + 5 BAG`), real ID card, XP/AP/HP, and Skills.  
   ![Status Panel](screenshots/step7/step7_status_panel_mobile_844x390.png)

6. **Mobile `844×390` — Organize & Trade Panel (`0 AP` View / `1 AP` Commit)**: Proves 0 AP inspection vs 1 AP swap/trade with 3-column wrapped teammate buttons (zero horizontal overflow).  
   ![Organize Panel](screenshots/step7/step7_organize_panel_mobile_844x390.png)

7. **Mobile `844×390` — Zombie Phase Execution Log**: Proves real Zombie Phase activation loop runs after all survivors end turn.  
   ![Zombie Phase](screenshots/step7/step7_zombie_phase_mobile_844x390.png)

8. **Mobile `844×390` — Spawn Phase Card Draw**: Proves real Spawn Phase draws card, places zombies on board, and updates remaining deck & discard counts.  
   ![Spawn Phase](screenshots/step7/step7_spawn_phase_mobile_844x390.png)

9. **iPad `1180×820` — BP Quest 1 Opening (6 Survivors)**: Proves 6-survivor mission support, clean full-screen map, rulebook starting weapons (`Dagger/Hammer/Axe/Sword`), no undrawn Spawn Card.  
   ![iPad Start](screenshots/step7/step7_ipad_start_1180x820.png)

10. **iPad `1180×820` — 2P Pass-and-Play Handoff Gate Regression**: Proves Step 6 2P Handoff Gate remains 100% intact.  
    ![iPad 2P Handoff](screenshots/step7/step7_ipad_2p_handoff_1180x820.png)

11. **Mobile `844×390` — 9-Tile Large Map (`cls_s1_m01` City Blocks) Full Fit**: Proves `全圖` fits all 9 tiles cleanly.  
    ![Big Map Fit](screenshots/step7/step7_bigmap_fit_mobile_844x390.png)

12. **Mobile `844×390` — 9-Tile Large Map Zoomed-In**: Proves zoom + left Survivor Strip make all 6 standees and zones easily tappable on mobile.  
    ![Big Map Zoom](screenshots/step7/step7_bigmap_zoom_mobile_844x390.png)

---

## 5. Web Export Technical Notes & Android/iPad Build Status

### Godot Web Export (`docs/play/` on GitHub Pages)
- **Live URL**: `https://tomatoslam-coder.github.io/zombicide-godot/play/`
- **Thread Mode**: **Single-threaded (`variant/thread_support=false`)** — requires **ZERO COOP/COEP headers**, works directly on standard GitHub Pages in mobile Chrome / Safari.
- **Payload Size**: `index.wasm` (`38 MB`) + `index.pck` (`42 MB`) = `~80 MB` initial load (cached by browser after first visit; identical Godot core & UI code to APK).
- **Save Storage on Web**: Godot `user://` maps automatically to browser **IndexedDB** (persists across page refresh on the same browser; clearing site data wipes IndexedDB).
- **Offline Rule Unchanged**: APK / iPad builds remain 100% offline PCK with zero runtime network requests.

### Android Debug APK (Milestone Build)
- **File**: `zombicide_step7_debug.apk` (uploaded to Google Drive `03_AG_Reports_進度與驗收交接`; excluded from Git)
- **Download**: `https://drive.google.com/file/d/1KxQoSZp3q2dPt8lm_FnHfMKSTvNkwQGM/view?usp=drivesdk`
- **Size / SHA-256**: `67 MB` / `c4b51db4712f672c4db1c52bfa6d783e0265b7070b4e14e7a4c45c7718e5779d`
- **Signing / SDK**: APK Signature Scheme v2 + v3 verified (`apksigner verify`), `minSdk 24 (Android 7.0)` / `targetSdk 36`.

### iPad / iOS Signing Division
- Requires Frankie's MacBook M1 + Xcode (`git pull origin main` → Godot 4.7.2 Export iOS Xcode project → set Signing Team locally without committing certs/Apple ID → USB install on iPad).

---

## 6. Transparent Gap List (Unimplemented / Null / Uncertain)
- **8 Special Zombies**: `Spectral`, `Wolfz`, `Ratz`, `Crowz`, `Skinner`, `Toxic`, `Berserker`, `Seeker` remain flagged `UNIMPLEMENTED_ZOMBIE_BEHAVIOR:*`.
- **Unimplemented Mechanics**: `Vault`, `Magic`, `Familiar`, `Companion`, `Guard` remain flagged unsupported (BP Magic weapons clearly rejected with reason if tapped).
- **Classic S1 Equipment Manifest Gap**: `fire_axe` and `crowbar` are not present in the 62-card `cls_s1` equipment manifest (S1 Tutorial/standard missions deal verified `Pan` / `Pistol` without inventing fake art).
- **Missing Art / Unclassified / Null**: `Aaahh!!` & `Aaahh!! Orc Walker` use `MISSING ART` placeholder; `King's Mace` excluded from all decks; 157 character `dashboard` fields remain `null` (custom 8-slot/5-slot layout); 263 `uncertain` & 75 `zoneId: null` tokens remain marked; S2 special rules (rotating doors/purple keys/cars) remain flagged unautomated.

---

## 7. Frankie 再試玩清單（等 Frankie 再試玩）

1. 開 Web 連結（`https://tomatoslam-coder.github.io/zombicide-godot/play/`）或裝 Step 7 APK，確認開局地圖填滿、冇青／橙框線、字夠大睇得明。
2. 睇開局初始裝備：S1 Tutorial 全員拎 `Pan`（冇 `Bag of Rice`）、BP 拎武器（冇 `Apples`），且畫面冇屍群卡（只見牌組剩餘張數）。
3. 逐個角色郁：郁 Amy 時 Doug/Josh/Ned 唔會跟住郁、AP 各自獨立扣；離開有喪屍格會顯示額外 `+1 AP/隻`。
4. 測試底部七掣：**移動 Move／攻擊 Attack／搜索 Search／噪音 Noise／開門 Door／整理 Gear／結束 End**；企門邊開門觸發建築逐間房 Spawn，再開同一建築第二道門唔會重生。
5. 㩒左側角色列開狀態面板：見到大圖 ID 卡、真實背包槽位與技能；整理檢視 `0 AP` 唔扣、換裝／交易先扣 `1 AP`。
6. 全部角色㩒 **結束 End** → 睇喪屍階段真行真打 → Spawn 階段真抽卡放怪 → 進入第 2 回合 AP 重置、噪音清除。
7. 中途閂 App 或 refresh Web 版再開，確認狀態、門狀態與牌組完全一致唔重抽。
8. 以上全部確認順手後通知批准下一步！

**等 Frankie 再試玩。**
