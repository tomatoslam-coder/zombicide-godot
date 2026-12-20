# 02 — 數據管線、Build-time Converter 與 Manifest 規格（Step 0）

## 1. 單一真相來源（Canonical Source of Truth）

- Google Drive 專案 `Zombicide_TacticalEngine_GameProject`（ID `1AGsJXyMjwrPPV2AJsT8e4Vriq_ai63n5`）的 `04_Data_Schemas/linked/`、`05_Assets/` 與 `MAP & TOKENS` 為唯一權威資料來源。
- **絕不修改原始 Drive JSON 格式以遷就引擎**；亦**絕不於 runtime 連線 Drive**。
- 所有轉檔皆由 build-time 工具 `tools/convert_drive_data.py` 完成，原始資料更新時重跑 converter 即可同步，確保零手工抄寫分叉。

## 2. Build-time Converter 流程（Python 3，可重跑、冪等）

```text
Drive Snapshot (local mirror)
  ├── 04_Data_Schemas/linked/          (JSON: map-json, missions, characters, zombies, equipment, spawn, tokens)
  ├── 05_Assets/                       (sprites, equipment, spawn, maps)
  └── MAP & TOKENS/                    (500x500 tile art, repaired tokens)
           │
           ▼  tools/convert_drive_data.py --src <drive_dir> --out <godot_repo>/data
  [Step A] Schema Validation (嚴格逐檔逐欄驗證；出錯即報告 檔名 + 索引 + 欄位，絕不靜默跳過)
  [Step B] Image Optimization (依目標裝置壓縮/縮放：tile 500x500, standee <= 512px, card <= 512px)
  [Step C] Pack Slicing (按系列/套裝切分至 data/packs/<pack_id>/，供引擎按需載入)
  [Step D] Manifest & Gap Emission (輸出 5 張 ID 對照表 + data_version.json + gap_report.json)
```

## 3. 輸出格式取捨：JSON + 壓縮圖檔 vs `.tres` Resource

| 維度 | 採用：標準 JSON + 預縮放 WebP/PNG | 捨棄：Godot `.tres` Resource |
| :--- | :--- | :--- |
| Build-time 產出 | Python 直接產出並做 JSON Schema 驗證 | 需額外在 Godot 內寫 EditorScript 二次轉換 |
| Diff 與版本比對 | 文字結構清晰，可精確追蹤欄位增減 | 易混入 Godot UID／內部序列化雜訊 |
| 跨版本相容 | 與 Godot 4.x 小版解耦 | 屬性更名易導致資源載入報錯 |
| 效能與記憶體 | 按需讀取單一 pack JSON（數十 KB，毫秒級）；圖檔由 Godot 匯入壓縮為 ETC2/ASTC 並按 pack 動態載入/卸載 | 靜態預載易把五系列全塞進 RAM |

## 4. 五類資產 ID 對照 Manifest 格式

所有資產一律以 ID 查詢，**禁止用檔名猜測對應關係**。每個 pack 載入前由 `DataRegistry` 驗證對應檔案存在性：

1. `data/manifests/tiles_manifest.json`
   ```json
   {
     "dataVersion": "2026-12-19.1",
     "tiles": {
       "cls_s1_1B": {
         "packId": "cls_s1",
         "tileCode": "1B",
         "zoneJson": "res://data/packs/cls_s1/tiles/1B.json",
         "image": "res://assets/packs/cls_s1/maps/1B.webp",
         "zoneCount": 8,
         "hasHoles": false,
         "supported": true,
         "uncertain": []
       },
       "fan_wd_1R": {
         "packId": "fan_wd",
         "tileCode": "1R",
         "zoneJson": null,
         "image": "res://assets/packs/fan_wd/maps/1R.webp",
         "supported": false,
         "unsupportedReason": "NO_ZONE_JSON"
       }
     }
   }
   ```
2. `data/manifests/characters_manifest.json`：以 `id` 為鍵，映射 `packId`、`standee`、`full`、`idCard`、`dashboard`（目前全 `null`，原樣保留）、`skillIds`、`missingAssets[]`。
3. `data/manifests/equipment_manifest.json`：以 `id` 為鍵，映射 `packId`、`deck`、`count_total`（未核實留 `null`）、`image`、`card`、`verified`、`unverified_fields[]`；`King's Mace` 獨立保留於 `unclassified` 區塊，絕不自動塞入任何套裝牌組。
4. `data/manifests/spawn_manifest.json`：以 `packId`＋`card_number` 為鍵，記錄 `category`、`rows`（藍/黃/橙/紅四級數量）、`image`、`uncertain`、`missingCardNumbers[]`（例如 Fantasy 特殊 spawn 缺 `#267–284`）。
5. `data/manifests/tokens_manifest.json`：以 `id` 為鍵，映射 `packId`、`category`、`category_uncertain`、`image`（指向 repaired 版本）、`count: null`（絕不猜數量，完全依 mission setup 擺放）。

## 5. Schema 驗證與錯誤回報規則

- Converter 內建嚴格驗證器：
  - 必要欄位缺失、型別錯誤（如 `polygonNorm` 非座標陣列、`tilesNeeded` 找不到對應 tile ID）、或 `image` 路徑指向不存在圖檔 → **立即記錄精確錯誤 `[ERROR] <file> :: <record_id> :: <field> — <reason>`**。
  - `null` / `uncertain` / `inferred` / `guessed` → **視為合法缺口（不報致命錯、絕不填預設假值）**，自動歸入 `data/manifests/gap_report.json` 並於開局預檢清單向玩家標示。
- **PackComposer 載入前檢查**：開局選完套裝後，先核對該套裝所需 tile（是否全部 `supported: true`）、裝備/spawn/token/角色缺圖與 `uncertain` 數目，清楚列出讓玩家確認才進場；未勾選套裝的特殊怪（如老鼠王）、裝備、角色一律不載入。

## 6. 數據版本號（`data/data_version.json`）

- 每次執行 converter 自動輸出：
  ```json
  {
    "dataVersion": "2026-12-19.1",
    "converterVersion": "0.1.0",
    "canonicalDriveDate": "2026-12-19",
    "generatedAtUtc": "2026-12-20T01:40:00Z",
    "packs": ["cls_s1", "fan_bp"]
  }
  ```
- 主選單底部與設定頁常駐顯示 `Data: <dataVersion>`，且同步寫入每一份存檔封包，方便日後對照重現任何 bug。
