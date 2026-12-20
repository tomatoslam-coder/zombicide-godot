# Zombicide Godot 4.7.2 — Step 4 驗收報告（33 關 Mission 載入＋PackComposer 套裝合併＋選角）

- **GitHub Repo**：`https://github.com/tomatoslam-coder/zombicide-godot`
- **Branch**：`main`
- **數據版本**：`2026-12-19.fe610ed3`（Canonical Drive Snapshot `2026-12-19`）
- **測試結果（各段分開列明）**：
  - **Step 0 / Step 1**：**12 / 12 PASS**（[`test-results/step0_step1/step0_step1_tests.log`](test-results/step0_step1/step0_step1_tests.log)）
  - **Step 2（移動圖唔穿牆）**：**10 / 10 PASS**（[`test-results/step2/step2_movement_tests.log`](test-results/step2/step2_movement_tests.log)）
  - **Step 3（喪屍 AI＋Spawn）**：**10 / 10 PASS**（[`test-results/step3/step3_zombie_ai_tests.log`](test-results/step3/step3_zombie_ai_tests.log)）
  - **Step 4（33 關載入＋BP+WB 合併＋Fantasy 37 選角＋勝負條件）**：**7 / 7 PASS**（[`test-results/step4/step4_mission_pack_tests.log`](test-results/step4/step4_mission_pack_tests.log)）

---

## 一、 33 個 Rulebook Mission 逐關載入報告（S1 11 ＋ S2 11 ＋ BP 11）

- **總計**：**33 / 33 載入成功（0 跳過）**，Setup Tokens 總數 **819**（其中 **`263` 個 `uncertain`**、**`75` 個 `zoneId: null`**，全部原樣保留並於棋盤標記，絕不猜位置或刪走）。
- 完整 33 關逐行 log 見 [`test-results/step4/step4_mission_pack_tests.log`](test-results/step4/step4_mission_pack_tests.log)：

