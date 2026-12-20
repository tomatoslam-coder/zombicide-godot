# Step 8 根源修復審查與驗收報告（Review Report）

- **Repo URL**: `https://github.com/tomatoslam-coder/zombicide-godot`
- **Branch**: `main`
- **Commit Hash**: 詳見本報告所屬最新 `main` commit
- **Data Version**: `2026-12-19.fe610ed3`
- **Live Web Playtest URL（GitHub Pages 單執行緒免裝 App 版）**: `https://tomatoslam-coder.github.io/zombicide-godot/play/`
- **Step 7 里程碑 Debug APK（Google Drive，Step 8 聚焦 Web 快速驗證；里程碑 APK 維持已發佈版本）**: `https://drive.google.com/file/d/1KxQoSZp3q2dPt8lm_FnHfMKSTvNkwQGM/view?usp=sharing`（SHA-256 `c4b51db4712f672c4db1c52bfa6d783e0265b7070b4e14e7a4c45c7718e5779d`）
- **測試結果總覽**: **72 / 72 PASS（0 FAIL）** — Step 0–7 全量回歸 66/66 + Step 8 新增自動化驗證 6/6；另附修復前重現腳本 0/7 FAIL-RED 與修復後 7/7 PASS 對照紀錄。

---

## 一、Step 8 七大根源問題修復總表（A–G）

| 編號 | 實機試玩根源問題 | Step 8 根源修復內容 | 修復前重現 | 修復後驗證 |
| :--- | :--- | :--- | :--- | :--- |
| **A** | Web 繁中字體缺字變豆腐框、直屏畫面擠壓、`760x340` 寫死彈窗尺寸 | 打包開源繁體中文字體 [`assets/fonts/NotoSansTC-Regular.otf`](../assets/fonts/NotoSansTC-Regular.otf)（SIL OFL 1.1），於 [`project.godot`](../project.godot) 設定 `[gui] theme/custom_font` 並設 `window/handheld/orientation=4`（感應器橫屏鎖定）；[`scripts/ui/board_canvas.gd`](../scripts/ui/board_canvas.gd) 全面改用 `get_theme_default_font()`（零 `ThemeDB.fallback_font`）；新增全螢幕 `PortraitGuardOverlay` 直屏橫轉提示；所有浮層改為百分比響應式（`92% x 88%`）。 | `FAIL-RED`（缺字體、殘留 `ThemeDB.fallback_font`、無直屏防呆） | `PASS`（S8-1 字型 100% 覆蓋 `missing=0`、實機直屏截圖無豆腐框） |
| **B** | 狀態頁與整理／交易頁只見文字不見卡圖，Classic S1 與 BP 卡圖未能一眼辨識 | 統一使用 `_build_card_slot_tile()`，在狀態面板（Dashboard）及整理／交易面板每個有裝備槽位直接渲染真實裝備卡 `TextureRect` 縮圖（Classic S1 62/62 裝備卡如 `Pan`、`Pistol` 與 BP `Axe`、`Dagger` 等），點卡仍可放大檢視。 | `FAIL-RED`（整理／狀態頁僅文字按鈕） | `PASS`（S8-2 62/62 S1 裝備 + 6/6 角色卡 + BP 裝備檔案齊全；截圖直接見 Pan/Pistol/Dagger 實卡圖） |
| **C** | 攻擊無選擇武器與射程目標流程、未確認先扣 AP | 重構 `AttackOverlay` 為標準三步流程：`1. 揀手牌武器（含實卡縮圖與數值）` → `2. 揀合法射程與 LOS 視線內目標（顯示友軍誤傷警告）` → `3. 確認攻擊 (扣 1 AP)` 或 `取消`；未按確認絕不扣 AP，按取消 AP 完整保留。 | `FAIL-RED`（無三步攻擊選擇與取消保留機制） | `PASS`（S8-3 射程/LOS 篩選與取消不扣 AP 實測通過） |
| **D** | 拖曳地圖飛出黑邊、雙指縮放不以焦點為中心、觸控與滑鼠模擬事件重複、縮放時立牌與標記唔跟比例、重疊角色點選難分 | [`scripts/ui/board_canvas.gd`](../scripts/ui/board_canvas.gd) 加入 `_clamp_pan()`（最多 25% 越界回彈）、焦點雙指縮放 `zoom_at()`、觸控／滑鼠模擬去重（`_using_touch`）、世界座標比例縮放立牌與標記（`clampf(68.0 * sc, 42.0, 152.0)`）、最近中心點命中測試及重疊角色選擇器（`survivor_ambiguous_tapped`）。 | `FAIL-RED`（無 `_clamp_pan` / `zoom_at` / 重疊選擇） | `PASS`（修復後重現腳本 `R4` 通過） |
| **E** | 角色列點人唔清晰點解冇切換或點入狀態、結束回合未明示剩餘 AP 與下一位行動者 | 左側角色列每位倖存者明確提供雙按鈕（`啟動` + `狀態`）；新增大型結束回合確認頁，寫明當前角色剩餘 AP 與 `下一位：XXX`，確認後自動切換並將鏡頭置中。 | `FAIL-RED`（角色切換與結束提示不足） | `PASS`（S8-4 六人順序切換與結束確認實測通過） |
| **F** | 開門觸發多房間建築生怪只顯示 1 張卡，玩家無從得知總共開咗幾間房抽咗幾張卡 | `CardRevealOverlay` 支援多卡網格展示（Open Door 及 Spawn Phase），逐一顯示每間房／每個生怪點抽出的真實屍群卡卡圖，標題明示 `今次開咗 N 間房，共抽咗 M 張屍群卡！（牌組剩餘 X 張）`。 | `FAIL-RED`（只顯示單卡） | `PASS`（S8-5 多房間建築實測 `rooms=9, spawnEvents=9, deckDelta=9`；截圖展示多張真實屍群卡） |
| **G** | 搜索抽牌無統一展示、喪屍階段直接暴露內部代號（`WAIT`、`NO_OPEN_PATH_OR_TRAPPED` 等）及 `slice(0, 8)` 截斷日誌 | 建立統一 `CardRevealOverlay`（搜索裝備、開門生怪、屍群生成、Aaahh!! 共用）與玩家語言翻譯層 [`scripts/ui/ui_feedback.gd`](../scripts/ui/ui_feedback.gd)（`UiFeedback`），將所有內部事件翻譯為自然繁體中文／粵語句子，摘要優先＋可捲動完整清單（零截斷、零內部代號外洩）。 | `FAIL-RED`（暴露 `WAIT` / `NO_OPEN_PATH_OR_TRAPPED` 與 `slice(0, 8)`） | `PASS`（S8-6 0 個內部代號外洩、12/12 筆事件完整保留無截斷） |

