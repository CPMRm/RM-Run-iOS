import SwiftUI
import MapKit
import Charts

struct DetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var activity: Activity
    @State private var showDeleteConfirm = false
    @State private var editingName = false
    @State private var newName = ""

    private var current: Activity {
        store.activities.first { $0.id == activity.id } ?? activity
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    routeMap
                    kpiGrid
                    if current.points.count > 2 {
                        paceChartCard
                        elevationChartCard
                    }
                    if !current.splits.isEmpty {
                        splitsCard
                    }
                    actionsCard
                }
                .padding(16)
            }
        }
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("重新命名", isPresented: $editingName) {
            TextField("活動名稱", text: $newName)
            Button("取消", role: .cancel) {}
            Button("儲存") {
                let trimmed = newName.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { store.rename(current, to: trimmed) }
            }
        }
        .confirmationDialog("刪除這筆活動？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("刪除", role: .destructive) {
                store.delete(current)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(current.name).font(.title.bold())
            Text("\(Fmt.day(current.date)) · \(current.sport.title) · \(Fmt.date(current.date))")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var routeMap: some View {
        if current.points.count > 1 {
            Map(initialPosition: .region(region)) {
                MapPolyline(coordinates: current.points.map { $0.coordinate })
                    .stroke(Theme.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                if let first = current.points.first {
                    Marker("起點", systemImage: "flag.fill", coordinate: first.coordinate).tint(.green)
                }
                if let last = current.points.last {
                    Marker("終點", systemImage: "flag.checkered", coordinate: last.coordinate).tint(.red)
                }
            }
            .mapStyle(.standard(elevation: .flat))
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
        } else {
            GlassCard {
                Label("這筆活動沒有 GPS 路線（匯入的摘要資料）", systemImage: "map")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var region: MKCoordinateRegion {
        let lats = current.points.map { $0.lat }
        let lons = current.points.map { $0.lon }
        let center = CLLocationCoordinate2D(
            latitude: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2,
            longitude: ((lons.min() ?? 0) + (lons.max() ?? 0)) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(((lats.max() ?? 0) - (lats.min() ?? 0)) * 1.4, 0.005),
            longitudeDelta: max(((lons.max() ?? 0) - (lons.min() ?? 0)) * 1.4, 0.005)
        )
        return MKCoordinateRegion(center: center, span: span)
    }

    private var kpiGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            KPIView(label: "距離", value: "\(Fmt.km(current.distance)) km", icon: "point.topleft.down.curvedto.point.bottomright.up")
            KPIView(label: "移動時間", value: Fmt.clock(current.movingTime),
                    note: "總時間 \(Fmt.clock(current.elapsedTime))", icon: "timer")
            KPIView(label: "平均配速", value: "\(Fmt.pace(current.avgPace)) /km",
                    note: String(format: "平均速度 %.1f km/h", current.avgSpeedKmh), icon: "speedometer")
            KPIView(label: "爬升", value: "\(Int(current.elevationGain)) m", icon: "mountain.2.fill")
            KPIView(label: "熱量", value: "\(Int(current.calories)) kcal", icon: "flame.fill")
            KPIView(label: current.avgHeartRate > 0 ? "平均心率" : "步數 / 步頻",
                    value: current.avgHeartRate > 0
                        ? "\(Int(current.avgHeartRate)) bpm"
                        : "\(current.steps)",
                    note: current.avgHeartRate > 0
                        ? "最高 \(Int(current.maxHeartRate)) bpm"
                        : (current.avgCadence > 0 ? "平均步頻 \(Int(current.avgCadence))" : ""),
                    icon: current.avgHeartRate > 0 ? "heart.fill" : "shoeprints.fill")
        }
    }

    /// 每 200 公尺取樣一點算配速，避免圖表太密
    private struct PaceSample: Identifiable {
        var id: Double { km }
        var km: Double
        var pace: Double
    }

    private var paceSamples: [PaceSample] {
        let pts = current.points
        guard pts.count > 2 else { return [] }
        var samples: [PaceSample] = []
        var ref = pts[0]
        for p in pts.dropFirst() {
            if p.dist - ref.dist >= 200 {
                let dt = p.t - ref.t
                let dd = (p.dist - ref.dist) / 1000
                if dt > 0, dd > 0 {
                    let pace = dt / dd
                    if pace > 120, pace < 1200 {
                        samples.append(PaceSample(km: p.dist / 1000, pace: pace))
                    }
                }
                ref = p
            }
        }
        return samples
    }

    private var paceChartCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("配速變化").font(.headline)
                Chart(paceSamples) { sample in
                    LineMark(x: .value("公里", sample.km), y: .value("配速", sample.pace / 60))
                        .foregroundStyle(Theme.orange)
                        .interpolationMethod(.catmullRom)
                    AreaMark(x: .value("公里", sample.km), y: .value("配速", sample.pace / 60))
                        .foregroundStyle(Theme.orange.opacity(0.18))
                        .interpolationMethod(.catmullRom)
                }
                .chartYAxisLabel("分/公里")
                .chartXAxisLabel("km")
                .frame(height: 170)
            }
        }
    }

    private var elevationChartCard: some View {
        let step = max(current.points.count / 120, 1)
        let sampled = stride(from: 0, to: current.points.count, by: step).map { current.points[$0] }
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("高度變化").font(.headline)
                Chart(sampled, id: \.dist) { p in
                    AreaMark(x: .value("公里", p.dist / 1000), y: .value("高度", p.alt))
                        .foregroundStyle(Color.blue.opacity(0.35))
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("公里", p.dist / 1000), y: .value("高度", p.alt))
                        .foregroundStyle(.blue)
                        .interpolationMethod(.catmullRom)
                }
                .chartYAxisLabel("m")
                .chartXAxisLabel("km")
                .frame(height: 150)
            }
        }
    }

    private var splitsCard: some View {
        let splits = current.splits
        let fastest = splits.map { $0.seconds }.min() ?? 0
        return GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("每公里分段").font(.headline)
                ForEach(splits) { split in
                    HStack {
                        Text("第 \(split.km) km")
                            .foregroundStyle(.secondary)
                            .frame(width: 76, alignment: .leading)
                        // 配速長條（越快越短、越亮）
                        GeometryReader { geo in
                            let ratio = fastest > 0 ? fastest / split.seconds : 1
                            RoundedRectangle(cornerRadius: 5)
                                .fill(split.seconds == fastest ? Theme.orange : Theme.orange.opacity(0.45))
                                .frame(width: max(geo.size.width * ratio, 24), height: 16)
                        }
                        .frame(height: 16)
                        Text(Fmt.pace(split.seconds))
                            .bold().monospacedDigit()
                            .frame(width: 56, alignment: .trailing)
                        if split.avgCadence > 0 {
                            Text("\(Int(split.avgCadence))")
                                .font(.caption).foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .trailing)
                        }
                    }
                    .font(.subheadline)
                }
                if splits.contains(where: { $0.avgCadence > 0 }) {
                    Text("右側小字為平均步頻").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var actionsCard: some View {
        GlassCard {
            VStack(spacing: 12) {
                if !current.points.isEmpty {
                    ShareLink(item: ImportExport.gpxFile(for: current)) {
                        Label("分享 / 匯出 GPX", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                HStack(spacing: 12) {
                    Button {
                        newName = current.name
                        editingName = true
                    } label: {
                        Label("重新命名", systemImage: "pencil")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("刪除", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
