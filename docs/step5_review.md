# Zombicide Godot 4.7.2 — Step 5 驗收報告（完整一局、即時存檔與 Section C UI 整理）

- **GitHub Repo**：`https://github.com/tomatoslam-coder/zombicide-godot`
- **Branch**：`main`
- **數據版本**：`2026-12-19.fe610ed3`（Canonical Drive Snapshot `2026-12-19`）
- **測試結果（Step 0–5 全數分段列明，合計 48 / 48 PASS，0 失敗）**：
  - **Step 0 / Step 1**：**12 / 12 PASS**（[`test-results/step0_step1/step0_step1_tests.log`](test-results/step0_step1/step0_step1_tests.log)）
  - **Step 2（移動圖唔穿牆）**：**10 / 10 PASS**（[`test-results/step2/step2_movement_tests.log`](test-results/step2/step2_movement_tests.log)）
  - **Step 3（喪屍 AI＋Spawn）**：**10 / 10 PASS**（[`test-results/step3/step3_zombie_ai_tests.log`](test-results/step3/step3_zombie_ai_tests.log)）
  - **Step 4（33 關載入＋PackComposer＋Fantasy 37）**：**7 / 7 PASS**（[`test-results/step4/step4_mission_pack_tests.log`](test-results/step4/step4_mission_pack_tests.log)）
  - **Step 5（完整一局＋戰鬥／搜索／升級＋Undo＋壞檔回復）**：**9 / 9 PASS**（[`test-results/step5/step5_full_match_tests.log`](test-results/step5/step5_full_match_tests.log)）

---

## 一、 Black Plague Quest 1（`Big Game Hunting`）由開局玩到完一局流程紀錄

完整自動化重播紀錄（詳見 [`test-results/step5/step5_full_match_tests.log`](test-results/step5/step5_full_match_tests.log) `S5-9`，固定 Seed `20261220`，全程離線零網路請求）：

1. **T1 START**：開局載入 `fan_bp_q1`（4 塊實物拼接 `2R / 3V / 6R / 1V`，28 zones），4 名 BP 倖存者就位於 `2R_z_s5`，裝備牌組與 54 張 Spawn 牌組依 Seed 洗牌。
2. **T1 MOVE（防穿牆）**：`Ann` 依 `MovementGraph` 由 `2R_z_s5 → 2R_z_s4`（扣 1 AP，寫入 Undo Ring 並即時 Atomic Save）。
3. **T1 COMBAT（逐粒骰＋目標優先序）**：對 `2R_z_s4` 內 `Abomination` 施放 Damage 3 攻擊，擲出 **`rolls=[4, 6, 1]`**，成功擊殺 Abomination、`Ann` 獲得 `+5 XP`（`BLUE`），即時 Atomic Save。
4. **T1 SPAWN 階段中途模擬殺 App ＆冷重啟驗證**：
   - 抽完 Spawn Zone 1（抽中實物卡 `fan_bp_spawn_042`）後即時 Atomic Save，模擬斷電殺 App。
   - 冷重載 `user://` 存檔：位置（`2R_z_s4`）、剩餘裝備牌數、`XP=5`、`activeSpawnIndex=1`、`drawnThisPhase[0]=fan_bp_spawn_042` **100% 一致，完全無重抽 Spawn 1 卡牌**。
   - 續抽 Spawn Zone 2 並清除本回合臨時噪音標記。
5. **T2 OBJECTIVES ＆ VICTORY**：收集齊全部 `7/7` 目標 Token 並配合已擊殺 Abomination，通過 `MissionLoader.evaluate_victory()` 判定 **`MISSION VICTORY: Big Game Hunting`**，即時 Atomic Save 落盤。

---

## 二、 倖存者系統、戰鬥、搜索、即時 Save 與 Undo 驗收（9 / 9 PASS）

