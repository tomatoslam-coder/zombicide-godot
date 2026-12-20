# Zombicide Godot 4.7.2 — Step 2 驗收報告（含 Step 0/1 追補）

- **GitHub Repo**：`https://github.com/tomatoslam-coder/zombicide-godot`
- **Branch**：`main`
- **數據版本**：`2026-12-19.68c89b7b`（Canonical Drive Snapshot `2026-12-19`）
- **測試結果**：
  - **Step 0 / Step 1（架構＋Converter＋Manifest＋離線＋存檔）**：**12 / 12 PASS**（詳見 [`test-results/step0_step1/step0_step1_tests.log`](test-results/step0_step1/step0_step1_tests.log)）
  - **Step 2（移動圖唔穿牆＋雙層邊規則＋跨版塊接駁）**：**10 / 10 PASS**（詳見 [`test-results/step2/step2_movement_tests.log`](test-results/step2/step2_movement_tests.log)）

---

## 一、 Step 0 / 1 追補核對（全部入 Repo，零本地路徑）

1. **Step 0 四份設計文件全文**：
   - [`01_godot_architecture.md`](01_godot_architecture.md)（已更新原生 1:1 縮放規格，修正 Step 0 Viewport≠Window 問題）
   - [`02_data_pipeline_and_manifest.md`](02_data_pipeline_and_manifest.md)
   - [`03_save_and_export_plan.md`](03_save_and_export_plan.md)（含 Android APK SHA-256、min/target SDK、安裝方法，及 M1 MacBook + Xcode iPad 分工與覆蓋安裝保留 Save 驗證步驟）
   - [`04_gap_inventory_and_web_diff.md`](04_gap_inventory_and_web_diff.md)
2. **Step 1 實機截圖原檔（已入 Repo 相對路徑）**：
   - 手機 844×390：[`screenshots/step1/step1_bp_mobile_844x390.png`](screenshots/step1/step1_bp_mobile_844x390.png)
   - iPad 1180×820：[`screenshots/step1/step1_bp_ipad_1180x820.png`](screenshots/step1/step1_bp_ipad_1180x820.png)
   - 冷重啟存檔回復：[`screenshots/step1/step1_menu_resume_844x390.png`](screenshots/step1/step1_menu_resume_844x390.png)
3. **縮放修正證明（Window == Viewport）**：
   - `project.godot` 已由 `stretch/mode="canvas_items"` 改為 **`stretch/mode="disabled"`**（原生 1:1 邏輯像素），徹底修正 Step 0 曾出現的 `Viewport 1558x720 vs Window 844x390` 問題。
   - 寬度 `< 1000px`（手機橫屏）預設收合右側卡圖抽屜（保留 `Cards` 按鈕隨時展開），確保地圖主導且字體與觸控掣（≥36px）清晰易㩒。

---

## 二、 Step 2 本體交付：移動圖驗證（唔穿牆）

核心純邏輯實作於 [`../scripts/core/movement_graph.gd`](../scripts/core/movement_graph.gd)（`RefCounted`，零 Node 依賴），嚴格依**兩層評估**：先判 `connection`（`OPEN` / `PASSAGE` / `DOOR_OPEN` / `DOOR_CLOSED` / `WALL` / `THICK_WALL`），再判 `border`（`NONE` / `BANK` / `LEDGE` / `HEDGE` / `BARRIER` / `BARBED_WIRE` / `RAMPART`）：

