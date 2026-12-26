# VitaDay Sport · 1.19 (21)

本機運動與健康紀錄。開啟即可操作，沒有 VitaDay 登入或後端。兩個平台使用同一份 App/Vita.html 與本機檔案儲存。資料不會在兩台手機間自動同步。

## 日常使用

- 今日的七格可開啟任一天的跑步、鞋款、影片及睡眠。按助理旁的「換句話」切換課表、睡眠、跑鞋與語錄。每日上限 100 XP，每 500 升一級。運動和未隱藏的飲水、補充品、升級加成平分 XP。關閉選項保留資料。
- 我的可切換手錶。iOS 使用內建 COROS 授權及同步，Android 透過 COROS 授權後請回 App 完成同步。Garmin 使用 [個人 API 金鑰](https://developer.garmin.com/gc-developer-program/personal/personal-api/)，直接向 Garmin 要求活動、睡眠、HRV 等。金鑰放在 iOS 鑰匙圈或用 Android Keystore 保護。沒有 API 權限時可匯入 TCX 跑步摘要或手動補登。Android 14 以上另可授權 Health Connect 讀取近 30 天跑步和睡眠，取決於其他 App 是否寫入。同步時同一來源用活動 ID 更新，手動輸入與跨來源重複的運動請避免再次登錄。
- 訓練可儲存 1.5 公里至全馬的全力成績，以近 183 天最佳 VDOT 推算配速，公開跑力表 v4 估值另列。測試基準為 10 km 45:00，VDOT 45.26、v4 47.58。未取得即時跑力專有模型。每日安排優先採用單日微調、手錶排程、週期、每週設定。空白日參考實績、睡眠、恢復與近期已跑活動，沒有手錶恢復時間時可在補登填寫。建議僅供訓練參考。
- 備賽提供 5K、10K、半馬、全馬各三種自編訓練範本，參考丹尼爾斯及漢森原則，並有基礎完賽模式。選週一、週數、跑日、起始週量與比賽日即可建立。點課表日可微調或還原，強度由目前實力換算。套用只影響 App 內週期。請依自身經驗與能力調整。
- 跑鞋可設起始公里、用途、提醒里程，用每次活動選鞋累積，改選自動移轉。來源回傳鞋名時可帶入，未回傳需手動指定。退役保留紀錄。
- 跟練可單支加入、自由觀看或安排日期。內含壺鈴清單 PLYIXFg29-8qj1vDNI6GZNjaPdQkJsdeSb。首次連網嘗試公開摘要，最多 15 支，不能代表完整順序。可在「排序與編輯 → 展開並排課」提供 YouTube Data API 金鑰以取得原始順序，或直接開啟完整清單。私人影片依 YouTube 帳號權限，不公開連結請自行保管。播放交給 YouTube，廣告、背景與子母畫面依官方支援。
- 「匯出課程」產生 UTF-8 JSON，format 為 VitaDay.Courses，version 為 1。items 依序包括 order、title、url、date（YYYY-MM-DD 或空白）、series 與 note。兩版均可匯入，不包含健康資料、授權和進度。

## 建置與資料

Codemagic 選 main 的 vitaday-ipa。App ID 沿用舊版，iOS 26 起側載請使用同一 Apple 帳號重簽並保留 Widget。水分由原有捷徑同步，此流程不開啟 HealthKit。原生備份在「我的」保留，與新版運動檔案分開。升級請覆蓋安裝，解除安裝會移除本機儲存。Android 首版提供運動主流程、打卡、飲水、補充品與身體紀錄，沒有移植 iOS 專屬小工具、捷徑、完整檢查報告及舊版備份。

Android 9 起需新版系統 WebView。以 Android SDK 35 以上、JDK 17 及 build-tools 執行 bash build-android.sh。APK 測試簽章預設每次重新產生，日後要原地更新需自行固定私有簽署金鑰。CI 支援 VITADAY_ANDROID_KEYSTORE（base64 PKCS12）與 VITADAY_SIGN_PASS。請勿提交金鑰。

## 延伸資料

[漢森訓練原則](https://lukehumphreyrunning.com/wp-content/uploads/2019/11/sample_HHM.pdf) · [跑力參考](https://kfcs.tw/tools/running/run-power/) · [YouTube 清單](https://developers.google.com/youtube/data/reference/rest/v3/playlistItems/list) · [Health Connect](https://developer.android.com/health-and-fitness/health-connect/features/sleep-sessions)

助理短句以繁中意譯和觀念整理呈現。[基普喬格](https://www.youtube.com/watch?v=Eyh5B3ihD7U) · [大迫傑](https://www.sakaimed.co.jp/advance/interview/osakosuguru-2/) · [David Goggins](https://tim.blog/2022/10/29/insights-from-dr-matthew-walker-adam-grant-atul-gawande-diana-chapman-and-rich-roll-david-goggins-transcript/) · [James Clear](https://jamesclear.com/quotes/from-atomic-habits-2) · [成長心態](https://ctl.stanford.edu/students/growth-mindset)
