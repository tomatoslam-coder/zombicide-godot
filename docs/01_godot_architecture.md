# 01 — Godot 4.7.2 專案架構設計（Step 0）

## 1. 引擎版本與語言選型

- **Godot 版本**：`4.7.2-stable`（官方編譯 `4.7.2.stable.official.ed1daf0bf`）
  - **原因**：相較剛發佈的 `4.8.0`，`4.7.2` 已經過兩個修正小版（`.1` / `.2`），對 Android SDK 33–35 與 iOS/iPadOS Xcode 匯出穩定度最高。
  - **渲染器**：`gl_compatibility`（Mobile + Desktop 一致），在舊款 iPad 與中階 Android 手機上最省電、零 Vulkan 驅動崩潰風險，且 2D 戰術桌遊不需要 Forward+ 3D 光照。
- **程式語言**：**GDScript**
  - **原因**：原生支援 `--headless` 測試、零 C#/.NET AOT 行動端體積膨脹（實測空場景 `arm64-v8a` APK 僅 27 MB，比 Mono 少超過一半）、免除 iOS JIT 限制、與 Godot 場景樹零橋接成本。

## 2. 觸控優先、原生 1:1 縮放、安全區與舒適度規範

- **目標畫面與縮放設定（已修正 Step 0 Viewport 與 Window 不一致問題）**：
  - 橫屏優先（`window/handheld/orientation=0`），採用 **`window/stretch/mode="disabled"` + `window/stretch/aspect="ignore"`**（原生 1:1 邏輯像素，**`Viewport == Window`**）：
    - **Android 手機橫屏**：Window `844×390` → Viewport **`844×390`**（絕不把 1280×720 畫布硬縮塞入細視窗；寬度 `< 1000px` 時預設收合右側卡圖抽屜，把 90% 畫面留給棋盤）。
    - **iPad 橫屏**：Window `1180×820`（及 `1366×1024`）→ Viewport **`1180×820`**（同步展開右側驗證卡圖抽屜）。
  - 字體 12–18px、觸控按鈕高度 ≥ 36–44px，完全以 Godot 彈性容器（`HBoxContainer`/`VBoxContainer`/`GridContainer`）自適應佈局。
- **安全區**：根節點 `MarginContainer` 動態讀取 `DisplayServer.get_display_safe_area()`，避開劉海、挖孔與圓角。
- **零滑鼠專屬互動**：所有操作皆為單指點擊、拖曳平移、雙指縮放，絕無 hover/右鍵/鍵盤專屬功能。
- **防暈眩與無 Emoji**：嚴禁彩色 Emoji 圖示；嚴禁畫面閃爍、震屏、快速 zoom；所有鏡頭與單位移動採平滑緩動並可點擊略過。

## 3. 場景劃分（Scenes）

| 場景路徑 | 職責 | 備註 |
| :--- | :--- | :--- |
| `scenes/main_menu.tscn` | 主選單：選擇系列（S1 / BP 優先）、繼續上次戰局、顯示數據版本號 | Step 0 已建骨架 |
| `scenes/mission_select.tscn` | 套裝勾選（PackComposer）、任務列表、載入前 Manifest 缺口與 `uncertain` 預檢清單 | Step 1+ |
| `scenes/tactical_board.tscn` | 棋盤主畫面：地圖 tile 底圖、多邊形 Zone（支援 holes/multi-polygon）、門禁與 token、Standee、頂部緊湊狀態列與底部行動列 | Step 2+ |
| `scenes/survivor_sheet.tscn` | 角色卡／裝備槽（5 格或 8 格＋獨立 3-HP）／交易／升級選技抽屜 | Step 2+ |
| `scenes/match_result.tscn` | 勝利／敗北結算、通關紀錄寫入、返回主選單 | Step 3+ |

## 4. Autoload 清單（嚴格單一職責）

| Autoload | 檔案路徑 | 單一職責 |
| :--- | :--- | :--- |
| `DataRegistry` | `scripts/autoload/data_registry.gd` | 按需載入指定 pack 與 5 類 Manifest、回報缺圖與 `null` 清單、對外提供 `DATA_VERSION` |
| `GameState` | `scripts/autoload/game_state.gd` | 持有目前對局狀態（純 Dictionary）、預留 `players[]` 歸屬（二人同機用）、RNG `seed`/`state`、10 步 Undo Ring |
| `SaveManager` | `scripts/autoload/save_manager.gd` | 每次動作／骰子／階段轉換即時呼叫 `SaveCodec` 進行 atomic 寫入 `user://`、壞檔自動回復 `.bak` 並發送提示訊號 |
| `AudioManager` | `scripts/autoload/audio_manager.gd` | 離線音效播放與靜音設定（無網路依賴） |

## 5. 規則核心與顯示層嚴格分離

- `scripts/core/` 內所有類別（如 `SaveCodec`、未來 `PackComposer`、`TileAssembler`、`CombatResolver`、`ZombieAI`、`RuleEngine`）**一律繼承 `RefCounted` 且禁止引用任何 `Node` / `Control` / `Node2D` / `SceneTree`**。
- 目標：所有規則測試皆可透過 `godot --headless --path . -s res://tests/run_tests.gd` 在 1–2 秒內執行完畢，完全脫離顯示卡與畫面。
