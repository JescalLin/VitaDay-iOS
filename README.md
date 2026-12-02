# VitaDay

用 VitaDay 記錄飲水、用藥、身高體重和運動。支援 **iOS／iPadOS 26.0 以上**，紀錄保存在裝置上，使用 VitaDay 無須建立帳號。

## 用免費 Apple ID 安裝

> **升級前**，先在舊版 VitaDay 的「我的」匯出完整 JSON 備份。若換了簽署帳號或安裝方式，可以在新版把紀錄匯回來。

1. 在 GitHub 開啟 **Actions → Build iOS IPA → Run workflow**。如果從 ZIP 開始，先把原始碼上傳到自己的 GitHub repository，並保留 `.github/workflows/build-ipa.yml`。
2. 保持 `sign_ipa` **關閉**。如果要從小工具直接打卡，保留 `interactive_widget` **勾選**。點 **Run workflow**。
3. 建置完成後，到該次執行的 **Artifacts** 下載 `VitaDay-IPA`，解壓縮取得 `VitaDay.ipa`。
4. 用自己的 Apple ID 和側載工具安裝 IPA。如果 SideStore 詢問如何處理延伸模組，選擇**保留延伸模組，並為每個延伸模組註冊 App ID**，這樣才能加入 VitaDay 小工具。

## 日常使用

