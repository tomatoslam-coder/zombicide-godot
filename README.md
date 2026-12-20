# Zombicide Tactical Engine (Godot 4.7.2)

離線版 Zombicide 戰術桌遊引擎（目標裝置：**iPad** 與 **Android 手機**，橫屏觸控優先，即時 Atomic 存檔）。

## 目前階段
- **Step 0 — 架構設計、數據管線規格與可行性證明（不含玩法與批量素材）**
- 詳細文件：
  - [01_godot_architecture.md](docs/01_godot_architecture.md) — Godot 4.7.2 架構、場景、Autoload 與核心分離
  - [02_data_pipeline_and_manifest.md](docs/02_data_pipeline_and_manifest.md) — Build-time Converter、5 類 Manifest 與 Schema 驗證
  - [03_save_and_export_plan.md](docs/03_save_and_export_plan.md) — Atomic 即時存檔、備份回復與 Android / iPad 匯出流程
  - [04_gap_inventory_and_web_diff.md](docs/04_gap_inventory_and_web_diff.md) — 舊網頁版差距表與完整 Drive 數據缺口清單

## 本機執行與測試指令

```bash
# 1. 執行 Headless 自動化測試（零圖形依賴）
godot --headless --path . -s res://tests/run_tests.gd

# 2. 產出手機橫屏 (844x390) 與 iPad 橫屏 (1180x820) 截圖
xvfb-run -a -s "-screen 0 1440x1024x24" godot --rendering-driver opengl3 --path . --resolution 844x390 -- --screenshot=/tmp/mobile.png
xvfb-run -a -s "-screen 0 1440x1024x24" godot --rendering-driver opengl3 --path . --resolution 1180x820 -- --screenshot=/tmp/ipad.png

# 3. 匯出 Android Debug APK（需本機配置 Android SDK 與非入庫 debug keystore）
godot --headless --path . --export-debug "Android Debug APK" build/zombicide_step0_debug.apk
```

## 數據更新流程（Step 1 起啟用）
- Google Drive `04_Data_Schemas/linked/` 為唯一權威資料來源。
- 原始資料更新後，重新執行 `tools/convert_drive_data.py` 即可同步產出 `data/packs/`、`data/manifests/` 與 `data/data_version.json`。
