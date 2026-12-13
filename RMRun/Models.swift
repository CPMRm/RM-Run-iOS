import Foundation
import CoreLocation

enum Sport: String, Codable, CaseIterable, Identifiable {
    case run = "Run"
    case ride = "Ride"
    case walk = "Walk"
    case hike = "Hike"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .run: return "跑步"
        case .ride: return "騎車"
        case .walk: return "健走"
        case .hike: return "登山"
        }
    }
    var icon: String {
        switch self {
        case .run: return "figure.run"
        case .ride: return "bicycle"
        case .walk: return "figure.walk"
        case .hike: return "mountain.2.fill"
        }
    }
    /// GPS 跳點過濾的最高合理速度 (m/s)
    var maxSpeed: Double {
        switch self {
        case .run: return 12
        case .ride: return 28
        case .walk: return 6
        case .hike: return 8
        }
    }
    /// 每公斤每公里約略熱量 (kcal)
    var kcalPerKgKm: Double {
        switch self {
        case .run: return 1.02
        case .ride: return 0.32
        case .walk: return 0.62
        case .hike: return 0.85
        }
    }
    static func from(_ raw: String) -> Sport {
        let s = raw.lowercased()
        if s.contains("ride") || s.contains("bike") || s.contains("cycl") { return .ride }
        if s.contains("walk") { return .walk }
        if s.contains("hike") || s.contains("trail") { return .hike }
        return .run
    }
}

struct RoutePoint: Codable, Hashable {
    var lat: Double
    var lon: Double
    var alt: Double
    /// 距活動開始的秒數（移動時間）
    var t: Double
    /// 累積距離（公尺）
    var dist: Double
    var speed: Double
    var cadence: Double
    var hr: Double

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}

struct Split: Identifiable {
    var id: Int { km }
    var km: Int
    var seconds: Double
    var avgCadence: Double
}

struct Activity: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var sport: Sport
    var date: Date
    var distance: Double      // 公尺
    var movingTime: Double    // 秒
    var elapsedTime: Double   // 秒
    var elevationGain: Double // 公尺
    var calories: Double
    var steps: Int
    var avgCadence: Double
    var avgHeartRate: Double
    var maxHeartRate: Double
    var points: [RoutePoint]
    var source: String        // "recorded" / "gpx" / "csv"

    var avgPace: Double { distance > 0 ? movingTime / (distance / 1000) : 0 } // 秒/公里
    var avgSpeedKmh: Double { movingTime > 0 ? distance / movingTime * 3.6 : 0 }

    var splits: [Split] {
        guard points.count > 1, distance >= 1000 else { return [] }
        var result: [Split] = []
        var km = 1
        var lastT = points[0].t
        var cadences: [Double] = []
        for p in points {
            if p.cadence > 0 { cadences.append(p.cadence) }
            if p.dist >= Double(km) * 1000 {
                let avg = cadences.isEmpty ? 0 : cadences.reduce(0, +) / Double(cadences.count)
                result.append(Split(km: km, seconds: p.t - lastT, avgCadence: avg))
                km += 1
                lastT = p.t
                cadences = []
            }
        }
        return result
    }

    /// 訓練負荷估算（無心率時用運動類型係數）
    func trainingLoad(maxHr: Double) -> Double {
        let hours = movingTime / 3600
        guard hours > 0 else { return 0 }
        if avgHeartRate > 0 {
            let ratio = min(avgHeartRate / max(maxHr, 120), 1.05)
            return hours * 100 * ratio * ratio
        }
        let base: Double
        switch sport {
        case .run: base = 70
        case .ride: base = 55
        case .walk: base = 35
        case .hike: base = 50
        }
        return hours * base
    }
}

enum Fmt {
    static func km(_ meters: Double, digits: Int = 2) -> String {
        String(format: "%.\(digits)f", meters / 1000)
    }
    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, x = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, x) }
        return String(format: "%d:%02d", m, x)
    }
    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60
        if h > 0 { return "\(h) 小時 \(m) 分" }
        return "\(m) 分"
    }
    static func pace(_ secPerKm: Double) -> String {
        guard secPerKm > 0, secPerKm.isFinite, secPerKm < 3600 else { return "--:--" }
        let s = Int(secPerKm.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_TW")
        f.dateFormat = "M月d日 EEE HH:mm"
        return f.string(from: d)
    }
    static func day(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_TW")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: d)
    }
}
