import Foundation
import CoreLocation
import CoreMotion
import AVFoundation
import UIKit

@MainActor
final class Tracker: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle, countdown(Int), recording, paused, autoPaused
    }

    @Published var phase: Phase = .idle
    @Published var sport: Sport = .run
    @Published var distance: Double = 0
    @Published var movingTime: Double = 0
    @Published var elapsedTime: Double = 0
    @Published var currentPace: Double = 0     // 秒/公里
    @Published var elevationGain: Double = 0
    @Published var cadence: Double = 0         // 步/分鐘
    @Published var steps: Int = 0
    @Published var gpsAccuracy: Double = -1
    @Published var authorization: CLAuthorizationStatus = .notDetermined
    @Published var points: [RoutePoint] = []
    @Published var lastSplitPace: Double = 0
    @Published var restoredDraft = false
    @Published var isSimulating = false

    var avgPace: Double { distance > 10 ? movingTime / (distance / 1000) : 0 }
    var currentKm: Int { Int(distance / 1000) }
    var isActive: Bool { phase == .recording || phase == .paused || phase == .autoPaused }

    private let manager = CLLocationManager()
    private let pedometer = CMPedometer()
    private let synth = AVSpeechSynthesizer()
    private var timer: Timer?
    private var lastLocation: CLLocation?
    private var startDate: Date?
    private var lastTick: Date?
    private var lastAltitude: Double?
    private var altitudeBuffer: Double = 0
    private var slowSince: Date?
    private var announcedKm = 0
    private var lastSplitTime: Double = 0
    private var cadenceSamples: [Double] = []
    private var draftCounter = 0
    private var stepOffset = 0
    private var simAngle: Double = 0

    // 設定（由 View 從 AppStorage 注入）
    var voiceEnabled = true
    var autoPauseEnabled = true
    var countdownEnabled = true
    var weightKg: Double = 65

    override init() {
        super.init()
        manager.delegate = self
        synth.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        authorization = manager.authorizationStatus
        restoreDraft()
    }

    func requestPermission() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    /// 開始前先暖機 GPS，讓使用者看到訊號強弱
    func warmUp() {
        requestPermission()
        manager.startUpdatingLocation()
    }

    func start() {
        requestPermission()
        if manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestAlwaysAuthorization()
        }
        resetStats()
        startDate = Date()
        if countdownEnabled {
            phase = .countdown(3)
            speak("準備開始")
            var n = 3
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
                Task { @MainActor in
                    guard let self else { t.invalidate(); return }
                    n -= 1
                    if n > 0 {
                        self.phase = .countdown(n)
                    } else {
                        t.invalidate()
                        self.beginRecording()
                    }
                }
            }
        } else {
            beginRecording()
        }
    }

    private func beginRecording() {
        phase = .recording
        lastTick = Date()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        startPedometer()
        startTimer()
        LiveActivityManager.shared.start(sport: sport)
        speak("開始\(sport.title)")
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func stopWarmUpIfIdle() {
        if phase == .idle { manager.stopUpdatingLocation() }
    }

    func cancelCountdown() {
        if case .countdown = phase {
            timer?.invalidate()
            timer = nil
            phase = .idle
            manager.stopUpdatingLocation()
        }
    }

    func pause() {
        guard phase == .recording || phase == .autoPaused else { return }
        phase = .paused
        pushLiveActivity(force: true)
        speak("已暫停")
        saveDraft()
    }

    func resume() {
        guard phase == .paused || phase == .autoPaused else { return }
        phase = .recording
        lastLocation = nil   // 避免暫停期間的位移被算進距離
        lastTick = Date()
        pushLiveActivity(force: true)
        speak("繼續")
    }

    func discard() {
        stopAll()
        resetStats()
        phase = .idle
        clearDraft()
        restoredDraft = false
    }

    func finish() -> Activity? {
        guard distance > 20 || movingTime > 30 else {
            discard()
            return nil
        }
        let avgCadence = cadenceSamples.isEmpty ? 0
            : cadenceSamples.reduce(0, +) / Double(cadenceSamples.count)
        let activity = Activity(
            name: defaultName(),
            sport: sport,
            date: startDate ?? Date(),
            distance: distance,
            movingTime: movingTime,
            elapsedTime: elapsedTime,
            elevationGain: elevationGain,
            calories: distance / 1000 * weightKg * sport.kcalPerKgKm,
            steps: steps,
            avgCadence: avgCadence,
            avgHeartRate: 0,
            maxHeartRate: 0,
            points: points,
            source: "recorded"
        )
        stopAll()
        phase = .idle
        clearDraft()
        restoredDraft = false
        speak("完成，總距離 \(String(format: "%.2f", distance / 1000)) 公里")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        return activity
    }

    private func defaultName() -> String {
        if isSimulating { return "模擬跑步" }
        let hour = Calendar.current.component(.hour, from: startDate ?? Date())
        let period: String
        switch hour {
        case 5..<9: period = "晨間"
        case 9..<12: period = "上午"
        case 12..<17: period = "下午"
        case 17..<20: period = "傍晚"
        default: period = "夜間"
        }
        return "\(period)\(sport.title)"
    }

    private func stopAll() {
        isSimulating = false
        LiveActivityManager.shared.end()
        timer?.invalidate()
        timer = nil
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        pedometer.stopUpdates()
    }

    private func resetStats() {
        distance = 0; movingTime = 0; elapsedTime = 0
        currentPace = 0; elevationGain = 0; cadence = 0; steps = 0
        points = []; lastLocation = nil; lastAltitude = nil
        altitudeBuffer = 0; slowSince = nil; announcedKm = 0
        lastSplitTime = 0; lastSplitPace = 0; cadenceSamples = []
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        let now = Date()
        guard let last = lastTick else { lastTick = now; return }
        let dt = now.timeIntervalSince(last)
        lastTick = now
        if phase == .recording || phase == .autoPaused {
            elapsedTime += dt
            if phase == .recording {
                movingTime += dt
                if isSimulating { simulateStep(dt: dt) }
            }
            pushLiveActivity()
        }
    }

    private func pushLiveActivity(force: Bool = false) {
        LiveActivityManager.shared.update(
            distanceKm: distance / 1000,
            elapsedSeconds: movingTime,
            paceSecondsPerKm: currentPace > 0 ? currentPace : avgPace,
            cadence: cadence,
            isPaused: phase == .paused || phase == .autoPaused,
            force: force
        )
    }

    // MARK: - 模擬跑步（室內測試用假 GPS 路線）

    func startSimulation() {
        resetStats()
        sport = .run
        isSimulating = true
        simAngle = 0
        startDate = Date()
        phase = .recording
        lastTick = Date()
        startTimer()
        LiveActivityManager.shared.start(sport: sport)
        speak("模擬跑步開始")
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func simulateStep(dt: Double) {
        // 繞台北 101 附近一個約 400 公尺半徑的圈，速度隨時間變化
        let speed = 2.9 + 0.55 * sin(movingTime / 18)
        let radius = 400.0
        simAngle += speed * dt / radius
        cadence = 170 + 6 * sin(movingTime / 9)
        cadenceSamples.append(cadence)
        steps += Int(cadence / 60 * dt)
        let centerLat = 25.0330, centerLon = 121.5654
        let lat = centerLat + sin(simAngle) * radius / 111_000
        let lon = centerLon + cos(simAngle) * radius / (111_000 * cos(centerLat * .pi / 180))
        let altitude = 25 + 12 * sin(simAngle * 2)
        let location = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
            altitude: altitude,
            horizontalAccuracy: 5,
            verticalAccuracy: 5,
            course: 0,
            speed: speed,
            timestamp: Date()
        )
        handle(location)
    }

    private func startPedometer() {
        guard CMPedometer.isStepCountingAvailable() else { return }
        pedometer.startUpdates(from: Date()) { [weak self] data, _ in
            guard let data else { return }
            Task { @MainActor in
                guard let self else { return }
                self.steps = self.stepOffset + data.numberOfSteps.intValue
                if let c = data.currentCadence {
                    self.cadence = c.doubleValue * 60
                    if self.phase == .recording, self.cadence > 0 {
                        self.cadenceSamples.append(self.cadence)
                    }
                }
            }
        }
    }

    func speak(_ text: String) {
        guard voiceEnabled else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.duckOthers, .mixWithOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-TW")
        utterance.rate = 0.52
        synth.speak(utterance)
    }

    // MARK: - 草稿（App 被殺掉也能救回）

    private struct Draft: Codable {
        var sport: Sport
        var startDate: Date
        var distance: Double
        var movingTime: Double
        var elapsedTime: Double
        var elevationGain: Double
        var steps: Int
        var points: [RoutePoint]
    }

    private var draftURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("draft.json")
    }

    private func saveDraft() {
        guard isActive, let startDate else { return }
        let draft = Draft(sport: sport, startDate: startDate, distance: distance,
                          movingTime: movingTime, elapsedTime: elapsedTime,
                          elevationGain: elevationGain, steps: steps, points: points)
        if let data = try? JSONEncoder().encode(draft) {
            try? data.write(to: draftURL, options: .atomic)
        }
    }

    private func clearDraft() {
        try? FileManager.default.removeItem(at: draftURL)
    }

    private func restoreDraft() {
        guard let data = try? Data(contentsOf: draftURL),
              let draft = try? JSONDecoder().decode(Draft.self, from: data),
              draft.distance > 20 else { return }
        sport = draft.sport
        startDate = draft.startDate
        distance = draft.distance
        movingTime = draft.movingTime
        elapsedTime = draft.elapsedTime
        elevationGain = draft.elevationGain
        steps = draft.steps
        points = draft.points
        announcedKm = Int(distance / 1000)
        phase = .paused
        restoredDraft = true
    }

    /// 從暫停的草稿繼續記錄（重新啟動 GPS / 計時）
    func resumeRestored() {
        stepOffset = steps
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        startPedometer()
        startTimer()
        LiveActivityManager.shared.start(sport: sport)
        resume()
    }
}

