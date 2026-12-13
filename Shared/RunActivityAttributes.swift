import ActivityKit
import Foundation

/// Live Activity 的資料定義，主 App 與 Widget extension 共用這份檔案。
struct RunActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var distanceKm: Double
        var elapsedSeconds: Double
        var paceSecondsPerKm: Double
        var cadence: Double
        var isPaused: Bool
    }

    var sportTitle: String
    var sportIcon: String
}

enum LiveFmt {
    static func km(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
    static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, x = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, x) }
        return String(format: "%d:%02d", m, x)
    }
    static func pace(_ secPerKm: Double) -> String {
        guard secPerKm > 0, secPerKm.isFinite, secPerKm < 3600 else { return "--:--" }
        let s = Int(secPerKm.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
