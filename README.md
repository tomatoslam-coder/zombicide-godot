# Zombicide Tactical Engine (Godot 4.7.2)

離線版 Zombicide 戰術桌遊引擎（目標裝置：**iPad** 與 **Android 手機**，橫屏觸控優先，即時 Atomic 存檔）。

## 目前階段
- **Step 1 — Godot 專案骨架、Build-time Converter、離線真實素材連結（BP + S1）與 Atomic 存檔驗證**
- 詳細設計文件：
  - [01_godot_architecture.md](docs/01_godot_architecture.md) — Godot 4.7.2 架構、場景、Autoload 與核心分離
  - [02_data_pipeline_and_manifest.md](docs/02_data_pipeline_and_manifest.md) — Build-time Converter、Manifest 與 Schema 驗證
  - [03_save_and_export_plan.md](docs/03_save_and_export_plan.md) — Atomic 即時存檔、備份回復與 Android / iPad 匯出流程
  - [04_gap_inventory_and_web_diff.md](docs/04_gap_inventory_and_web_diff.md) — 舊網頁版差距表與完整 Drive 數據缺口清單

## 本機操作指南

### 1. 開啟專案
- 安裝 **Godot 4.7.2-stable**（Standard GDScript 版，非 .NET），直接開啟本目錄的 `project.godot`。

### 2. 重跑 Build-time Converter（Drive 更新時同步）
```bash
# Step A: 將 Google Drive canonical linked JSON 與 P1 素材鏡像至本機快取（不入 Git）
python3 tools/sync_drive_mirror.py --workers 10

# Step B: 執行冪等 Converter（Schema 驗證 + 圖像縮放壓縮 + 輸出 Manifest 與缺口清單）
python3 tools/convert_drive_data.py
```
- 輸出檔（`data/` 與 `assets/packs/`）全由 converter 自動產生，**請勿手改輸出檔**；原始 Drive JSON 更新後重跑即可同步。

### 3. 執行 Headless 自動化測試
```bash
godot --headless --path . -s res://tests/run_tests.gd
```

### 4. 產出手機橫屏 (844×390) 與 iPad (1180×820) 實機截圖
```bash
xvfb-run -a -s "-screen 0 1440x1024x24" godot --rendering-driver opengl3 --path . --resolution 844x390 -- --open-mission=fan_bp_q0 --screenshot=/tmp/bp_mobile.png
xvfb-run -a -s "-screen 0 1440x1024x24" godot --rendering-driver opengl3 --path . --resolution 1180x820 -- --open-mission=fan_bp_q0 --screenshot=/tmp/bp_ipad.png
```

### 5. Export Android APK / iPad Xcode Project
```bash
# Android Debug APK（需本機設定 Android SDK 與非入庫 debug keystore）
godot --headless --path . --export-debug "Android Debug APK" build/zombicide_step1_debug.apk

# iPad / iOS：請於 macOS 安裝 Godot 4.7.2-stable + Export Templates，
# 選取 preset "iOS / iPadOS (Xcode Project)" 匯出 .xcodeproj 後以 Xcode 簽名安裝至 iPad。
```
