# 03 — 即時存檔設計與 Android / iPad Export 可行性報告（Step 0）

## 1. 離線即時存檔設計（`user://`）

### 1.1 架構取捨：全狀態 Snapshot（主存檔）vs Event Log
- **採用全狀態 Snapshot（JSON Envelope）＋ 10 步 Undo Ring**，捨棄純 Event Sourcing。
  - **理由**：桌遊規則迭代時，事件重播極易因小改動造成歷史存檔分叉；全狀態 Snapshot 讀檔 O(1) 瞬間恢復，且搭配完整 RNG `seed`＋`state` 同樣能精準重現任意一粒骰子的 bug。

### 1.2 存檔封包結構（`user://active_match.json`）
```json
{
  "schemaVersion": 1,
  "dataVersion": "2026-12-19.1",
  "savedAtUnix": 1797728400,
  "checksumSha256": "<canonical_json_sha256>",
  "payload": {
    "mode": "SOLO",
    "activePlayerId": "p1",
    "players": [
      { "id": "p1", "name": "Player 1", "survivorIds": ["fan_clovis", "fan_nelly"] }
    ],
    "rngSeed": 20261220,
    "rngState": 148293741289,
    "loadedPacks": ["fan_bp"],
    "missionId": "fan_bp_q0",
    "turn": 1,
    "phase": "PLAYER",
    "zones": {},
    "survivors": [],
    "zombies": [],
    "decks": {}
  }
}
```
- **預留二人同機 Pass-and-Play**：`mode`、`activePlayerId`、`players[].survivorIds` 已納入核心結構，早期 Step 預設單人 `SOLO`，之後接二人輪流無須大改存檔格式。
- **骰子重現性**：`GameState` 統一使用單一 `RandomNumberGenerator` 實例，每次動作前／擲骰後將 `rng.seed` 與 `rng.state` 寫入狀態（Step 0 Headless Test #4 已驗證完全一致重播）。

### 1.3 即時觸發、Atomic 寫入、校驗與備份回復
- **自動存檔觸發點**：每個玩家動作、每粒骰子結算、每個階段轉換（Player → Zombie → Spawn → End）之後立即呼叫 `SaveManager.save_now()`，不設手動存檔依賴。
- **Atomic 寫入流程**（已於 `scripts/core/save_codec.gd` 實作並通過 Headless Test #1–#3）：
  1. 計算 canonical JSON（整數浮點正規化＋key 排序）之 `SHA-256`。
  2. 寫入 `user://active_match.json.tmp` 並 `flush()` + `close()`。
  3. 讀回 `.tmp` 重新驗證 JSON 解析與 `SHA-256`（失敗即刪 `.tmp` 並保留原檔）。
  4. 將現行 `active_match.json` 複製備份至 `user://active_match.json.bak`。
  5. 以 `DirAccess.rename_absolute()` 原子替換 `.tmp` → `active_match.json`。
- **壞檔回復**：開局讀檔若主檔斷電截斷或校驗失敗，自動驗證 `.bak` 並回復，同時發出 `SaveManager.backup_recovered` 訊號彈出提示視窗告知玩家已回復至上一步，**絕不靜默開新局**。
- **版本遷移（Migration）**：讀檔時依 `schemaVersion` 依序執行純函式升級管線（`migrate_v1_to_v2`...）。
- **Undo Ring**：記憶體保留最近 **10 步**深拷貝快照（擲骰前可悔棋或依規則限制）。

---

## 2. Export 可行性報告（Android & iPad / iOS）

### 2.1 Android（✅ 已於本機 Linux VM 實測打通！）
- **實測結果**：已使用 Godot `4.7.2-stable` + `/opt/android-sdk`（build-tools `33.0.2`/`34.0.0`/`35.0.0`）+ 臨時 debug keystore（位於 `/tmp/zombicide_debug.keystore`，不入 repo），成功輸出並驗證簽名：
  - 檔案：`build/zombicide_step0_debug.apk`（`arm64-v8a`，**27 MB**，已關閉 `INTERNET` 與 `ACCESS_NETWORK_STATE` 權限，100% 離線）
  - 驗證：`/opt/android-sdk/build-tools/35.0.0/apksigner verify --verbose` → **`Verifies`（APK Signature Scheme v2 & v3 通過）**
- **APK vs AAB**：
  - 開發期與個人 Android 手機直接安裝：**APK**（非 Gradle 快速封裝，15 秒內出檔）。
  - 未來若上 Google Play：**AAB**（需於 `export_presets.cfg` 開啟 Gradle Build 並指定 `min_sdk=26`, `target_sdk=35`）。
- **Keystore 安全規範**：`.gitignore` 已強制排除 `*.keystore`, `*.jks`, `*.p12`, `*.mobileprovision`, `*.cer`, `*.pem`；Release keystore 由用戶本機保管，絕不提交至 Git。

### 2.2 iPad / iOS（明確分工與 Apple 簽名限制）
- **AG（Linux VM）可完成的部分**：
  - 維護 `export_presets.cfg` 內 `iOS / iPadOS (Xcode Project)` preset（純橫屏、離線無網路權限、Bundle ID）。
  - 確保所有場景在 `1180×820` / `1366×1024` 橫屏與 Safe Area 下正常顯示，且零依賴 Android 專屬 API。
  - 輸出完整可直接在 macOS 匯出的 Godot 專案 repo 與離線數據包。
- **必須由用戶於 macOS 本機完成的部分（Linux VM 物理限制）**：
  - Apple 規定 iOS/iPadOS `.ipa` 編譯與簽名必須在 **macOS + Xcode** 上執行（需 Apple Provisioning Profile 與開發者證書），Linux 環境無法直接產出已簽署的 iPad `.ipa`。
  - 步驟：在 Mac 安裝同版 Godot `4.7.2-stable` + Export Templates → `Export Project` 選 `iOS / iPadOS` 產出 `.xcodeproj` → 用 Xcode 開啟並選擇 Team 簽名 → 插線直接 Run 到 iPad。
- **無付費 Apple Developer 帳號（US\$99/年）嘅限制與替代方法**：
  1. **免費 Apple ID + Xcode（或 AltStore / SideStore）**：
     - 優點：完全免費，立即可裝落 iPad 同個女玩。
     - 限制：簽名 **7 日過期**（每 7 日需連 Mac 重簽，或於 iPad 裝 SideStore 經 Wi-Fi 自動續簽）；免費帳號同時最多安裝 3 個自簽 App。
  2. **付費 Apple Developer Program（US\$99/年）**：
     - 優點：可用 **TestFlight（90 日有效，免插線更新）** 或 **Ad-Hoc（1 年有效）**，最適合長期家庭使用。
