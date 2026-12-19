# 回饋問卷收件端

App 的回饋問卷直接 POST 到這支 Google Apps Script Web App，寫進 Google 試算表，不經 `Truku_backend`。

## 部署

1. 用要保管資料的 Google 帳號在雲端硬碟新增一份試算表（例如「語見太魯閣 回饋問卷」）。
2. 試算表選單「擴充功能 → Apps Script」，把 [Code.gs](Code.gs) 全文貼進去取代原內容，儲存。
3. 右上角「部署 → 新增部署作業」，類型選「網頁應用程式」：
   - 執行身分：**我**
   - 誰可以存取：**所有人**（App 不帶 Google 登入資訊）
4. 依提示授權，複製「網頁應用程式網址」（`https://script.google.com/macros/s/…/exec`）。
5. 網址填進 [remoteconfig.template.json](../../remoteconfig.template.json) 的 `survey_url`，合進 `master` 後由 `release.yml` 經核准發布。不要只在 Firebase 主控台改：下一次發布會用範本整份覆蓋。
6. 用測試帳號在 App 填一次，確認試算表出現 `responses` 分頁與一列資料，之後刪掉那一列。

改了 `Code.gs` 之後要到「部署 → 管理部署作業 → 編輯 → 版本：新版本」重新部署，網址不變。

## 資料

第一列是欄名，之後一人一列。

| 欄 | 內容 |
|---|---|
| `respondent_hash` | 填答者雜湊，只用來擋重複填 |
| `submitted_at` | 送出時間（UTC，ISO 8601） |
| `app_version`、`platform` | 版本+build、`android`／`ios`／`web` |
| `tam_pu_1`～`tam_pu_6`、`tam_peou_1`～`tam_peou_6`、`tam_att_1`～`tam_att_4`、`tam_bi_1`～`tam_bi_3` | 1–5 分，依前綴分屬 TAM 的認知有用性、認知易用性、使用態度、行為意圖 |
| `bg_age`、`bg_truku`、`bg_language` | 選項代碼，對照 [survey_questions.dart](../../lib/screens/survey/survey_questions.dart)，`decline` 是不願透露 |
| `comment` | 文字意見 |

題目 id 依收到的內容自動加欄，App 增減題目時 `Code.gs` 不用改。

- 同一個雜湊第二次送出會拒收，保留第一次。欄位可以插入或搬動，但不要改 `respondent_hash` 的欄名，否則之後的送出一律拒收。
- 網址是不驗身分的公開端點，知道網址的人可以送假資料，分析前要清理。
- 雜湊的 salt 在 App 裡，能列出 Firebase uid 的專案管理者算得回是誰；對外引用時宜寫「去識別化」。

## 匯出 CSV

在 `responses` 分頁選「檔案 → 下載 → 逗號分隔值 (.csv)」。用 Excel 開啟時走「資料 → 從文字/CSV」並把 `comment` 指定為文字，避免填答者輸入的內容被當成公式。

## 停止收件

「部署 → 管理部署作業 → 封存」。清空 `survey_url` 只會讓 App 隱藏入口（要等發布且 App 重新抓到設定），網址本身仍照收。

## 測試

```bash
node --test tool/survey-apps-script/test.mjs
```