| 編號 | 任務名稱 | 狀態 | Tiles / Zones | Tokens (Unc / Null) | 解析勝負條件（跟 JSON） |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `cls_s1_m00` | Tutorial | ✅ OK | 2 / 17 | 7 (0 / 0) | `COLLECT_OBJECTIVES` |
| `cls_s1_m01` | City Blocks | ✅ OK | 9 / 73 | 22 (4 / 4) | `COLLECT_OBJECTIVES`, `REACH_EXIT` |
| `cls_s1_m02` | Y-Zone | ✅ OK | 9 / 67 | 17 (4 / 4) | `REACH_EXIT` |
| `cls_s1_m03` | The 24hrs Race of Zombicity | ✅ OK | 9 / 70 | 24 (7 / 7) | `SURVIVE_OR_LEVEL_GOAL` |
| `cls_s1_m04` | Drive-By Shooting | ✅ OK | 8 / 63 | 25 (8 / 8) | `COLLECT_OBJECTIVES` |
| `cls_s1_m05` | Big W | ✅ OK | 9 / 73 | 21 (4 / 4) | `COLLECT_OBJECTIVES` |
| `cls_s1_m06` | The Escape | ✅ OK | 6 / 45 | 15 (4 / 4) | `COLLECT_OBJECTIVES`, `REACH_EXIT` |
| `cls_s1_m07` | Grindhouse | ✅ OK | 4 / 31 | 27 (9 / 9) | `CUSTOM_RULE_UNIMPLEMENTED`（明標） |
| `cls_s1_m08` | Zombie Police | ✅ OK | 6 / 45 | 18 (7 / 7) | `CUSTOM_RULE_UNIMPLEMENTED`（明標） |
| `cls_s1_m09` | Might Makes Right | ✅ OK | 4 / 32 | 13 (5 / 5) | `COLLECT_OBJECTIVES` |
| `cls_s1_m10` | Small Town | ✅ OK | 4 / 33 | 15 (4 / 4) | `COLLECT_OBJECTIVES` |
| `cls_s2_m00` | Tutorial: The Break-In | ✅ OK | 6 / 56 | 24 (6 / 0) | `COLLECT_OBJECTIVES`, `REACH_EXIT`, `KILL_TARGET` |
| `cls_s2_m01` | The Blueprints | ✅ OK | 9 / 84 | 36 (9 / 0) | `COLLECT_OBJECTIVES`, `KILL_TARGET` |
| `cls_s2_m02` | Finding the Keys | ✅ OK | 6 / 58 | 22 (6 / 0) | `COLLECT_OBJECTIVES`, `REACH_EXIT` |
| `cls_s2_m03` | Concrete Saw | ✅ OK | 9 / 85 | 36 (14 / 0) | `COLLECT_OBJECTIVES` |
| `cls_s2_m04` | The Welder | ✅ OK | 4 / 42 | 24 (10 / 0) | `COLLECT_OBJECTIVES` |
| `cls_s2_m05` | An Easy Mission | ✅ OK | 4 / 42 | 32 (2 / 0) | `REACH_EXIT` |
| `cls_s2_m06` | Rescue Mission | ✅ OK | 6 / 57 | 30 (9 / 0) | `REACH_EXIT` |
| `cls_s2_m07` | The Haven | ✅ OK | 6 / 61 | 34 (9 / 0) | `COLLECT_OBJECTIVES` |
| `cls_s2_m08` | Foooood! | ✅ OK | 8 / 80 | 39 (11 / 0) | `COLLECT_OBJECTIVES`, `KILL_TARGET` |
| `cls_s2_m09` | Endless Cleaning (A Possible End) | ✅ OK | 6 / 63 | 39 (15 / 0) | `COLLECT_OBJECTIVES`, `REACH_EXIT` |
| `cls_s2_m10` | Prison Is Hell (An Alternative Ending) | ✅ OK | 8 / 80 | 46 (17 / 0) | `COLLECT_OBJECTIVES`, `KILL_TARGET` |
| `fan_bp_q0` | Tutorial: Danse Macabre | ✅ OK | 2 / 15 | 18 (7 / 2) | `REACH_EXIT` |
| `fan_bp_q1` | Big Game Hunting | ✅ OK | 4 / 28 | 25 (7 / 2) | `COLLECT_OBJECTIVES`, `KILL_TARGET` |
| `fan_bp_q2` | The Black Book | ✅ OK | 4 / 32 | 20 (6 / 2) | `COLLECT_OBJECTIVES`, `SURVIVE_OR_LEVEL_GOAL` |
| `fan_bp_q3` | The Shepherds | ✅ OK | 6 / 49 | 27 (12 / 0) | `COLLECT_OBJECTIVES` |
| `fan_bp_q4` | Famine | ✅ OK | 6 / 50 | 23 (10 / 4) | `COLLECT_OBJECTIVES` |
| `fan_bp_q5` | The Commandry | ✅ OK | 6 / 46 | 27 (10 / 0) | `REACH_EXIT` |
| `fan_bp_q6` | In Caligine Abditus | ✅ OK | 6 / 49 | 24 (9 / 2) | `REACH_EXIT` |
| `fan_bp_q7` | Dead Trail | ✅ OK | 6 / 49 | 27 (11 / 4) | `COLLECT_OBJECTIVES`, `REACH_EXIT` |
| `fan_bp_q8` | The Evil Temple | ✅ OK | 6 / 43 | 20 (5 / 1) | `COLLECT_OBJECTIVES`, `KILL_TARGET` |
| `fan_bp_q9` | The Hellhole | ✅ OK | 6 / 44 | 21 (11 / 2) | `CUSTOM_RULE_UNIMPLEMENTED`（明標） |
| `fan_bp_q10` | Trial by Fire | ✅ OK | 9 / 68 | 21 (11 / 0) | `KILL_TARGET` |

---

## 二、 套裝合併（`PackComposer`）與嚴格隔離證據

實作於 [`../scripts/core/pack_composer.gd`](../scripts/core/pack_composer.gd)（測試 `S4-2` / `S4-3` / `S4-4` 全過）：
- **BP + Wulfsburg 合併 (`["fan_bp", "fan_wb"]`)**：
  - 地圖版塊：BP 18 + WB 4 = **22 張**。
  - 裝備牌組：嚴格依 JSON `count_total` 砌牌（BP 基礎 + WB 18 種魔法裝備），絕不無限複製。
  - Spawn 牌組：BP 54 張基礎牌組打底＋WB 特殊 Spawn 牌。
  - 角色池：BP 6 人 + WB 4 人 = **10 人**。
