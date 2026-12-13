import SwiftUI
import UniformTypeIdentifiers

struct HistoryView: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var sportFilter: Sport?
    @State private var showImporter = false
    @State private var importMessage: String?

    private var filtered: [Activity] {
        store.activities.filter { a in
            (sportFilter == nil || a.sport == sportFilter) &&
            (query.isEmpty || a.name.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                VStack(spacing: 12) {
                    filterBar
                    if filtered.isEmpty {
                        emptyState
                    } else {
                        List {
                            ForEach(filtered) { activity in
                                NavigationLink {
                                    DetailView(activity: activity)
                                } label: {
                                    ActivityRow(activity: activity)
                                }
                                .listRowBackground(Color.white.opacity(0.04))
                            }
                            .onDelete { offsets in
                                for i in offsets { store.delete(filtered[i]) }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle("活動紀錄")
            .searchable(text: $query, prompt: "搜尋活動名稱")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Label("匯入", systemImage: "square.and.arrow.down")
                    }
                }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [.data],
                          allowsMultipleSelection: true) { result in
                handleImport(result)
            }
            .alert("匯入結果", isPresented: Binding(
                get: { importMessage != nil },
                set: { if !$0 { importMessage = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    sportFilter = nil
                } label: {
                    Text("全部")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 15).padding(.vertical, 9)
                        .background(sportFilter == nil ? Theme.orange : Color.white.opacity(0.08), in: Capsule())
                        .foregroundStyle(sportFilter == nil ? .white : .secondary)
                }
                .buttonStyle(.plain)
                ForEach(Sport.allCases) { sport in
                    SportChip(sport: sport, selected: sportFilter == sport) {
                        sportFilter = sportFilter == sport ? nil : sport
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("🏃").font(.system(size: 54))
            Text(store.activities.isEmpty ? "還沒有活動紀錄" : "沒有符合的活動")
                .font(.headline)
            Text("去首頁按開始跑步，或右上角匯入 Strava 的 GPX / activities.csv")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var all: [Activity] = []
            for url in urls {
                all += ImportExport.importFile(at: url)
            }
            if all.isEmpty {
                importMessage = "沒有讀到活動。支援 GPX 檔與 Strava 匯出的 activities.csv。"
            } else {
                let added = store.addImported(all)
                importMessage = "匯入 \(added) 筆活動（重複的已自動略過）。"
            }
        case .failure(let error):
            importMessage = "匯入失敗：\(error.localizedDescription)"
        }
    }
}

struct ActivityRow: View {
    var activity: Activity

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Theme.orange.opacity(0.16))
                    .frame(width: 46, height: 46)
                Image(systemName: activity.sport.icon)
                    .foregroundStyle(Theme.orangeLight)
                    .font(.title3)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(activity.name).font(.headline).lineLimit(1)
                Text("\(Fmt.date(activity.date)) · \(activity.sport.title)")
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Text("\(Fmt.km(activity.distance)) km").bold()
                    Text(Fmt.clock(activity.movingTime))
                    Text("\(Fmt.pace(activity.avgPace)) /km")
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}