---

## 二、自動化測試與修復前後對照（72 / 72 PASS）

### 1. Step 8 根源問題重現對照（Red Before -> Green After）
- **修復前（0 PASS / 7 FAIL-RED）**：[`test-results/step8/step8_repro_before_fix.log`](test-results/step8/step8_repro_before_fix.log)
- **修復後（7 PASS / 0 FAIL-RED）**：[`test-results/step8/step8_repro_after_fix.log`](test-results/step8/step8_repro_after_fix.log)

### 2. 全專案分步自動化測試清單（72 / 72 PASS）
| 測試套件 | 結果 | 日誌路徑 |
| :--- | :--- | :--- |
| Step 0–1 核心資料與版塊旋轉組裝回歸 | **PASS（16/16）** | [`test-results/step8/step0_1_regression.log`](test-results/step8/step0_1_regression.log) |
| Step 2 行動圖與 LOS 視線回歸 | **PASS（10/10）** | [`test-results/step8/step2_regression.log`](test-results/step8/step2_regression.log) |
| Step 3 戰鬥結算與武器屬性回歸 | **PASS（8/8）** | [`test-results/step8/step3_regression.log`](test-results/step8/step3_regression.log) |
| Step 4 喪屍 AI、分裂與生怪牌組回歸 | **PASS（8/8）** | [`test-results/step8/step4_regression.log`](test-results/step8/step4_regression.log) |
| Step 5 局內狀態機、存讀檔與技能升級回歸 | **PASS（8/8）** | [`test-results/step8/step5_regression.log`](test-results/step8/step5_regression.log) |
| Step 6 雙人同機 Pass-and-Play 與嚴格撤銷回歸 | **PASS（6/6）** | [`test-results/step8/step6_regression.log`](test-results/step8/step6_regression.log) |
| Step 7 規則書 12 條公式、開門防重抽與完整回合回歸 | **PASS（10/10）** | [`test-results/step8/step7_regression.log`](test-results/step8/step7_regression.log) |
| **Step 8 新增 6 組根源修復驗證（S8-1 至 S8-6）** | **PASS（6/6）** | [`test-results/step8/step8_verification_tests.log`](test-results/step8/step8_verification_tests.log) |
| **合計** | **72 / 72 PASS** | — |

---

## 三、Step 8 實機渲染截圖驗收（8 張）

1. **手機直屏橫轉防呆（390x844）**：繁中字體清晰零豆腐框
   ![Portrait Guard](screenshots/step8/step8_portrait_guard_390x844.png)

2. **Classic S1 搜索獲得裝備 Pistol 實卡展示（844x390）**：
   ![S1 Search Pistol Reveal](screenshots/step8/step8_s1_search_pistol_reveal_844x390.png)

