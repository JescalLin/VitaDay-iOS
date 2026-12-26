# VitaDay Sport · 1.25 (30)

## 和 VITA 聊聊

- 首頁點 VITA 或「和 VITA 聊聊」。在「我的」或對話右上設定個人 OpenAI API 金鑰、模型 ID（預設 gpt-5-mini）與對話風格。金鑰可移除，留空則保留。沒有金鑰也能用離線常用問題。API 另外計費，儲存不會呼叫模型。
- 一般問答不附加紀錄。切到「我的資料」後可先看摘要。送出時才會呼叫 OpenAI Responses API，包含問題、最多四輪近期線上對話和選定的摘要。切換模式、更新 MCP、跨日或更換來源會清空對話。App 只把對話保留在記憶體。停止等待不保證取消已送出的費用。
- COROS 已授權時可點「透過 COROS MCP 更新近 7 天」。手機只讀活動、睡眠、恢復、HRV，將可用欄位與本機紀錄比對，不查 FIT、不改課表。更新僅供本次聊天，未取得的值沿用本機；Garmin 和 Health Connect 請先同步再用本機摘要。
- 手機自用模式，不附共用金鑰。OpenAI 金鑰使用 iOS Keychain 或 Android Keystore 加密保護，僅由原生端向固定的 OpenAI HTTPS 端點送出。API 使用 store=false，仍適用供應商資料政策。金鑰不隨運動備份或課程匯出。裝置端保管有擷取風險，不適合把開發者金鑰部署給多人，對外發行應改用受控後端。
- 測試可用 node scripts/test-sport.cjs，不需提供真實金鑰。


## 任務與歷史地圖（Build 29）

- 底部「任務」可直接勾選健康項目、換題及接取跑步任務。iOS 沿用既有 66 天計畫、打卡與小工具。計時、心得與歷程仍可從同一頁開啟。Android 可開始 66 天健康任務、換題與寫心得。關閉「任務」不會清除紀錄。
- 「紀錄」可切換月曆與運動清單，選月份、運動類別或只看有地圖的活動。清單包含已匯入的非跑步活動，月目標只計跑步。軌跡保存在手機，離線可看。可選擇開啟街道底圖，僅在檢視時向 OpenStreetMap 請求當前區域圖磚，地圖資料 © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)。
- 點右上手錶名稱 → FIT 路線 → 補齊全部歷史路線。這次操作會先讀取來源可提供的歷史活動，再依序補下載戶外跑步 FIT，範圍不限 30 天。請保持 App 在前景。可暫停，重新啟動後會略過已存路線。iOS 原生 COROS 會先完成本輪活動同步再暫停路線下載。遇到額度或授權限制，請在恢復後重新點選補齊。
- 「開啟自動同步」會在更新手錶後下載本機活動缺少的路線，COROS 和 Garmin 分開設定。若第一次使用，先按一次「補齊全部歷史路線」讀取舊活動。一般同步仍保留近期健康更新，以免反覆請求整份歷史。
- COROS 每場消耗 FIT 匯出額度，遇到授權或額度限制會停止。Garmin 透過個人 API 按活動編號讀取原始 FIT 或包含 FIT 的 ZIP。下載與解壓各限 8 MiB，手機只保留簡化 GPS 路線。Android 請使用支援 DecompressionStream deflate-raw 的新版 WebView。
- 先儲存活動與健康摘要。自動下載略過室內跑、已取得路線、已確認無定位、手動移除及當日已嘗試的場次。可手動重試，手動移除的路線只可在活動明細個別恢復。切換來源不共用路線。

## Build 26

- 週曆與月曆辨識手錶課名中的 E、M、T、I、R 和 LSD。打勾代表當日已登錄跑步或手動完成。今日狀態只看今天，影片以獨立的 ▶ 標記顯示。
- 在紀錄的運動月曆點日期可預覽課表、影片、實跑與睡眠，長按半秒進入當日安排。首頁七格仍可直接點選。
- 在紀錄或我的設定月目標。每月 1 日重新累計，保留週跑量統計。舊版週目標首次讀取時乘四，之後可以修改或取消。已同步與補登跑量都會計入，請避免重複補登同一筆跑步。
- 底部的「任務」保留每日健康任務，新增單次 5K（60 XP）、累積 10K（80 XP）、跑步 3 天（100 XP）。先接任務，再用接取時的資料來源同步或補登。接取日已存在的紀錄、未來活動與排程不計入。達標後按領取獎勵，每種任務每日限領一次，可跨日累積。關閉分頁會保留紀錄。

