import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @AppStorage("voiceEnabled") private var voiceEnabled = true
    @AppStorage("autoPauseEnabled") private var autoPauseEnabled = true
    @AppStorage("countdownEnabled") private var countdownEnabled = true
    @AppStorage("keepScreenOn") private var keepScreenOn = true
    @AppStorage("weightKg") private var weightKg: Double = 65
    @AppStorage("weeklyGoalKm") private var weeklyGoalKm: Double = 30
    @AppStorage("maxHr") private var maxHr: Double = 190
    @State private var showClearConfirm = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                Form {
                    Section("記錄") {
                        Toggle("語音播報（每公里配速）", isOn: $voiceEnabled)
                        Toggle("自動暫停（停下時）", isOn: $autoPauseEnabled)
                        Toggle("開始前 3 秒倒數", isOn: $countdownEnabled)
                        Toggle("記錄時螢幕保持開啟", isOn: $keepScreenOn)
                    }
                    Section("個人") {
                        Stepper("體重 \(Int(weightKg)) kg（算熱量用）",
                                value: $weightKg, in: 35...150, step: 1)
                        Stepper("每週目標 \(Int(weeklyGoalKm)) km",
                                value: $weeklyGoalKm, in: 5...200, step: 5)
                        Stepper("最大心率 \(Int(maxHr)) bpm",
                                value: $maxHr, in: 140...220, step: 1)
                    }
                    Section("資料") {
                        LabeledContent("活動筆數", value: "\(store.activities.count)")
                        LabeledContent("總距離",
                                       value: "\(Fmt.km(store.totalDistance(store.activities), digits: 1)) km")
                        Text("資料只存在你的手機裡，不上傳任何伺服器。匯入 Strava 資料：到「紀錄」頁右上角，選 GPX 或 activities.csv。")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("清除全部活動資料", role: .destructive) {
                            showClearConfirm = true
                        }
                    }
                    Section("關於") {
                        LabeledContent("版本", value: "1.0 (1)")
                        Text("RM Run — 自己的跑步記錄與分析 App，不用訂閱會員。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("設定")
            .confirmationDialog("確定清除全部活動資料？此動作無法復原。",
                                isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("全部清除", role: .destructive) {
                    for activity in store.activities {
                        store.delete(activity)
                    }
                }
                Button("取消", role: .cancel) {}
            }
        }
    }
}
