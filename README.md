# RM Run — 我的跑步記錄 App

原生 SwiftUI 跑步追蹤 App，不用 Strava 會員，資料只存在自己手機。

## 功能

- **GPS 記錄**：開始跑步即記錄路線、距離、即時/平均配速、爬升、步頻、步數
- **鎖屏續記**：背景定位，App 被系統殺掉也會保存草稿可救回
- **自動暫停**：停下自動暫停、移動自動繼續
- **語音播報**：每公里播報配速與總時間（中文）
- **地圖路線**：記錄中即時畫路線，活動詳情看完整路線
- **分段分析**：每公里配速長條、配速/高度圖表
- **訓練統計**：每週距離、體能/疲勞/狀態（CTL/ATL/TSB）、熱力圖、個人紀錄、訓練洞察
- **每週目標**：首頁進度環、連續運動天數
- **匯入/匯出**：匯入 Strava GPX 與 activities.csv，匯出 GPX 分享
- **多運動**：跑步、騎車、健走、登山
- **Live Activity**：動態島與鎖屏即時顯示距離、時間、配速
- **模擬跑步**：室內用假 GPS 路線測試完整記錄流程

## 編譯

GitHub Actions 自動編譯未簽名 IPA（`.github/workflows/build-ipa.yml`），
下載 artifact 後用自己的證書簽名安裝。Bundle ID：`com.cpmrm.RMRun`。

本機需 Xcode 17+ 與 XcodeGen：`xcodegen generate` 後開 `RMRun.xcodeproj`。
