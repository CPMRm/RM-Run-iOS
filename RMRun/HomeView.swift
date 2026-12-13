import SwiftUI
import Charts

struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var tracker: Tracker
    @Binding var showRecord: Bool
    @AppStorage("weeklyGoalKm") private var weeklyGoalKm: Double = 30
    @State private var selectedSport: Sport = .run

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<11: return "早安，今天跑起來 ☀️"
        case 11..<17: return "午安，動一動吧 💪"
        case 17..<22: return "晚安，夜跑正好 🌆"
        default: return "夜深了，注意安全 🌙"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        weekCard
                        startCard
                        kpiGrid
                        if let last = store.activities.first {
                            lastActivityCard(last)
                        }
                        weeklyChartCard
                        recordsCard
                    }
                    .padding(16)
                }
            }
            .navigationBarHidden(true)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 50, height: 50)
                Image(systemName: "figure.run").font(.title2.bold()).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("RM Run").font(.title2.bold())
                Text(greeting).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if store.currentStreak > 0 {
                VStack(spacing: 1) {
                    Text("🔥 \(store.currentStreak)").font(.headline.bold())
                    Text("連續天數").font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var weekCard: some View {
        let weekKm = store.totalDistance(store.thisWeek) / 1000
        return GlassCard {
            HStack(spacing: 18) {
                ProgressRing(progress: weeklyGoalKm > 0 ? weekKm / weeklyGoalKm : 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text("本週目標").font(.caption).foregroundStyle(.secondary)
                    Text("\(Fmt.km(store.totalDistance(store.thisWeek), digits: 1)) / \(Int(weeklyGoalKm)) km")
                        .font(.title.bold())
                    Text("本週 \(store.thisWeek.count) 次 · \(Fmt.duration(store.totalTime(store.thisWeek)))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if weekKm >= weeklyGoalKm {
                        Text("🎉 本週目標達成！").font(.subheadline.bold()).foregroundStyle(.green)
                    } else {
                        Text("還差 \(String(format: "%.1f", weeklyGoalKm - weekKm)) km")
                            .font(.subheadline).foregroundStyle(Theme.orangeLight)
                    }
                }
                Spacer()
            }
        }
    }

    private var startCard: some View {
        GlassCard {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    ForEach(Sport.allCases) { sport in
                        SportChip(sport: sport, selected: selectedSport == sport) {
                            selectedSport = sport
                        }
                    }
                    Spacer()
                }
                Button {
                    if !tracker.isActive { tracker.sport = selectedSport }
                    showRecord = true
                } label: {
                    HStack {
                        Image(systemName: "play.fill")
                        Text(tracker.isActive ? "回到記錄中" : "開始\(selectedSport.title)")
                            .font(.title3.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 17)
                    .background(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .foregroundStyle(.white)
                    .shadow(color: Theme.orange.opacity(0.45), radius: 16, y: 6)
                }
                .buttonStyle(.plain)
                Text("GPS 路線、配速、步頻、語音播報、自動暫停，鎖屏也能繼續記錄")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var kpiGrid: some View {
        let month = store.thisMonth
        let all = store.activities
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            KPIView(label: "本月距離", value: "\(Fmt.km(store.totalDistance(month), digits: 1)) km",
                    note: "\(month.count) 次活動", icon: "calendar")
            KPIView(label: "本月爬升", value: "\(Int(store.totalElevation(month))) m",
                    note: "累積爬升", icon: "mountain.2.fill")
            KPIView(label: "總距離", value: "\(Fmt.km(store.totalDistance(all), digits: 0)) km",
                    note: "共 \(all.count) 次", icon: "globe.asia.australia.fill")
            KPIView(label: "總時間", value: Fmt.duration(store.totalTime(all)),
                    note: "最長連續 \(store.bestStreak) 天", icon: "clock.fill")
        }
    }

    private func lastActivityCard(_ activity: Activity) -> some View {
        NavigationLink {
            DetailView(activity: activity)
        } label: {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("最近一次", systemImage: activity.sport.icon)
                            .font(.caption.bold()).foregroundStyle(Theme.orangeLight)
                        Spacer()
                        Text(Fmt.date(activity.date)).font(.caption).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    Text(activity.name).font(.headline)
                    HStack(spacing: 16) {
                        Label("\(Fmt.km(activity.distance)) km", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                        Label(Fmt.clock(activity.movingTime), systemImage: "timer")
                        Label("\(Fmt.pace(activity.avgPace)) /km", systemImage: "speedometer")
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var weeklyChartCard: some View {
        let data = store.weeklyDistance(weeks: 12)
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("近 12 週距離").font(.headline)
                if store.activities.isEmpty {
                    Text("完成第一次跑步後，這裡會出現你的訓練趨勢 📈")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 110)
                } else {
                    Chart(data) { item in
                        BarMark(x: .value("週", item.label), y: .value("公里", item.km))
                            .foregroundStyle(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                                            startPoint: .bottom, endPoint: .top))
                            .cornerRadius(4)
                    }
                    .chartYAxisLabel("km")
                    .frame(height: 150)
                }
            }
        }
    }

    private var recordsCard: some View {
        let longest = store.activities.max { $0.distance < $1.distance }
        let fastest = store.activities
            .filter { $0.sport == .run && $0.distance >= 3000 }
            .min { $0.avgPace < $1.avgPace }
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("個人紀錄").font(.headline)
                if let longest {
                    HStack {
                        Label("最長距離", systemImage: "trophy.fill").foregroundStyle(.yellow)
                        Spacer()
                        Text("\(Fmt.km(longest.distance)) km").bold()
                    }
                }
                if let fastest {
                    HStack {
                        Label("最快配速（≥3km）", systemImage: "bolt.fill").foregroundStyle(.yellow)
                        Spacer()
                        Text("\(Fmt.pace(fastest.avgPace)) /km").bold()
                    }
                }
                if longest == nil {
                    Text("還沒有紀錄，跑完第一趟就會出現 🏆")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }
}