| 編號 | 驗收項目 | 核心實作模組 | 結果 |
| :--- | :--- | :--- | :---: |
| `S5-1` | 武器逐欄讀 JSON；`null` 數值拒用（`UNSUPPORTED_WEAPON_NULL_STAT`），Vault／魔法／Familiar／Companion／Guard 明標 `UNSUPPORTED_SYSTEM_MECHANIC` 絕不頂替 | [`../scripts/core/combat_resolver.gd`](../scripts/core/combat_resolver.gd) | ✅ PASS |
| `S5-2` | 近戰／遠程射程 min–max、LOS、Dual 雙持 2×骰數、Reload 耗彈與重裝、噪音加標記、逐粒 `diceRolls`＋`rngState` 紀錄 | `CombatResolver.resolve_attack()` | ✅ PASS |
| `S5-3` | 誤傷與官方優先目標次序：BP 遠程 `ON_MISS` 誤傷隊友（含護甲擲骰）＋命中先打 Walker 再打 Runner；S1 `PRIORITY_FIRST` 先打隊友 | `CombatResolver.resolve_attack()` | ✅ PASS |
| `S5-4` | 搜索限制（僅 `searchable` 建築、無喪屍、每回合 1 次）＋抽中 `Aaahh!!` 伏擊即時生 1 隻 Walker | [`../scripts/core/match_engine.gd`](../scripts/core/match_engine.gd) | ✅ PASS |
| `S5-5` | 8 格槽位（`2 HAND + 1 BODY + 5 BAG`）裝備／卸裝備／互換＋同格交易（1 AP，跨格拒絕） | `MatchEngine.action_swap_slots()` / `action_trade()` | ✅ PASS |
| `S5-6` | XP／危險等級（`BLUE/YELLOW/ORANGE/RED` 文字＋色碼）即時更新、黃級解鎖 `+1 Action`、橙級選技、未實作技能明標 `implemented: false` | `MatchEngine.award_xp_and_check_level()` / `choose_level_skill()` | ✅ PASS |
| `S5-7` | **Undo（上限 10 步）＋存檔同步**：回復至上一步位置／AP／牌組／XP 並同步 Atomic Save | `MatchEngine.push_undo()` / `pop_undo()` | ✅ PASS |
| `S5-8` | **寫入中斷／壞檔回復**：模擬斷電截斷主檔後自動由 `.bak` 回復並回傳 `recoveredFromBackup: true` 觸發 UI 提示 | [`../scripts/core/save_codec.gd`](../scripts/core/save_codec.gd) | ✅ PASS |
| `S5-9` | BP Quest 1 完整一局＋中途殺 App 冷重啟狀態完全一致 | `MatchEngine` + `MovementGraph` + `SpawnManager` | ✅ PASS |

---

## 三、 Section C UI 整理實機截圖（全部 `Viewport == Window`）

本段一次過執齊 C 段全部 4 項 UI 債：
1. **收窄右邊卡欄（由 260px 縮至 144px 緊湊直排，手機 844×390 預設收合）**：地圖主導，大幅減少 iPad 上下黑邊。
2. **卡圖點擊放大（靜態高對比 Lightbox，零閃爍／零震屏／零快速 zoom）**：點擊 ID／Equip／Spawn 卡即時放大至清晰可讀尺寸並附 `Close` 掣。
3. **同格多隻 Standee 防重疊**：改用整齊 2×2 網格排布＋右上角人數角標（`x4`），每隻 Standee 清晰可數。
4. **行動中角色一眼睇到**：行動者加上金色光環＋底部 **`ACT`** 文字標籤（非純色標記），頂列同步顯示 `ACT: Ann (AP 3/3) | BLUE XP:0 | Undo:0`。

### 1. BP Quest 1 — Android 手機橫屏（`Viewport 844x390 == Window 844x390`）
![Step 5 BP Q1 Mobile 844x390](screenshots/step5/step5_bp_q1_mobile_844x390.png)

### 2. BP Quest 1 — iPad 橫屏（`Viewport 1180x820 == Window 1180x820`，窄卡欄＋2×2 防重疊 Standee＋`ACT` 標記）
![Step 5 BP Q1 iPad 1180x820](screenshots/step5/step5_bp_q1_ipad_1180x820.png)

### 3. 卡圖點擊放大 Lightbox（`1180x820`，靜態無動畫暈眩，卡面文字清晰可讀）
![Step 5 Card Zoom Lightbox iPad 1180x820](screenshots/step5/step5_card_zoom_ipad_1180x820.png)

---

## 四、 缺口清單更新（嚴格透明，絕不扮做咗）
- **8 類未實作特殊喪屍（沿用 Step 3，`ZombieAI.get_behavior_profile()` 明標未實作，不當 Walker）**：`Spectral`、`Wolfz`、`Ratz`、`Crowz`、`Skinner`、`Toxic`、`Berserker`、`Seeker`。
- **明標未支援系統（`CombatResolver` 拒以普通邏輯頂替）**：`Vault`、`Magic`、`Familiar`、`Companion`、`Guard`；另任務特規（`cls_s1_m07/m08`、`fan_bp_q9`、監獄旋轉門／紫鑰匙／汽車駕駛）明標未自動化。
- **既有數據與素材缺口（詳見 [`04_gap_inventory_and_web_diff.md`](04_gap_inventory_and_web_diff.md) 與 [`../data/manifests/gap_report.json`](../data/manifests/gap_report.json)）**：未勾地圖（WD/EE/TCM/RM/AN/Western/SciFi/M2E）、263 `uncertain` / 75 `zoneId: null`、`Aaahh!!` 缺卡圖（已用 Placeholder）、`king_s_mace` 隔離於 `unclassified`、153 角色 `dashboard: null`、19 種喪屍缺 standee、426 Token `count: null`、Fantasy 特殊 Spawn 缺 `#267–284`。
- **尚未進入 Step 6**：二人同機 Pass-and-Play（架構 `ownerPlayerId` / `players[]` 已預留，待你批准 Step 6 先實作）。
