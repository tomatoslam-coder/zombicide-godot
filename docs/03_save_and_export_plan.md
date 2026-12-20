# 03 — 即時存檔設計與 Android / iPad Export 詳情（Step 0/1/2 完整版）

## 1. 離線即時存檔設計（`user://`）

### 1.1 架構取捨：全狀態 Snapshot（主存檔）vs Event Log
- **採用全狀態 Snapshot（JSON Envelope）＋ 10 步 Undo Ring**，捨棄純 Event Sourcing。
  - **理由**：桌遊規則迭代時，事件重播極易因小改動造成歷史存檔分叉；全狀態 Snapshot 讀檔 O(1) 瞬間恢復，且搭配完整 RNG `seed`＋`state` 同樣能精準重現任意一粒骰子的 bug。

### 1.2 存檔封包結構（`user://active_match.json`）
```json
{
  "schemaVersion": 1,
  "dataVersion": "2026-12-19.68c89b7b",
  "savedAtUnix": 1797728400,
  "checksumSha256": "<canonical_json_sha256>",
  "payload": {
    "mode": "SOLO",
    "activePlayerId": "p1",
    "players": [{ "id": "p1", "name": "Player 1", "survivorIds": [] }],
    "rngSeed": 20261220,
    "rngState": 148293741289,
    "packId": "fan_bp",
    "missionId": "fan_bp_q0",
    "activeZone": "9R_z_s3",
    "apLeft": 3,
    "turn": 1,
    "phase": "PLAYER_MOVE_PREVIEW"
  }
}
```
- **預留二人同機 Pass-and-Play**：`mode`、`activePlayerId`、`players[].survivorIds` 已納入核心結構。
- **Atomic 寫入＋校驗＋備份回復**（實作於 [`../scripts/core/save_codec.gd`](../scripts/core/save_codec.gd)）：
  1. 計算 canonical JSON（整數浮點正規化＋key 排序）之 `SHA-256`。
  2. 寫入 `user://active_match.json.tmp` 並 `flush()` + `close()`。
  3. 讀回 `.tmp` 重新驗證 JSON 與 `SHA-256`。
  4. 複製現有 `active_match.json` → `user://active_match.json.bak`。
  5. `DirAccess.rename_absolute()` 原子替換 `.tmp` → `active_match.json`。
  6. 主檔損毀時自動驗證並回復 `.bak`，並於 UI 提示（絕不靜默開新局）。

---

## 2. Android Export 詳情（已於 Linux VM 實測出檔並通過 `apksigner` 驗證）

| 項目 | Step 1 APK | Step 2 APK |
| :--- | :--- | :--- |
| 格式 | **APK**（非 Gradle 快速封裝；日後上架 Play Store 才轉 AAB） | **APK** |
| 檔名（不入 Git） | `zombicide_step1_debug.apk` | `zombicide_step2_debug.apk` |
| 大小 | **58 MB**（`arm64-v8a`，含 BP+S1 全套離線 WebP 與 JSON） | **58 MB**（`arm64-v8a`） |
| SHA-256 | `6bfe51c4df9fcd8f7e68ebd44ea9fc7240efb2f077f57a319062d8904662f39c` | `10527295abd57d118414e1c9e3d4cfb19bef84c8fb8222f91b12f6f591dcb1d1` |
| Package Name | `com.zombicide.tactical` | `com.zombicide.tactical` |
| Min SDK / Target SDK | 預設模板 minSdk 24（Android 7.0+）／`targetSdkVersion: 36` | minSdk 24／`targetSdkVersion: 36` |
| 網路權限 | **無**（`aapt2 dump badging` 確認 0 筆 `INTERNET` 權限） | **無**（100% 離線） |
| 簽名 | Debug 簽名（`apksigner verify` v2＋v3 `Verifies`） | Debug 簽名（v2＋v3 `Verifies`） |

- **Keystore 保存規範**：Debug 測試用臨時 keystore 僅存於 VM `/tmp/`，Release keystore 由 Frankie 本機保管；[`.gitignore`](../.gitignore) 已強制排除 `*.keystore`、`*.jks`、`*.p12`、`*.mobileprovision`、`*.apk`，**絕不提交至 Git**。
- **Frankie 安裝試玩步驟**：
  1. 取得 APK（經由 GitHub Release 或 Drive 傳至 Android 手機）。
  2. 手機開啟「安裝未知來源應用程式」權限，直接點擊 APK 安裝即可離線試玩（或插 USB 以 `adb install -r zombicide_step2_debug.apk` 覆蓋安裝，保留 `user://` 存檔）。

---

## 3. iPad / iOS 分工逐項（MacBook M1 + Xcode）

| 步驟 | 負責方 | 說明 |
| :--- | :--- | :--- |
| 1. 維護 `export_presets.cfg` iOS preset、橫屏 Safe Area、原生 1:1 縮放（`1180×820`）與全離線 PCK | **AG（Linux VM）** | 已完成；所有 iOS preset 設定與無網路權限已入 repo |
| 2. 在 MacBook M1 安裝同版 **Godot 4.7.2-stable** + Export Templates | **Frankie（MacBook M1）** | 因為 Apple 強制 iOS/iPadOS 編譯與簽名必須在 macOS + Xcode 完成，Linux VM 無法直接簽署 `.ipa` |
| 3. `git pull` 本 repo → Godot 開啟 `project.godot` → `Project → Export → iOS / iPadOS (Xcode Project)` 匯出 `.xcodeproj` | **Frankie（MacBook M1）** | 產生可直接開啟的 Xcode 專案（已打包離線 PCK） |
| 4. 用 Xcode 開啟 `.xcodeproj` → `Signing & Capabilities` 選取 Apple ID Team → USB 連 iPad → 按 `Run` 安裝 | **Frankie（MacBook M1 + Xcode）** | 首次需於 iPad `設定 → 一般 → VPN 與裝置管理` 信任開發者證書 |

- **免費 Apple ID 7 日限制處理**：
  - 免費帳號簽名 **7 日過期**且同時最多 3 個自簽 App。
  - **免費解法**：每 7 日插線喺 MacBook M1 Xcode 再按一次 Run（或於 iPad 裝 SideStore 經 Wi-Fi 自動續簽）。
  - **長期家庭解法**：付費 Apple Developer Program（US\$99/年）可用 **TestFlight（90 日有效、免插線）** 或 Ad-Hoc（1 年有效）。
- **覆蓋安裝保留 Save 驗證方式**：
  - 只要維持相同 `bundle_identifier`（`com.zombicide.tactical`）與相同簽名 Team，在 Xcode 直接覆蓋安裝新版本時，iPadOS 會完整保留 App sandbox 內的 `Documents/`（即 Godot `user://active_match.json` 與 `.bak`）。
  - 驗收步驟：先開 `fan_bp_q0` 走一步確認 `Atomic Save OK` → 強制上滑關閉 App → 在 Xcode 重新 Run 覆蓋安裝新版 → 開啟 App 確認主選單出現 **`Resume fan_bp_q0`** 並還原至同一格與同一 AP。
