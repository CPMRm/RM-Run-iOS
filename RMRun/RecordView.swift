import SwiftUI
import MapKit
import CoreLocation

struct RecordView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var tracker: Tracker
    @Environment(\.dismiss) private var dismiss

    @AppStorage("voiceEnabled") private var voiceEnabled = true
    @AppStorage("autoPauseEnabled") private var autoPauseEnabled = true
    @AppStorage("countdownEnabled") private var countdownEnabled = true
    @AppStorage("weightKg") private var weightKg: Double = 65
    @AppStorage("keepScreenOn") private var keepScreenOn = true

    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var followUser = true
    @State private var showDiscardConfirm = false
    @State private var finishedActivity: Activity?
    @State private var mapExpanded = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 14) {
                topBar
                if case .countdown(let n) = tracker.phase {
                    countdownView(n)
                } else {
                    statsArea
                    mapArea
                    controls
                }
            }
            .padding(16)
        }
        .onAppear {
            applySettings()
            tracker.warmUp()
            UIApplication.shared.isIdleTimerDisabled = keepScreenOn
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            tracker.stopWarmUpIfIdle()
        }
        .confirmationDialog("放棄這次記錄？", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("放棄記錄", role: .destructive) {
                tracker.discard()
                dismiss()
            }
            Button("繼續記錄", role: .cancel) {}
        }
        .sheet(item: $finishedActivity) { activity in
            FinishSummaryView(activity: activity) {
                finishedActivity = nil
                dismiss()
            }
            .environmentObject(store)
        }
    }

    private func applySettings() {
        tracker.voiceEnabled = voiceEnabled
        tracker.autoPauseEnabled = autoPauseEnabled
        tracker.countdownEnabled = countdownEnabled
        tracker.weightKg = weightKg
    }

    private var topBar: some View {
        HStack {
            Button {
                // 記錄中縮小回首頁，背景繼續記；倒數中則取消
                tracker.cancelCountdown()
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.headline)
                    .padding(10)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text("\(tracker.sport.title)記錄").font(.headline)
                Text(statusText).font(.caption).foregroundStyle(statusColor)
            }
            Spacer()
            gpsBadge
        }
    }

    private var statusText: String {
        switch tracker.phase {
        case .idle: return "準備就緒"
        case .countdown: return "即將開始"
        case .recording: return tracker.isSimulating ? "● 模擬記錄中" : "● 記錄中"
        case .paused: return "已暫停"
        case .autoPaused: return "自動暫停中（移動後自動繼續）"
        }
    }

    private var statusColor: Color {
        switch tracker.phase {
        case .recording: return .green
        case .paused, .autoPaused: return .yellow
        default: return .secondary
        }
    }

    private var gpsBadge: some View {
        let acc = tracker.gpsAccuracy
        let (text, color): (String, Color) =
            acc < 0 ? ("GPS 搜尋中", .secondary)
            : acc <= 10 ? ("GPS 強", .green)
            : acc <= 25 ? ("GPS 中", .yellow)
            : ("GPS 弱", .red)
        return Label(text, systemImage: "location.fill")
            .font(.caption.bold())
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .foregroundStyle(color)
    }

    private func countdownView(_ n: Int) -> some View {
        VStack {
            Spacer()
            Text("\(n)")
                .font(.system(size: 140, weight: .black, design: .rounded))
                .foregroundStyle(Theme.orange)
                .contentTransition(.numericText())
            Text("準備開始\(tracker.sport.title)…").foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var statsArea: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(Fmt.km(tracker.distance))
                    .font(.system(size: 76, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text("公里").font(.subheadline).foregroundStyle(.secondary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                statCell("時間", Fmt.clock(tracker.movingTime))
                statCell("目前配速", "\(Fmt.pace(tracker.currentPace))")
                statCell("平均配速", "\(Fmt.pace(tracker.avgPace))")
                statCell("步頻", tracker.cadence > 0 ? "\(Int(tracker.cadence))" : "--")
                statCell("爬升", "\(Int(tracker.elevationGain)) m")
                statCell("上一公里", tracker.lastSplitPace > 0 ? Fmt.pace(tracker.lastSplitPace) : "--:--")
            }

            if tracker.phase == .idle {
                permissionHint
            }
        }
    }

    private func statCell(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var permissionHint: some View {
        switch tracker.authorization {
        case .denied, .restricted:
            VStack(spacing: 8) {
                Text("⚠️ 沒有定位權限，無法記錄路線").font(.subheadline.bold()).foregroundStyle(.yellow)
                Button("去設定開啟定位") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.subheadline.bold())
            }
        case .authorizedWhenInUse:
            Text("建議允許「永遠」定位，鎖屏記錄更穩定")
                .font(.caption).foregroundStyle(.secondary)
        default:
            Text("等 GPS 訊號變強再開始，路線會更準")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var mapArea: some View {
        ZStack(alignment: .topTrailing) {
            Map(position: $camera) {
                UserAnnotation()
                if tracker.points.count > 1 {
                    MapPolyline(coordinates: tracker.points.map { $0.coordinate })
                        .stroke(Theme.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
                if let first = tracker.points.first {
                    Marker("起點", systemImage: "flag.fill", coordinate: first.coordinate)
                        .tint(.green)
                }
            }
            .mapStyle(.standard(elevation: .flat))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )

            VStack(spacing: 8) {
                Button {
                    followUser.toggle()
                    if followUser { camera = .userLocation(fallback: .automatic) }
                } label: {
                    Image(systemName: followUser ? "location.fill" : "location")
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                Button {
                    withAnimation { mapExpanded.toggle() }
                } label: {
                    Image(systemName: mapExpanded ? "arrow.down.right.and.arrow.up.left"
                                                  : "arrow.up.left.and.arrow.down.right")
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(10)
        }
        .frame(height: mapExpanded ? 420 : 230)
    }

    @ViewBuilder
    private var controls: some View {
        switch tracker.phase {
        case .idle:
            Button {
                applySettings()
                tracker.start()
            } label: {
                Label("開始", systemImage: "play.fill")
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 19)
                    .background(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .foregroundStyle(.white)
                    .shadow(color: Theme.orange.opacity(0.45), radius: 16, y: 6)
            }
            .buttonStyle(.plain)

            Button {
                applySettings()
                tracker.startSimulation()
            } label: {
                Label("模擬跑步（室內測試）", systemImage: "play.circle")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            Text("模擬模式用假 GPS 路線自動跑，可在家測記錄流程與鎖屏即時資訊")
                .font(.caption).foregroundStyle(.secondary)

        case .recording, .autoPaused:
            HStack(spacing: 12) {
                Button {
                    tracker.pause()
                } label: {
                    Label("暫停", systemImage: "pause.fill")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Color.yellow.opacity(0.9), in: RoundedRectangle(cornerRadius: 20))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }

        case .paused:
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        if tracker.restoredDraft {
                            tracker.resumeRestored()
                        } else {
                            tracker.resume()
                        }
                    } label: {
                        Label("繼續", systemImage: "play.fill")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(Color.green, in: RoundedRectangle(cornerRadius: 20))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        if let activity = tracker.finish() {
                            store.add(activity)
                            finishedActivity = activity
                        } else {
                            dismiss()
                        }
                    } label: {
                        Label("完成", systemImage: "flag.checkered")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(Theme.orange, in: RoundedRectangle(cornerRadius: 20))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                Button("放棄這次記錄", role: .destructive) {
                    showDiscardConfirm = true
                }
                .font(.subheadline)
            }

        case .countdown:
            EmptyView()
        }
    }
}

struct FinishSummaryView: View {
    @EnvironmentObject var store: Store
    var activity: Activity
    var onDone: () -> Void
    @State private var name: String = ""

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    Text("🎉").font(.system(size: 56))
                    Text("完成！").font(.largeTitle.bold())
                    Text(Fmt.date(activity.date)).foregroundStyle(.secondary)

                    GlassCard {
                        VStack(spacing: 12) {
                            TextField("活動名稱", text: $name)
                                .font(.headline)
                                .padding(12)
                                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                summaryCell("距離", "\(Fmt.km(activity.distance)) km")
                                summaryCell("時間", Fmt.clock(activity.movingTime))
                                summaryCell("平均配速", "\(Fmt.pace(activity.avgPace)) /km")
                                summaryCell("爬升", "\(Int(activity.elevationGain)) m")
                                summaryCell("熱量", "\(Int(activity.calories)) kcal")
                                summaryCell("步數", "\(activity.steps)")
                            }
                        }
                    }

                    Button {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty, trimmed != activity.name {
                            store.rename(activity, to: trimmed)
                        }
                        onDone()
                    } label: {
                        Text("儲存並完成")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Theme.orange, in: RoundedRectangle(cornerRadius: 18))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
        }
        .onAppear { name = activity.name }
        .presentationDetents([.large])
    }

    private func summaryCell(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.title3.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }
}