本機運動與健康紀錄。開啟即可操作，沒有 VitaDay 登入或後端。兩個平台使用同一份 App/Vita.html 與本機檔案儲存。資料不會在兩台手機間自動同步。

## 我的成就

- 「我的」可查看 VITA、預覽 12 種造型。每 500 XP 升 1 級，最高 250 級。「我的成就」提供個人最佳、勳章及任務歷程。舊版已領獎任務只保留領獎日，更新後新增接取、放棄與完成日期。
- 5K、10K、半馬與全馬比較目前手錶來源、補登跑步與全力實績。整場成績採實際用時，允許距離多 3%，半馬及全馬下限取到小數第二位。COROS 個人紀錄可包含較長活動中的最快分段。點成績可辨識來源、日期、活動與自訂場次名稱。
- 戶外跑步可在單場明細確認下載 COROS FIT，會占用匯出額度。也可直接匯入 GPX 或 TCX，請選對場次。僅保留最多 500 個座標點供本機離線預覽，可移除。iOS 另可開啟 Apple 地圖底圖。室內跑步或缺少定位時不推算路線。

## 日常使用

- 今日的七格可開啟任一天的跑步、鞋款、影片及睡眠。按助理旁的「換句話」切換課表、睡眠、跑鞋與語錄。每日上限 100 XP，每 500 升一級。運動和已啟用的飲水、補充品、任務平分 XP。關閉選項保留資料。
- 我的可切換手錶。iOS 使用內建 COROS 授權及同步，Android 透過 COROS 授權後請回 App 完成同步。Garmin 使用 [個人 API 金鑰](https://developer.garmin.com/gc-developer-program/personal/personal-api/)，直接向 Garmin 要求活動、睡眠、HRV 等。金鑰放在 iOS 鑰匙圈或用 Android Keystore 保護。沒有 API 權限時可匯入 TCX 跑步摘要或手動補登。Android 14 以上另可授權 Health Connect 讀取近 30 天跑步和睡眠，取決於其他 App 是否寫入。同步時同一來源用活動 ID 更新，手動輸入與跨來源重複的運動請避免再次登錄。
- 訓練可儲存 1.5 公里至全馬的全力成績，以近 183 天最佳 VDOT 推算配速，公開跑力表 v4 估值另列。測試基準為 10 km 45:00，VDOT 45.26、v4 47.58。未取得即時跑力專有模型。每日安排優先採用單日微調、手錶排程、週期、每週設定。空白日參考實績、睡眠、恢復與近期已跑活動，沒有手錶恢復時間時可在補登填寫。建議僅供訓練參考。
- 備賽提供 5K、10K、半馬、全馬各三種自編訓練範本，參考丹尼爾斯及漢森原則，並有基礎完賽模式。選週一、週數、跑日、起始週量與比賽日即可建立。點課表日可微調或還原，強度由目前實力換算。套用只影響 App 內週期。請依自身經驗與能力調整。
- 跑鞋可設起始公里、用途、提醒里程，用每次活動選鞋累積，改選自動移轉。來源回傳鞋名時可帶入，未回傳需手動指定。退役保留紀錄。刪除跑鞋會移除配鞋關聯，跑步活動與距離會保留。
- 在「訓練 → 影片跟練」按壺鈴訓練課表旁的「讀取影片」，或按「匯入播放清單」貼上 YouTube 網址。預覽時每支影片有獨立的日期欄，取消勾選可跳過。點「批次排日期」選首日和間隔，會保留已填寫的日期。確認後點本週七格的日期即可播放，沒排日期也能從影片庫開啟。點影片下方的日期可加排多天、單獨改期或移除，進度按堂計算。匯出時一個日期一列。舊版整份清單會移到讀取入口，不列入課程與完成率。
- 無金鑰模式透過 YouTube 官方 IFrame 播放器取得影片順序，再查詢各片名稱。清單多、影片受限或網路異常可能導致缺項，請核對支數。清單旁「⋯」可填一次性 YouTube Data API 金鑰依分頁讀取完整清單，或貼上多支連結。授權限定的私人清單未支援。失敗不會把清單當一堂課。壺鈴清單 ID 為 PLYIXFg29-8qj1vDNI6GZNjaPdQkJsdeSb。
- 首頁使用深色獨立卡片，長按卡片上下拖曳排序，點「編輯」可隱藏或恢復卡片，不影響 XP。手錶同步的跑步活動會按日期自動打卡，過往紀錄也適用。賽事倒數以最近的未過期賽事為主。點「訓練量評估」切換 30、90、180、365 天的歷史負荷，資料只涵蓋裝置已有的紀錄。底部飲水直接開啟飲水頁。橘色小海獺會揮手、眨眼，休息時蓋被打盹。點角色切換建議，系統減少動態效果時則顯示靜態角色。
- 「匯出課程」產生 UTF-8 JSON，format 為 VitaDay.Courses，version 為 1。items 依序包括 order、title、url、date（YYYY-MM-DD 或空白）、series 與 note。兩版均可匯入，不包含健康資料、授權和進度。

## 跑鞋

新增或編輯跑鞋時可選照片，或直接貼上 HTTPS 圖片網址。網址可帶查詢參數，不需副檔名。HTTP 連結會嘗試以 HTTPS 下載。請使用可直接讀取的圖片（標準 HTTPS 連接埠、8 MiB 以內、最多 5,000 萬像素），商品頁、需登入或禁止外連的圖片可能無法讀取。預覽成功後按儲存，手機只保留長邊最多 640 像素的 JPEG。

批次匯入可以在每雙鞋加入選填欄位 `imageUrl` 或 `photoURL`。確認匯入後才下載，請使用可信任的檔案。若有圖片失敗，鞋款與里程仍會匯入，之後可個別補圖。

在「我的 → 裝備紀錄 → 匯入跑鞋」預覽 JSON，確認後只加入新鞋，重複名稱會略過。可補照片、尺碼與開始使用日。結算日當天及以前的配鞋僅保留關聯，之後才加里程。未提供提醒里程時預設為 600 公里，可自行編輯。

```json
{"format":"VitaDay.Shoes","version":1,"asOf":"2026-01-01","items":[{"name":"範例跑鞋","imageUrl":"","base":5.5,"use":"E","size":"","start":"","end":"","sports":["跑步"],"retired":false}]}
```

執行 `node scripts/test-sport.cjs` 可測試排程、匯入、卡片與里程邏輯。

## 建置與資料

Codemagic 選 main 的 vitaday-ipa。App ID 沿用舊版，iOS 26 起側載請使用同一 Apple 帳號重簽並保留 Widget。請將舊捷徑改名為「VitaDay水份同步」，檢查自動化後再使用。水份由捷徑同步，此流程不開啟 HealthKit。原生備份在「我的」保留，與新版運動檔案分開。升級請覆蓋安裝，解除安裝會移除本機儲存。Android 首版提供運動主流程、打卡、飲水、補充品與身體紀錄，沒有移植 iOS 專屬小工具、捷徑、完整檢查報告及舊版備份。

「我的 → 身體紀錄」整合健康報告和 InBody。iOS 沿用既有分類與比較，Android 可手動新增、比較、修正與刪除量測。

Android 9 起需新版系統 WebView。以 Android SDK 35 以上、JDK 17 及 build-tools 執行 bash build-android.sh。APK 測試簽章預設每次重新產生，日後要原地更新需自行固定私有簽署金鑰。CI 支援 VITADAY_ANDROID_KEYSTORE（base64 PKCS12）與 VITADAY_SIGN_PASS。請勿提交金鑰。

## 延伸資料

[漢森訓練原則](https://lukehumphreyrunning.com/wp-content/uploads/2019/11/sample_HHM.pdf) · [跑力參考](https://kfcs.tw/tools/running/run-power/) · [YouTube 清單](https://developers.google.com/youtube/data/reference/rest/v3/playlistItems/list) · [Health Connect](https://developer.android.com/health-and-fitness/health-connect/features/sleep-sessions)

助理短句以繁中意譯和觀念整理呈現。[基普喬格](https://www.youtube.com/watch?v=Eyh5B3ihD7U) · [大迫傑](https://www.sakaimed.co.jp/advance/interview/osakosuguru-2/) · [David Goggins](https://tim.blog/2022/10/29/insights-from-dr-matthew-walker-adam-grant-atul-gawande-diana-chapman-and-rich-roll-david-goggins-transcript/) · [James Clear](https://jamesclear.com/quotes/from-atomic-habits-2) · [成長心態](https://ctl.stanford.edu/students/growth-mindset)