- **未選套裝嚴格隔離**：僅選 `fan_bp` 時，0 張 WB 版塊、0 名 WB 角色、0 張 WB/老鼠王等特殊怪混入；`king_s_mace` 永遠隔離於 `unclassified` 絕不入任何牌組。
- **開局前 Manifest 預檢**：開局前列出缺圖（如 `Aaahh!!`）、`uncertain`/`null` Token 數量，並直接攔截未支援套裝（如 `fan_wd` 無 Zone JSON）。

---

## 三、 S1 / S2 / BP 抽樣開局截圖與 Fantasy 37 選角畫面（`Viewport == Window`）

### 1. Classic S1 — Mission 01 `City Blocks`（`844×390` 手機橫屏，9 塊實物拼接＋4 個紅圈 `NULL` 接縫刷怪點）
![Step 4 Classic S1 M01 Mobile 844x390](screenshots/step4/step4_s1_m01_mobile_844x390.png)

### 2. Classic S2 — Prison Outbreak `Tutorial: The Break-In`（`844×390` 手機橫屏，6 塊實物監獄版塊＋6 個黃圈 `?` uncertain 標記）
![Step 4 Classic S2 M00 Mobile 844x390](screenshots/step4/step4_s2_m00_mobile_844x390.png)

### 3. Black Plague — Quest 1 `Big Game Hunting`（`1180×820` iPad 橫屏，4 塊實物拼接＋跨版塊 7 格可達高亮＋`Aaahh!!` Placeholder）
![Step 4 Black Plague Q1 iPad 1180x820](screenshots/step4/step4_bp_q1_ipad_1180x820.png)

### 4. Fantasy 37 選角與自設計面板（`844×390` 手機 ＋ `1180×820` iPad）
- 清楚列出全 37 位可用奇幻角色（BP 6 + WB 4 + GH 6 + F&F 4 + HB 5 + WD 6 + EE 6），顯示真 Standee、真 ID 卡（缺圖明標 Placeholder）、四級技能，以及明確標註 `Custom Dashboard Layout (Official dashboard: null — NOT guessed)` 之 **`2 HAND + 1 BODY + 5 BAG + 3 獨立生命`** 面板。

![Step 4 Fantasy 37 Character Select Mobile 844x390](screenshots/step4/step4_char_select_mobile_844x390.png)

![Step 4 Fantasy 37 Character Select iPad 1180x820](screenshots/step4/step4_char_select_ipad_1180x820.png)

---

## 四、 缺口清單更新（逐項透明）
- **Mission 特殊敘事規則待 Step 5+ 自動化**：`cls_s1_m07`（Grindhouse）、`cls_s1_m08`（Zombie Police）、`fan_bp_q9`（The Hellhole）已於 `MissionLoader` 明確標記 `CUSTOM_RULE_UNIMPLEMENTED`；另監獄旋轉門／紫鑰匙／汽車駕駛等任務特規亦已標記待實作。
- **未實作特殊喪屍（沿用 Step 3 清單）**：`Spectral`、`Wolfz`、`Ratz`、`Crowz`、`Skinner`、`Toxic`、`Berserker`、`Seeker`。
- **既有素材與數據缺口（詳見 [`04_gap_inventory_and_web_diff.md`](04_gap_inventory_and_web_diff.md) 與 [`../data/manifests/gap_report.json`](../data/manifests/gap_report.json)）**：未勾地圖（WD/EE/TCM/RM/AN/Western/SciFi/M2E）、263 `uncertain` / 75 `zoneId: null`、`Aaahh!!` 缺圖、`king_s_mace` 隔離於 `unclassified`、153 角色 `dashboard: null`、19 種喪屍缺 standee、426 Token `count: null`、Fantasy 特殊 Spawn 缺 `#267–284`。
- **UI 整理待 Step 5**：Step 1 卡欄寬度與 standee 單格排列重疊依 C 段備註留待 Step 5 完整一局一併優化。
