import Foundation

@MainActor
final class Store: ObservableObject {
    @Published var activities: [Activity] = []

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("activities.json")
    }

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Activity].self, from: data) else { return }
        activities = decoded.sorted { $0.date > $1.date }
    }

    func save() {
        activities.sort { $0.date > $1.date }
        if let data = try? JSONEncoder().encode(activities) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func add(_ activity: Activity) {
        activities.insert(activity, at: 0)
        save()
    }

    func addImported(_ imported: [Activity]) -> Int {
        var added = 0
        for a in imported {
            let duplicate = activities.contains {
                abs($0.date.timeIntervalSince(a.date)) < 60 && abs($0.distance - a.distance) < 50
            }
            if !duplicate {
                activities.append(a)
                added += 1
            }
        }
        save()
        return added
    }

    func delete(_ activity: Activity) {
        activities.removeAll { $0.id == activity.id }
        save()
    }

    func rename(_ activity: Activity, to name: String) {
        if let i = activities.firstIndex(where: { $0.id == activity.id }) {
            activities[i].name = name
            save()
        }
    }

    // MARK: - 統計

    func activities(since days: Int) -> [Activity] {
        guard days > 0 else { return activities }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        return activities.filter { $0.date >= cutoff }
    }

    var thisWeek: [Activity] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return activities.filter { $0.date >= start }
    }

    var thisMonth: [Activity] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
        return activities.filter { $0.date >= start }
    }

    func totalDistance(_ list: [Activity]) -> Double { list.reduce(0) { $0 + $1.distance } }
    func totalTime(_ list: [Activity]) -> Double { list.reduce(0) { $0 + $1.movingTime } }
    func totalElevation(_ list: [Activity]) -> Double { list.reduce(0) { $0 + $1.elevationGain } }

    var currentStreak: Int {
        let cal = Calendar.current
        let days = Set(activities.map { cal.startOfDay(for: $0.date) })
        var cursor = cal.startOfDay(for: Date())
        if !days.contains(cursor) {
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        var streak = 0
        while days.contains(cursor) {
            streak += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return streak
    }

    var bestStreak: Int {
        let cal = Calendar.current
        let days = Set(activities.map { cal.startOfDay(for: $0.date) }).sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in days {
            if let p = prev, cal.date(byAdding: .day, value: 1, to: p) == d {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            prev = d
        }
        return best
    }

    struct WeekDistance: Identifiable {
        var id: String { label }
        var label: String
        var km: Double
    }

    /// 最近 N 週每週距離（公里），由舊到新
    func weeklyDistance(weeks: Int = 12) -> [WeekDistance] {
        let cal = Calendar.current
        let thisWeekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return (0..<weeks).reversed().map { offset in
            let start = cal.date(byAdding: .weekOfYear, value: -offset, to: thisWeekStart) ?? thisWeekStart
            let end = cal.date(byAdding: .weekOfYear, value: 1, to: start) ?? start
            let km = activities.filter { $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.distance } / 1000
            return WeekDistance(label: f.string(from: start), km: km)
        }
    }

    struct LoadPoint: Identifiable {
        var id: Date { date }
        var date: Date
        var ctl: Double
        var atl: Double
        var tsb: Double { ctl - atl }
    }

    /// 體能 CTL / 疲勞 ATL / 狀態 TSB（近 180 天）
    func loadSeries(maxHr: Double, days: Int = 180) -> [LoadPoint] {
        let cal = Calendar.current
        var daily: [Date: Double] = [:]
        for a in activities {
            let day = cal.startOfDay(for: a.date)
            daily[day, default: 0] += a.trainingLoad(maxHr: maxHr)
        }
        let today = cal.startOfDay(for: Date())
        var ctl = 0.0, atl = 0.0
        // 暖機 90 天
        for offset in stride(from: days + 90, to: days, by: -1) {
            let day = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let load = daily[day] ?? 0
            ctl += (load - ctl) / 42
            atl += (load - atl) / 7
        }
        var out: [LoadPoint] = []
        for offset in stride(from: days - 1, through: 0, by: -1) {
            let day = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let load = daily[day] ?? 0
            ctl += (load - ctl) / 42
            atl += (load - atl) / 7
            out.append(LoadPoint(date: day, ctl: ctl, atl: atl))
        }
        return out
    }

    /// 近 26 週每日負荷（熱力圖），由舊到新、每週 7 天
    func heatmap(maxHr: Double) -> [[Double]] {
        let cal = Calendar.current
        var daily: [Date: Double] = [:]
        for a in activities {
            daily[cal.startOfDay(for: a.date), default: 0] += a.trainingLoad(maxHr: maxHr)
        }
        let thisWeekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return (0..<26).reversed().map { weekOffset in
            let weekStart = cal.date(byAdding: .weekOfYear, value: -weekOffset, to: thisWeekStart) ?? thisWeekStart
            return (0..<7).map { dayOffset in
                let day = cal.date(byAdding: .day, value: dayOffset, to: weekStart) ?? weekStart
                return daily[cal.startOfDay(for: day)] ?? 0
            }
        }
    }
}