extension Tracker: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.authorization = status }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for location in locations { self.handle(location) }
        }
    }

    private func handle(_ location: CLLocation) {
        gpsAccuracy = location.horizontalAccuracy
        guard phase == .recording || phase == .autoPaused else { return }
        guard location.horizontalAccuracy > 0, location.horizontalAccuracy <= 35 else { return }
        guard abs(location.timestamp.timeIntervalSinceNow) < 10 else { return }

        let speed = max(location.speed, 0)

        // 自動暫停 / 恢復
        if autoPauseEnabled {
            if phase == .recording {
                if speed < 0.5 {
                    if slowSince == nil { slowSince = Date() }
                    if let since = slowSince, Date().timeIntervalSince(since) > 5 {
                        phase = .autoPaused
                        pushLiveActivity(force: true)
                        speak("自動暫停")
                    }
                } else {
                    slowSince = nil
                }
            } else if phase == .autoPaused, speed > 1.0 {
                phase = .recording
                lastLocation = nil
                slowSince = nil
                pushLiveActivity(force: true)
                speak("繼續")
            }
        }
        guard phase == .recording else { return }

        if let last = lastLocation {
            let delta = location.distance(from: last)
            let dt = location.timestamp.timeIntervalSince(last.timestamp)
            if dt > 0, delta / dt > sport.maxSpeed { return }  // GPS 跳點
            if delta < 2 { return }                              // 原地漂移
            distance += delta
        }
        lastLocation = location

        // 高度爬升（平滑後累積，避免雜訊灌水）
        if location.verticalAccuracy > 0, location.verticalAccuracy < 20 {
            if let lastAlt = lastAltitude {
                altitudeBuffer += location.altitude - lastAlt
                if altitudeBuffer > 1.5 {
                    elevationGain += altitudeBuffer
                    altitudeBuffer = 0
                } else if altitudeBuffer < -1.5 {
                    altitudeBuffer = 0
                }
            }
            lastAltitude = location.altitude
        }

        // 即時配速（用最近約 15 秒的點平滑）
        points.append(RoutePoint(
            lat: location.coordinate.latitude,
            lon: location.coordinate.longitude,
            alt: location.altitude,
            t: movingTime,
            dist: distance,
            speed: speed,
            cadence: cadence,
            hr: 0
        ))
        if let ref = points.last(where: { movingTime - $0.t >= 12 }) {
            let d = distance - ref.dist
            let t = movingTime - ref.t
            if d > 5, t > 0 { currentPace = t / (d / 1000) }
        } else if speed > 0.5 {
            currentPace = 1000 / speed
        }

        // 每公里語音播報
        let km = Int(distance / 1000)
        if km > announcedKm {
            announcedKm = km
            let splitSeconds = movingTime - lastSplitTime
            lastSplitPace = splitSeconds
            lastSplitTime = movingTime
            speak("\(km) 公里，上一公里配速 \(Fmt.pace(splitSeconds))，總時間 \(Fmt.clock(movingTime))")
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        draftCounter += 1
        if draftCounter % 15 == 0 { saveDraft() }
    }
}


extension Tracker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        // 播報結束後把音量還給音樂
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}
