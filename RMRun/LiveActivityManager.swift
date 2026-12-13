import ActivityKit
import Foundation

/// 管理動態島 / 鎖屏的 Live Activity。
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private var activity: ActivityKit.Activity<RunActivityAttributes>?
    private var lastUpdate: Date = .distantPast

    private init() {}

    var isEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func start(sport: Sport) {
        guard isEnabled, activity == nil else { return }
        let attributes = RunActivityAttributes(sportTitle: sport.title, sportIcon: sport.icon)
        let state = RunActivityAttributes.ContentState(
            distanceKm: 0, elapsedSeconds: 0, paceSecondsPerKm: 0, cadence: 0, isPaused: false
        )
        do {
            activity = try ActivityKit.Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
        } catch {
            activity = nil
        }
    }

    func update(distanceKm: Double, elapsedSeconds: Double, paceSecondsPerKm: Double,
                cadence: Double, isPaused: Bool, force: Bool = false) {
        guard let activity else { return }
        // 一般更新節流到每秒一次；暫停/繼續等狀態變化用 force 立即更新
        if !force, Date().timeIntervalSince(lastUpdate) < 1 { return }
        lastUpdate = Date()
        let state = RunActivityAttributes.ContentState(
            distanceKm: distanceKm,
            elapsedSeconds: elapsedSeconds,
            paceSecondsPerKm: paceSecondsPerKm,
            cadence: cadence,
            isPaused: isPaused
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
