# Zombicide Godot 4.7.2 — Step 3 驗收報告（喪屍邏輯驗證）

- **GitHub Repo**：`https://github.com/tomatoslam-coder/zombicide-godot`
- **Branch**：`main`
- **數據版本**：`2026-12-19.68c89b7b`（Canonical Drive Snapshot `2026-12-19`）
- **測試結果（各段分開列明）**：
  - **Step 0 / Step 1**：**12 / 12 PASS**（[`test-results/step0_step1/step0_step1_tests.log`](test-results/step0_step1/step0_step1_tests.log)）
  - **Step 2（移動圖唔穿牆）**：**10 / 10 PASS**（[`test-results/step2/step2_movement_tests.log`](test-results/step2/step2_movement_tests.log)）
  - **Step 3（喪屍 AI＋噪音＋視線＋種類＋Spawn 階段）**：**10 / 10 PASS**（[`test-results/step3/step3_zombie_ai_tests.log`](test-results/step3/step3_zombie_ai_tests.log)）

---

## 一、 核心架構與為何自寫 Zone-Graph 尋路

- **核心模組（純 `RefCounted`，零 Node 依賴）**：
  - [`../scripts/core/zombie_ai.gd`](../scripts/core/zombie_ai.gd)：噪音系統、多格直線視線（LOS）、Zone-Graph BFS 尋路、打和平均分兵＋餘數玩家決策、喪屍種類行為與傷害／出局規則。
  - [`../scripts/core/spawn_manager.gd`](../scripts/core/spawn_manager.gd)：有限牌組（BP 54 張 / S1 42 張，零無限複製）、確定性 RNG（64-bit `rngState` 以 String 儲存避免 JSON 浮點精度遺失）、四級危險度、Double Spawn、Extra Activation、Manhole/Sewer、Necromancer、Green Horde 累積池，以及每抽一格即 Atomic Save 確保中途閃退不重抽。
- **為何唔用 Godot 內置 `NavigationServer2D`**：
  - Zombicide 係離散 Zone 圖（非連續像素導航網格），且具備非對稱地形與單位規則（例如喪屍可經 Ledge 入水但不可經 Ledge 出水、鐵絲網喪屍堆邊但 Abomination 可拆、密封門阻擋、打和需找出所有並列最短第一步來平均分兵）。因此於 `MovementGraph` 上自寫 BFS 最短路徑並回傳所有並列第一步（`firstSteps[]`），100% 精準且可在 `--headless` 下毫秒級測試。

---

## 二、 Step 3 驗收場景與測試證據（10 / 10 PASS）

| 編號 | 驗收場景 | 測試方法與結果 |
| :--- | :--- | :--- |
| `S3-1` | 每個存活倖存者基礎 1 噪音；開槍／噪音標記僅維持 1 回合 | `compute_zone_noise()` + `clear_round_noise_tokens()` — ✅ PASS |
| `S3-2` | 隔牆見唔到（實物 `fan_bp` `9R` 牆擋 LOS）改追最大噪音格 | `has_los("9R_z_s2", "9R_z_b1") == false`，改追 `9R_z_s3` — ✅ PASS |
| `S3-3` | 開槍引怪（無 LOS 時高噪音覆蓋靜音倖存者） | `B` 格喪屍由追 `A` 改追開槍格 `C` — ✅ PASS |
| `S3-4` | 目標／路徑打和：盡量平均分兵，餘數交玩家決定（絕不亂揀） | 5 隻分 2 路 → `2 + 2`，回傳 `remainder: 1, needsPlayerChoice: true` — ✅ PASS |
| `S3-5` | 水氹 Ledge 入水出唔到繞 Bank；無 Bank 困死 | `W` 格經 `BANK` 繞道；純 `LEDGE` 水氹回傳 `TRAPPED` — ✅ PASS |
| `S3-6` | 密封建築怪唔穿牆 | `9R` 密封建築零可達路徑 — ✅ PASS |
| `S3-7` | 種類行為：Runner（2 動）、Fatty（需傷 2）、Abomination（需傷 3 並說明原因）、Necromancer（逃走＋死後移刷怪點）、未實作特殊怪明確標記不當 Walker | 全部 8 類未實作特殊怪回傳 `UNIMPLEMENTED_ZOMBIE_BEHAVIOR:*` — ✅ PASS |
| `S3-8` | 喪屍攻擊／護甲／Abomination 破甲／3 血出局觸發敗北（絕不靜默復活） | `apply_zombie_attack()` 驗證 — ✅ PASS |
| `S3-9` | Spawn 階段（實物 BP 54 張）：Seed 一致、Double Spawn、Extra Activation、Green Horde 累積與釋放 | 雙次同 Seed 序列完全一致＋特殊卡規則全過 — ✅ PASS |
| `S3-10` | **中途閂 App 再開唔重抽 Spawn 牌**：抽完 Spawn 1 → Atomic Save → 冷重載 → 續抽 Spawn 2 | 保留 Spawn 1 卡面於 `drawnThisPhase`，續跑 `activeSpawnIndex=1` — ✅ PASS |