| 到哪裡 | 可以做什麼 |
| --- | --- |
| 今日 | 用藥和運動完成打卡。當日安排與週一至週日課表優先顯示該日期的 COROS 排程，沒有課表時沿用本機安排。點日曆可查看過去日期。 |
| 飲水 | 點飲品記錄毫升數，查看每日總量。在「飲品與容量」可自訂飲品、容量、排序和每日目標。 |
| 計畫 | 每週運動優先顯示本週 COROS 課表。點選星期可編輯本機備用安排。可自訂用藥、管理保健品分類或匯入內建範本。 |
| 紀錄 | 查看近 7 天或近 30 天的睡眠，以及有飲水紀錄日的每日最高、最低與平均飲水量。每日紀錄列出已服用和略過的品項，點日期可看完整明細。運動月曆可查看週跑量及月跑量。 |
| 我的／紀錄 → 健康報告 | 依年度填寫及比較結果，點欄位旁的滑桿圖示可自訂參考值。到「管理分類與排序」可拖動排序，或左滑自訂分類以重新命名及刪除。左滑自訂項目可編輯及刪除。 |
| 我的 → InBody | 選擇量測日期，依分類填寫 InBody 結果，並與另一個已儲存日期比較。可自訂項目、單位與參考值。欄位參考 [InBody 770 官方手冊](https://nl.inbody.com/wp-content/uploads/2019/03/770_manual_ENG_C_150520.pdf#page=31)。 |
| 我的 → 提醒設定 | 設定用藥、飲水和運動提醒。允許通知後，可發送 5 秒測試通知。 |
| 我的 → 本機資料 | 查看、匯出或還原自動 JSON 備份，也可手動匯入 JSON 和匯出用藥 CSV。匯入與還原會取代本機資料，並先保留取代前的資料。 |

VitaDay 在首次開啟和資料變更後自動備份完整 JSON，包含年度健檢結果、InBody 量測與身高體重紀錄，以及自訂項目、參考值與分類順序。備份保留最近 7 個有資料更新的日期，每天一份，可從「我的 → 本機資料 → 自動 JSON 備份」匯出到「檔案」。

如果通知權限已關閉，可在「提醒設定」點「開啟系統通知設定」，再開啟「允許通知」。

## 加入主畫面小工具

先開啟 VitaDay，再長按 iPhone 主畫面，選「編輯 → 加入小工具」並搜尋 **VitaDay**。可選「飲水進度」或「飲水與用藥打卡」。

「飲水進度」顯示今日總量、每日目標和進度條。App 和小工具使用同一個 App Group 時，點水杯、豆漿或其他自訂飲品即可打卡。小、中、大尺寸會依飲品排序顯示前 **2、4、8** 項。

若側載工具拒絕 App Groups，取消 `interactive_widget` 後重新建置。小工具仍可用來開啟 VitaDay 打卡。

## 用捷徑同步 Apple 健康水分

免費側載版透過 iPhone 的「捷徑」寫入 Apple 健康。只需設定一次。

1. 到 VitaDay 的「飲水 → 用捷徑同步 Apple 健康」，選好起始時間並允許捷徑取得紀錄。若已手動寫入健康，從最後一筆之後開始。
2. 在「捷徑」建立 **VitaDay 水分同步**，加入 VitaDay 的「取得待同步飲水紀錄」。
3. 回到「加入動作」的搜尋欄，搜尋「重複」，選 Apple 內建的 **「重複每一個」**（Repeat with Each）。把這個動作的輸入設為上一步的結果。 [Apple 的重複動作說明](https://support.apple.com/zh-hk/guide/shortcuts/apdc11deb2c1/ios)
4. 在「重複每一個」和「結束重複」之間，依序放入以下兩個動作。

   - **記錄健康樣本**，類型選「水分」、單位選 `mL`，值用「重複項目 → 毫升數」，日期用「重複項目 → 飲水時間」。
   - **標記飲水已同步**，選「重複項目」作為飲水紀錄。

5. 解鎖 iPhone 後手動執行一次並授權寫入，再到「健康 → 瀏覽 → 營養 → 水分」查看。

想自動同步，可在「捷徑 → 自動化」設定離開 VitaDay 時立即執行。同步時需解鎖 iPhone。小工具打卡會在捷徑下次執行時送出。 [Apple 捷徑自動化說明](https://support.apple.com/zh-tw/guide/shortcuts/apd602971e63/ios)

捷徑中斷時，重跑前先確認最後一筆是否已寫入「健康」，避免重複。要刪除已同步的紀錄，可在「健康」手動刪除。

## 同步 COROS

在「我的 → COROS 訓練」點「連結 COROS」。完成瀏覽器授權後回到 VitaDay。之後每次開啟 App 或切回前景，都會自動更新課表、活動和睡眠。也可在同一頁點「立即同步」。

每次開啟 App 會更新課表和近期的活動與睡眠。首次同步會先讀取最近 30 天，再分批補抓歷史活動與睡眠。中斷時，下次會從儲存的進度接續。平時會重查最近 7 天，補上晚傳的紀錄。睡眠依 COROS 的起床日期整理，活動依 ID 更新，跑量只計一次。已匯入的歷史可在「我的 → COROS 訓練」查看。 [COROS 同步資料說明](https://github.com/coroslab/COROS-MCP/blob/main/docs/en/tools.md)

## 進階建置

<details>
<summary>Mac 本機建置或直接使用 HealthKit</summary>

**Mac 本機建置**　安裝 Xcode 27 和 XcodeGen（`brew install xcodegen`），執行 `bash scripts/build.sh`，輸出 `dist/VitaDay.ipa`。

**直接使用 HealthKit**

1. 用支援 HealthKit 和 App Groups 的 Apple Developer Program 團隊建立兩個 App ID，分別對應 `project.yml` 的主 App 和小工具。兩個目標使用同一個 App Group，主 App 另外啟用 HealthKit。
2. 為主 App 和小工具各建立一份包含目標裝置的 Development 或 Ad Hoc 描述檔，搭配同一張簽署憑證。在 GitHub 的 **Settings → Secrets and variables → Actions** 加入下列 Secrets。

   | Secret | 內容 |
   | --- | --- |
   | `VITADAY_CERTIFICATE_BASE64` | 包含私鑰的簽署憑證 `.p12`，轉成 Base64 |
   | `VITADAY_CERTIFICATE_PASSWORD` | `.p12` 匯出密碼 |
   | `VITADAY_APP_PROFILE_BASE64` | 主 App 描述檔，轉成 Base64 |
   | `VITADAY_WIDGET_PROFILE_BASE64` | 小工具描述檔，轉成 Base64 |

3. 執行 **Build iOS IPA** 時勾選 `sign_ipa`，下載 `VitaDay-Signed-IPA` 並保留原簽章安裝。若缺少簽署資料，可在該次執行的 Summary 查看，Actions 會改產生 `VitaDay-IPA`。
4. 安裝後，到「飲水」或「我的」點「同步飲水到 Apple 健康」，允許寫入水分。

在 Mac 上可用 `xcodegen generate --spec project-signed.yml` 產生支援 HealthKit 的 Xcode 專案。 [Apple 的 HealthKit 設定說明](https://developer.apple.com/documentation/xcode/configuring-healthkit-access)

</details>

作者為 Jescal Lin 與 GPT-6.2。
