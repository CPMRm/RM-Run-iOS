import SwiftUI
import Charts

struct StatsView: View {
    @EnvironmentObject var store: Store
    @AppStorage("maxHr") private var maxHr: Double = 190
    @AppStorage("weeklyGoalKm") private var weeklyGoalKm: Double = 30
    @State private var range: Int = 365

    private var list: [Activity] { store.activities(since: range) }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        rangePicker
                        if store.activities.isEmpty {
                            GlassCard {
                                VStack(spacing: 10) {
                                    Text("📊").font(.system(size: 44))
                                    Text("還沒有數據").font(.headline)
                                    Text("完成第一次跑步，或到紀錄頁匯入 Strava 資料，統計就會出現。")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 18)
                            }
                        } else {
                            kpiGrid
                            weeklyCard
                            loadCard
                            heatmapCard
                            sportCard
                            recordsCard
                            insightsCard
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("訓練統計")
        }
    }

    private var rangePicker: some View {
        Picker("範圍", selection: $range) {
            Text("30 天").tag(30)
            Text("90 天").tag(90)
            Text("1 年").tag(365)
            Text("全部").tag(0)
        }
        .pickerStyle(.segmented)
    }

    private var kpiGrid: some View {
        let runs = list.filter { $0.sport == .run && $0.distance > 1000 }
        let avgPace = runs.isEmpty ? 0
            : runs.reduce(0) { $0 + $1.movingTime } / (runs.reduce(0) { $0 + $1.distance } / 1000)
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            KPIView(label: "總距離", value: "\(Fmt.km(store.totalDistance(list), digits: 1)) km",
                    note: "\(list.count) 次活動", icon: "point.topleft.down.curvedto.point.bottomright.up")
            KPIView(label: "總時間", value: Fmt.duration(store.totalTime(list)), icon: "clock.fill")
            KPIView(label: "總爬升", value: "\(Int(store.totalElevation(list))) m",
                    note: String(format: "約 %.2f 座聖母峰", store.totalElevation(list) / 8848),
                    icon: "mountain.2.fill")
            KPIView(label: "平均跑步配速", value: avgPace > 0 ? "\(Fmt.pace(avgPace)) /km" : "--",
                    note: "連續 \(store.currentStreak) 天 · 最長 \(store.bestStreak) 天", icon: "speedometer")
        }
    }

    private var weeklyCard: some View {
        let data = store.weeklyDistance(weeks: 16)
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("每週距離（近 16 週）").font(.headline)
                Chart(data) { item in
                    BarMark(x: .value("週", item.label), y: .value("公里", item.km))
                        .foregroundStyle(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                                        startPoint: .bottom, endPoint: .top))
                        .cornerRadius(4)
                    RuleMark(y: .value("目標", weeklyGoalKm))
                        .foregroundStyle(.green.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .chartYAxisLabel("km")
                .frame(height: 190)
                Text("綠色虛線是每週目標 \(Int(weeklyGoalKm)) km").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var loadCard: some View {
        let series = store.loadSeries(maxHr: maxHr, days: 180)
        let today = series.last
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("體能 / 疲勞 / 狀態").font(.headline)
                if let today {
                    HStack(spacing: 14) {
                        loadStat("體能 CTL", today.ctl, .blue)
                        loadStat("疲勞 ATL", today.atl, .red)
                        loadStat("狀態 TSB", today.tsb, .green)
                    }
                }
                Chart(series) { point in
                    LineMark(x: .value("日期", point.date), y: .value("CTL", point.ctl),
                             series: .value("系列", "體能"))
                        .foregroundStyle(.blue)
                    LineMark(x: .value("日期", point.date), y: .value("ATL", point.atl),
                             series: .value("系列", "疲勞"))
                        .foregroundStyle(.red)
                    LineMark(x: .value("日期", point.date), y: .value("TSB", point.tsb),
                             series: .value("系列", "狀態"))
                        .foregroundStyle(.green)
                }
                .chartForegroundStyleScale(["體能": Color.blue, "疲勞": Color.red, "狀態": Color.green])
                .frame(height: 190)
                Text("狀態為正通常代表較恢復、為負代表累積疲勞。估算值僅供參考，不是醫療建議。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func loadStat(_ label: String, _ value: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(String(format: "%.1f", value)).font(.title3.bold()).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private var heatmapCard: some View {
        let weeks = store.heatmap(maxHr: maxHr)
        let maxLoad = weeks.flatMap { $0 }.max() ?? 1
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("運動習慣（近 26 週）").font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                            VStack(spacing: 4) {
                                ForEach(Array(week.enumerated()), id: \.offset) { _, load in
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(heatColor(load, max: maxLoad))
                                        .frame(width: 13, height: 13)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                Text("一格一天，顏色越亮訓練負荷越高").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func heatColor(_ load: Double, max: Double) -> Color {
        if load <= 0 { return Color.white.opacity(0.07) }
        let ratio = load / Swift.max(max, 1)
        if ratio > 0.75 { return Theme.orangeLight }
        if ratio > 0.5 { return Theme.orange }
        if ratio > 0.28 { return Theme.orange.opacity(0.55) }
        return Theme.orange.opacity(0.28)
    }

    private var sportCard: some View {
        var bySport: [Sport: Double] = [:]
        for a in list { bySport[a.sport, default: 0] += a.distance }
        let maxDist = bySport.values.max() ?? 1
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("運動類型分布").font(.headline)
                ForEach(Sport.allCases) { sport in
                    if let dist = bySport[sport], dist > 0 {
                        HStack(spacing: 10) {
                            Label(sport.title, systemImage: sport.icon)
                                .frame(width: 84, alignment: .leading)
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                                         startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(geo.size.width * dist / maxDist, 18), height: 14)
                            }
                            .frame(height: 14)
                            Text("\(Fmt.km(dist, digits: 0)) km")
                                .font(.subheadline).frame(width: 70, alignment: .trailing)
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    private var recordsCard: some View {
        let longest = list.max { $0.distance < $1.distance }
        let longestTime = list.max { $0.movingTime < $1.movingTime }
        let mostElev = list.max { $0.elevationGain < $1.elevationGain }
        let fastest = list.filter { $0.sport == .run && $0.distance >= 3000 }
            .min { $0.avgPace < $1.avgPace }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "個人紀錄")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                KPIView(label: "🏆 最長距離",
                        value: longest.map { "\(Fmt.km($0.distance)) km" } ?? "--",
                        note: longest.map { "\($0.name) · \(Fmt.date($0.date))" } ?? "")
                KPIView(label: "⏱️ 最長活動",
                        value: longestTime.map { Fmt.clock($0.movingTime) } ?? "--",
                        note: longestTime.map { "\($0.name) · \(Fmt.date($0.date))" } ?? "")
                KPIView(label: "⛰️ 最高爬升",
                        value: mostElev.map { "\(Int($0.elevationGain)) m" } ?? "--",
                        note: mostElev.map { "\($0.name) · \(Fmt.date($0.date))" } ?? "")
                KPIView(label: "⚡ 最快跑步 ≥3km",
                        value: fastest.map { "\(Fmt.pace($0.avgPace)) /km" } ?? "--",
                        note: fastest.map { "\($0.name) · \(Fmt.date($0.date))" } ?? "")
            }
        }
    }

    private var insightsCard: some View {
        let now = Date()
        let last7 = store.activities.filter { now.timeIntervalSince($0.date) < 7 * 86400 }
        let prev7 = store.activities.filter {
            let age = now.timeIntervalSince($0.date)
            return age >= 7 * 86400 && age < 14 * 86400
        }
        let load7 = last7.reduce(0) { $0 + $1.trainingLoad(maxHr: maxHr) }
        let loadPrev = prev7.reduce(0) { $0 + $1.trainingLoad(maxHr: maxHr) }
        let today = store.loadSeries(maxHr: maxHr, days: 30).last
        let acwr = (today?.ctl ?? 0) > 0 ? (today?.atl ?? 0) / (today?.ctl ?? 1) : 0

        var items: [(String, String, String)] = []
        if loadPrev > 0 {
            let diff = Int((load7 - loadPrev) / loadPrev * 100)
            items.append(("📈", "本週訓練量",
                          "近 7 天負荷 \(Int(load7))，比前 7 天\(diff >= 0 ? "增加" : "減少") \(abs(diff))%。"))
        } else {
            items.append(("📈", "本週訓練量", "近 7 天負荷 \(Int(load7))，前一週沒有資料可比。"))
        }
        if let today {
            items.append(("🔋", "目前狀態",
                          "狀態 TSB \(String(format: "%.1f", today.tsb))。\(today.tsb > 5 ? "偏恢復，適合安排強度課。" : today.tsb < -15 ? "疲勞偏高，建議輕鬆日或休息。" : "在正常累積區間。")"))
        }
        if acwr > 0 {
            items.append(("⚖️", "急慢性負荷比",
                          "\(String(format: "%.2f", acwr))。\(acwr > 1.5 ? "最近加量偏快，留意身體訊號。" : acwr < 0.8 ? "最近量偏低，可能正在減量或休息。" : "落在常見的穩定區間。")"))
        }
        items.append(("🔥", "一致性",
                      "目前連續運動 \(store.currentStreak) 天，歷史最長 \(store.bestStreak) 天。"))

        return GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                Text("訓練洞察").font(.headline).padding(.bottom, 6)
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .top, spacing: 12) {
                        Text(item.0).font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.1).bold()
                            Text(item.2).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 10)
                    if index < items.count - 1 { Divider() }
                }
            }
        }
    }
}