| 驗收規則 | 實測對應真實 Tile JSON | 自動測試編號 | 結果 |
| :--- | :--- | :--- | :--- |
| 密封建築入唔到（唔穿牆）、冇 door token 拒開門 | `fan_bp` `9R` | `S2-1` | ✅ PASS |
| Mission door token → `DOOR_CLOSED` → `open_door()` 觸發 `per_room` spawn → 先入得 | `fan_bp` `1R` | `S2-2` | ✅ PASS |
| 綠色 `PASSAGE` 兩房互通＋`per_room` 逐房計算 | `cls_s2` `11P` | `S2-3` | ✅ PASS |
| `THICK_WALL` 入唔到、唔爆怪、擋視線、door token 開唔到 | `cls_s2` `10P` (`10P_z_s3`) | `S2-4` | ✅ PASS |
| `BARBED_WIRE` 唔擋視線可射穿、喪屍堆邊、Abomination 可破壞 | `cls_s2` `1P` (`1P_z_s3→1P_z_s4`) | `S2-5` | ✅ PASS |
| `SECURITY` 只可經過不可停/爆怪/搜尋；旋轉門大格唔係 zone | `cls_s2` `10P` (`10P_z_security`) | `S2-6` | ✅ PASS |
| `HEDGE`（擋視線唔擋移動、盲穿擲 1 出 1 Orc Walker 唔影響 Horde 可觸發 Extra Activation）vs `BARRIER`（擋移動唔擋視線） | `fan_gh` `12V` (`12V_z_s1→12V_z_s3`) | `S2-7` | ✅ PASS |
| 水氹 `BANK`（白邊）／`LEDGE`（黑邊）逐段成本、喪屍不可經 Ledge 出水（冇 Bank 困死）、水去水 +1、建築先判牆 | `fan_gh` `12R` (`12R_z_s1/w1/w2/b1`) | `S2-8` | ✅ PASS |
| Wulfsburg Tower 全格 tower、searchable 數 `10R=1 / 10V=1 / 11R=2 / 11V=1`、Rampart 擋移動唔擋視線、塔上睇過隔籬建築但睇唔入 rampart 圍封建築 | `fan_wb` `10R/10V/11R/11V` | `S2-9` | ✅ PASS |
| 跨 Tile 旋轉接邊（`9R` rot 0° + `4V` rot 270° 建築對街道為 `WALL` 無假通道；街道對街道為 `OPEN`）＋Dijkstra 高亮 AP 成本 | `fan_bp_q0` (`9R`+`4V`) & `4V+4V` | `S2-10` | ✅ PASS |

---

## 三、 Step 2 實機截圖（手機 844×390 ＋ iPad 1180×820，原生 1:1 縮放）

### Android 手機橫屏（`Viewport 844x390 == Window 844x390`）
![Step 2 Mobile 844x390 Movement Preview](screenshots/step2/step2_move_preview_mobile_844x390.png)

### iPad 橫屏（`Viewport 1180x820 == Window 1180x820`）
![Step 2 iPad 1180x820 Movement Preview](screenshots/step2/step2_move_preview_ipad_1180x820.png)

- 兩張圖均可見：
  - 底部明確印出 **`Viewport 844x390 == Window 844x390`** 與 **`Viewport 1180x820 == Window 1180x820`**。
  - 由 `9R_z_s3` 出發僅高亮可達街道格（`9R_z_s2`、`9R_z_s1`），**密封建築完全無高亮（唔穿牆）**。
  - 黃色路徑預覽線標示 `Preview: 9R_z_s3 -> 9R_z_s1 (2 AP, 2 steps)`，配底部大按鈕 **`Cancel`** / **`Confirm Move`**，防誤觸且確認後即時 Atomic Save。

---

## 四、 測試指令與輸出摘要（分開列明）

### Step 0 / Step 1（12 / 12 PASS）
```bash
godot --headless --path . -s res://tests/run_tests.gd
```
完整 log：[`test-results/step0_step1/step0_step1_tests.log`](test-results/step0_step1/step0_step1_tests.log)

### Step 2（10 / 10 PASS）
```bash
godot --headless --path . -s res://tests/run_step2_tests.gd
```
完整 log：[`test-results/step2/step2_movement_tests.log`](test-results/step2/step2_movement_tests.log)

---

## 五、 缺口清單更新（逐項列明，無隱藏）
詳見 [`04_gap_inventory_and_web_diff.md`](04_gap_inventory_and_web_diff.md) 及 [`../data/manifests/gap_report.json`](../data/manifests/gap_report.json)：
- **未支援地圖（無 Zone JSON）**：White Death、Eternal Empire、Toxic City Mall、Rue Morgue（僅 `10R` 且為舊 `1.0.0` 無 `polygonNorm` 已標 `LEGACY_SCHEMA_1_0_NO_POLYGON`）、Angry Neighbors（僅 6 張）、Western、SciFi、Modern 2nd。
- **Mission Setup Tokens（33 關共 819）**：`263` 個 `uncertain`（如 `fan_bp_q0` 顯示黃圈 `?` 7 個）、`75` 個 `zoneId: null`（如 `fan_bp_q0` 顯示紅圈 `NULL` 2 個）——照顯示不猜不刪。
- **缺圖與 Null**：BP 缺 `Aaahh!!` 伏擊卡圖（已顯示明顯 Placeholder）、`king_s_mace` 歸屬未知隔離於 `unclassified`、153 角色 `dashboard: null`、19 種喪屍缺 standee / 38 筆 unverified、426 Token `count: null`、Fantasy 特殊 Spawn 缺 `#267–284`（18 張）、WD/EE/SciFi(36)/Western(13)/Modern(8) 裝備缺圖與未核實 Spawn。
- **尚未實作系統（待 Step 3+）**：戰鬥擲骰與傷害結算、搜索抽牌與背包交換、喪屍 AI 尋路與攻擊、Spawn 階段、升級技能、二人同機 Pass-and-Play。