---

## 三、 Step 3 實機截圖（手機 844×390 ＋ iPad 1180×820，原生 1:1 縮放）

> 註：依 brief C 段指示，本段專注喪屍邏輯，未改動 Step 1 卡欄 UI 佈局（留待 Step 5 統一調整）。

### Android 手機橫屏（`Viewport 844x390 == Window 844x390`）
![Step 3 Mobile 844x390 Zombie Phase](screenshots/step3/step3_zombie_phase_mobile_844x390.png)

### iPad 橫屏（`Viewport 1180x820 == Window 1180x820`）
![Step 3 iPad 1180x820 Zombie Phase](screenshots/step3/step3_zombie_phase_ipad_1180x820.png)

---

## 四、 未實作喪屍種類與缺口清單更新（絕不當 Walker 扮做咗）

### 4.1 明確標記為「未實作」之特殊喪屍行為（`ZombieAI.get_behavior_profile()` 回傳 `implemented: false`）
- `Spectral`（靈體免疫物理、僅受附魔／魔法傷害）
- `Wolfz`（每啟動 3 行動）
- `Ratz`（鼠群集結規則）
- `Crowz`（飛行無視地形阻擋）
- `Skinner`（死後擲骰生成 Crawler）
- `Toxic`（近戰擊殺濺血傷害）
- `Berserker`（免疫遠程攻擊）
- `Seeker`（登場觸發額外啟動）

### 4.2 其餘既有數據缺口（詳見 [`04_gap_inventory_and_web_diff.md`](04_gap_inventory_and_web_diff.md) 與 [`../data/manifests/gap_report.json`](../data/manifests/gap_report.json)）
- 未支援地圖（無 Zone JSON）：White Death、Eternal Empire、Toxic City Mall、Rue Morgue（`10R` 舊 `1.0.0`）、Angry Neighbors（僅 6 張）、Western、SciFi、Modern 2nd。
- Mission Setup Tokens：`263` 個 `uncertain`、`75` 個 `zoneId: null`（照顯示標記，不刪不猜）。
- 缺圖與 Null：BP 缺 `Aaahh!!` 伏擊卡圖（已顯示 Placeholder）、`king_s_mace` 隔離於 `unclassified`、153 角色 `dashboard: null`、19 種喪屍缺 standee / 38 筆 unverified、426 Token `count: null`、Fantasy 特殊 Spawn 缺 `#267–284`（18 張）、WD/EE/SciFi(36)/Western(13)/Modern(8) 裝備缺圖與未核實 Spawn。
- 未實作玩法系統（待 Step 4+）：玩家戰鬥擲骰／遠程優先序／護甲重擲、搜索抽牌與 5/8 格裝備整理、升級選技、Step 5 UI 整理與完整一局、二人同機 Pass-and-Play。
