# 04 — 舊網頁版差距表與完整缺口清單（Step 0）

## 1. 舊網頁版（`zombicide-tactical-engine` Spec 03）vs Godot 新架構差距表

| 模組／資料 | 舊網頁版現狀 | Godot 4.7.2 新架構（對接 Drive linked JSON） | 處理策略 |
| :--- | :--- | :--- | :--- |
| 地圖 Zone 座標 | `data/tile_definitions.json`（舊手寫 `polygon` + `edgePorts`，無 holes） | Drive `map-json/`（`schemaVersion 1.2.0`：`polygonNorm`、`holes`/multi-polygon、`links`、`passages`、`buildingRooms`、`doorOpeningSpawn`、Wulfsburg `tower`/`rampartEdges`） | **完全重寫** `TileAssembler` 與多邊形渲染器（支援洞與精確點在多邊形內判定） |
| 任務設定 | `missions_01_10.json`（自定義 `boardLayout` + `zoneOverrides`） | Drive `missions/missions_{cls_s1,cls_s2,fan_bp}.json`（`tileLayout` + `setupTokens` 含 `approxTileXY`、`uncertain`、`zoneId: null`） | **完全重寫** Mission Loader，明確渲染並標記 `uncertain` 與 `zoneId: null` token，絕不猜位置或刪走 |
| PackComposer | `js/core/pack_composer.js`（僅合併 S1/BP 手寫單檔 JSON） | 按需載入 Drive 轉出的多套裝 Pack＋5 張 Manifest 驗證、依 `count_total`/`deck` 組牌、特殊怪嚴禁自動混入 | **參考設計概念，重新以 GDScript 實作** |
| 核心規則（戰鬥／AI／開門／龍焰／死靈法師／護甲） | `js/core/{engine,combat,topology,ai_pathfinding}.js`（35/35 測試） | `scripts/core/` 純 `RefCounted` GDScript 模組 | **規則邏輯可作為驗收對照參考**，以 GDScript 重新實作並逐套補齊自動化測試 |
| UI 與 HUD | `js/ui/hud.js`（2,652 行單檔巨石）＋ HTML/CSS Canvas 2.5D | Godot 模組化場景（`main_menu` / `mission_select` / `tactical_board` / `survivor_sheet` / `match_result`）＋原生觸控與 Safe Area | **徹底捨棄舊 UI**，絕不搬運 `hud.js` |
| 存檔系統 | 瀏覽器 `localStorage`（非 atomic、無校驗、無備份） | `user://` Atomic `.tmp` → SHA-256 校驗 → `.bak` 輪換與自動回復＋RNG seed/state＋10 步 Undo Ring | **完全重寫**（Step 0 已完成 `SaveCodec` 原型並通過測試） |

---

## 2. 已知數據與素材缺口清單（嚴格透明，絕不補猜、絕不洗白）

以下缺口均直接核對自 Drive `04_Data_Schemas/linked/`（2026-12-19 快照），日後每段交付持續更新：

### 2.1 地圖 Zone JSON 缺口（引擎標「未支援」，嚴禁自動勾圖）
- **已完成 Zone JSON（共 93 張）**：
  - Classic S1：`18/18`（141 zones）
  - Classic S2 Prison Outbreak：`18/18`（175 zones）
  - Fantasy Black Plague：`18/18`（137 zones）
  - Fantasy Green Horde：`18/18`（156 zones）
  - Fantasy Wulfsburg：`4/4`（36 zones，全 tower；備註 `uncertain`：內部城垛線未逐條標記）
  - Fantasy Friends & Foes：`10/10`（90 zones）
  - 部分完成（未齊套）：Classic Angry Neighbors（`6` 張）、Classic S3 Rue Morgue（`1` 張 `10R`）
- **未勾 Zone JSON（只有圖、冇 JSON → 引擎強制標「未支援」）**：
  - White Death、Eternal Empire、Classic Toxic City Mall、Classic Rue Morgue（除 10R 外）、Classic Angry Neighbors（其餘版塊）、Western、SciFi、Modern 2nd。

### 2.2 Mission Setup Token 缺口（`missions_summary.json`）
- Classic S1 / S2 / Black Plague 共 33 關、819 個 setup tokens：
  - **`uncertain`**：**263 個**（含 56 個 S1、其餘分佈於 S2/BP，例如貼近區域邊界或 tile 接縫）→ 照顯示並以視覺標籤註明「不確定」，絕不刪走。
  - **`zoneId: null`**：**75 個**（多數印在 tile 接縫／牆邊）→ 依 `approxTileXY` 顯示並標記，絕不猜測歸屬 zone。

### 2.3 角色、喪屍與 Token 缺口
- **角色 Dashboard**：`map_characters.json`（153 人）全部 `dashboard: null`（Drive 僅有 WZC objectives dashboard，缺各角色實體 dashboard 圖），絕不估版面。
- **喪屍 Standee 與數值**：`core_zombies_linked.json` 共 112 種，93 種配到 standee，**19 種未配**（主要為 Horde Box / Abomination / Classic 擴充特殊怪）；`missing_and_unverified` 共 **38 筆**；Special Guest 數值全 `null`（暫不處理）。
- **Token 數量**：`tokens.json` 共 426 項（430 張修復圖），**全部 `count: null`**（未從 rulebook 核實實體總張數，一律依 mission setup 實際需求擺放，絕不猜數量）。

### 2.4 裝備與 Spawn 缺口
- **Fantasy 裝備**：App 卡圖 88 張已 link，尚缺 **2 張伏擊卡圖**（`Aaahh!!`、`Aaahh!! Orc Walker`）；**`King's Mace`** 屬 Vault 卡但所屬套裝未知，保留於 `fan_unclassified_equipment.json`，絕不猜套裝或混入牌組。
- **White Death / Eternal Empire**：裝備卡圖缺（官方 App 無白死病）；Eternal Empire `chi_cost` / `keep_value` 未核實（留 `null`）。
- **其他系列裝備卡圖缺口**：SciFi 缺 **36 張**、Western 缺 **13 張**、Modern 2nd 缺 **8 張**。
- **Spawn 牌組缺口**：
  - Fantasy 特殊 spawn 174 張（`#167–350`）缺 **`#267–284` 共 18 張**（留空不補猜）。
  - Western / SciFi / Modern 2nd 整副 spawn 牌組**尚未核實**（不可當齊套開放）。
  - `m2e_core_inferred_linked.json`、`sci_core_inferred_linked.json`、`wes_core_inferred_linked.json` 含 `inferred` 欄位，一律保留標記，**嚴禁洗白為 `verified`**。

### 2.5 地形規則與系統缺口（Step 0 尚未實作）
- **未結構化地形規則**：Classic 監獄／商場／醫院／同伴規則未結構化（絕不自創）；Western 火車與 SciFi 氧氣規則 JSON 已在 `linked/`。
- **尚未實作玩法系統（待 Step 1+ 分段施工）**：Converter 腳本、TileAssembler（含 polygon holes）、PackComposer、S1/BP 戰鬥與 AI、角色卡 UI、二人同機 Pass-and-Play。
