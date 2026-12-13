import SwiftUI

enum Theme {
    static let orange = Color(red: 0.99, green: 0.30, blue: 0.01)
    static let orangeLight = Color(red: 1.0, green: 0.55, blue: 0.15)
    static let bg = Color(red: 0.05, green: 0.06, blue: 0.07)
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [Theme.orange.opacity(0.35), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Color.blue.opacity(0.18), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
    }
}

struct KPIView: View {
    var label: String
    var value: String
    var note: String = ""
    var icon: String = ""

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if !icon.isEmpty {
                        Image(systemName: icon).foregroundStyle(Theme.orangeLight)
                    }
                    Text(label).font(.caption).foregroundStyle(.secondary)
                }
                Text(value).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
                if !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }
}

struct SectionTitle: View {
    var text: String
    var body: some View {
        Text(text).font(.title3.bold()).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SportChip: View {
    var sport: Sport
    var selected: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(sport.title, systemImage: sport.icon)
                .font(.subheadline.bold())
                .padding(.horizontal, 15).padding(.vertical, 9)
                .background(selected ? Theme.orange : Color.white.opacity(0.08), in: Capsule())
                .foregroundStyle(selected ? .white : .secondary)
        }
        .buttonStyle(.plain)
    }
}

struct ProgressRing: View {
    var progress: Double // 0...1+
    var size: CGFloat = 92
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.14), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(LinearGradient(colors: [Theme.orange, Theme.orangeLight],
                                       startPoint: .bottomLeading, endPoint: .topTrailing),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(progress * 100))%").font(.headline.bold())
        }
        .frame(width: size, height: size)
    }
}