3. **Classic S1 Amy 角色狀態頁（844x390）**：左側顯示 Amy ID 卡，HAND 1 / HAND 2 直接顯示 Pan 與 Pistol 實卡縮圖
   ![S1 Amy Dashboard](screenshots/step8/step8_s1_amy_dashboard_844x390.png)

4. **Classic S1 Amy 整理／交易頁（844x390）**：槽位直接顯示 Pan 與 Pistol 實卡縮圖（0 AP 檢視 / 1 AP 確認）
   ![S1 Amy Organize](screenshots/step8/step8_s1_amy_organize_844x390.png)

5. **Black Plague 三步攻擊流程（844x390）**：步驟 1 實卡選武器 → 步驟 2 合法射程／視線目標 → 步驟 3 確認攻擊（扣 1 AP）或取消
   ![BP 3-Step Attack](screenshots/step8/step8_bp_attack_3step_844x390.png)

6. **Black Plague 開門多房間建築生怪多卡展示（844x390）**：明示開門房間數、總抽卡張數與每張真實屍群卡卡圖
   ![BP Open Door Multi-Card](screenshots/step8/step8_bp_opendoor_multicard_844x390.png)

7. **喪屍階段玩家語言摘要與完整日誌（844x390）**：零內部代號、零 `slice` 截斷
   ![Zombie Phase Human Summary](screenshots/step8/step8_zombie_phase_human_844x390.png)

8. **iPad 橫屏 Black Plague Ann 角色狀態頁（1180x820）**：8 格裝備槽直接顯示 Dagger 實卡縮圖與完整 ID 卡
   ![iPad BP Dashboard](screenshots/step8/step8_ipad_bp_dashboard_1180x820.png)

---

## 四、透明未完成／資料缺口清單（Gap List）

以下項目維持透明申報，不作任何虛構補數：
1. **8 種特殊喪屍行為規則尚未實作**：Necromancer（死靈法師逃脫與額外生怪點）、Wolfz、Crowz、Toxic、Berserker、Skinner、NPC、Bile 等目前僅作基礎／占位顯示（例如抽到 Necromancer 卡時顯示卡圖但未執行死靈法師逃脫規則）。
2. **奇幻進階系統尚未實作**：Vault（密室裝備與傳送）、Magic／Enchantment 完整法術結算、Familiar、Companion、Guard。
3. **Classic S1 裝備清單結構化戰鬥數值缺口**：`classic_s1` 的 62/62 裝備均已具備真實 `.webp` 卡圖（卡圖上印有規則數值），但 JSON manifest 內的結構化 `dice` / `accuracy` / `damage` / `range_min` / `range_max` 欄位目前仍為 `null`；嚴格遵守零虛構原則不自行編造數值，後續待補齊官方結構化數值。
4. **Classic S1 起始武器 manifest 缺口**：`fire_axe` 與 `crowbar` 未包含於現有 62 張 S1 裝備卡素材包內，目前依現有素材映射為實卡 `Pan`。
5. **其他既定素材／功能缺口**：`Aaahh!!` 裝備牌目前使用文字卡片占位；`King's Mace` 已排除；角色立體塑膠底板（Dashboard）為 `null`；263 枚待人工核對標記與 75 枚 `null` 標記未自動猜測；Kid Mode 維持關閉（OFF）；Step 8 嚴守不加入 2.5D 透視傾斜。

---

## 五、Frankie 實機試玩驗收清單（Web Live Playtest）

請直接以手機橫屏或 iPad 開啟 `https://tomatoslam-coder.github.io/zombicide-godot/play/` 逐項檢查：
1. **字體與直屏防呆**：先以手機直屏開啟，確認顯示繁體中文「請將手機轉為橫屏遊玩」且無任何豆腐框；轉為橫屏後自動進入正常畫面。
2. **Classic S1 搜索與卡圖**：進入 Classic S1 任務，以 Amy 執行「搜索」，確認跳出獲得裝備的實卡大圖（例如 `Pistol`）；再點左側 Amy 的「狀態」與底欄「整理」，確認每個已佔用槽位直接顯示實卡縮圖。
3. **Black Plague 三步攻擊與取消**：進入 BP 任務，按「攻擊」，確認依序顯示手牌武器實卡 → 射程／視線內目標 → 確認攻擊（扣 1 AP）；按「取消」確認 AP 絲毫未扣。
4. **地圖縮放與拖曳防飛走**：在棋盤上拖曳到邊緣確認無法飛出黑畫面；雙指縮放確認以指間焦點縮放，立牌與標記隨地圖比例放大縮小。
5. **開門多卡展示與喪屍階段人話翻譯**：打開建築大門確認顯示「今次開咗 N 間房，共抽咗 M 張屍群卡」及多張真實屍群卡；結束所有倖存者回合進入喪屍階段，確認只見自然中文摘要與完整清單，絕無 `WAIT` 或 `NO_OPEN_PATH_OR_TRAPPED` 等代號。
