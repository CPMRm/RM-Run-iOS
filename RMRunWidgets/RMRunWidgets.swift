import ActivityKit
import SwiftUI
import WidgetKit

@main
struct RMRunWidgets: WidgetBundle {
    var body: some Widget {
        RunLiveActivity()
    }
}

private let orange = Color(red: 0.99, green: 0.30, blue: 0.01)

struct RunLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunActivityAttributes.self) { context in
            // 鎖屏 / 通知中心卡片
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.72))
                .activitySystemActionForegroundColor(orange)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(context.attributes.sportTitle, systemImage: context.attributes.sportIcon)
                            .font(.caption.bold())
                            .foregroundStyle(orange)
                        Text("\(LiveFmt.km(context.state.distanceKm)) km")
                            .font(.title2.bold())
                            .monospacedDigit()
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.isPaused ? "已暫停" : "記錄中")
                            .font(.caption.bold())
                            .foregroundStyle(context.state.isPaused ? .yellow : .green)
                        Text(LiveFmt.clock(context.state.elapsedSeconds))
                            .font(.title2.bold())
                            .monospacedDigit()
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 18) {
                        stat("配速", "\(LiveFmt.pace(context.state.paceSecondsPerKm)) /km")
                        stat("步頻", context.state.cadence > 0 ? "\(Int(context.state.cadence))" : "--")
                        Spacer()
                        Text("RM Run").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: context.attributes.sportIcon)
                    .foregroundStyle(orange)
            } compactTrailing: {
                Text("\(LiveFmt.km(context.state.distanceKm))")
                    .font(.caption.bold())
                    .monospacedDigit()
                    .foregroundStyle(context.state.isPaused ? .yellow : .primary)
            } minimal: {
                Image(systemName: context.attributes.sportIcon)
                    .foregroundStyle(orange)
            }
            .keylineTint(orange)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.headline.bold()).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<RunActivityAttributes>

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(orange)
                    .frame(width: 52, height: 52)
                Image(systemName: context.attributes.sportIcon)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(context.attributes.sportTitle)記錄中").font(.headline)
                    if context.state.isPaused {
                        Text("已暫停")
                            .font(.caption.bold())
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.25), in: Capsule())
                            .foregroundStyle(.yellow)
                    }
                }
                HStack(spacing: 14) {
                    Text("\(LiveFmt.km(context.state.distanceKm)) km")
                        .font(.title.bold())
                        .monospacedDigit()
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LiveFmt.clock(context.state.elapsedSeconds))
                            .font(.headline).monospacedDigit()
                        Text("配速 \(LiveFmt.pace(context.state.paceSecondsPerKm)) /km")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
        }
        .padding(16)
    }
}
