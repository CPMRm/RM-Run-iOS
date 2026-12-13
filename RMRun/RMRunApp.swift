import SwiftUI

@main
struct RMRunApp: App {
    @StateObject private var store = Store()
    @StateObject private var tracker = Tracker()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(tracker)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var tracker: Tracker
    @State private var showRecord = false

    var body: some View {
        TabView {
            HomeView(showRecord: $showRecord)
                .tabItem { Label("首頁", systemImage: "house.fill") }
            HistoryView()
                .tabItem { Label("紀錄", systemImage: "list.bullet.rectangle.fill") }
            StatsView()
                .tabItem { Label("統計", systemImage: "chart.bar.fill") }
            SettingsView()
                .tabItem { Label("設定", systemImage: "gearshape.fill") }
        }
        .tint(Theme.orange)
        .fullScreenCover(isPresented: $showRecord) {
            RecordView()
        }
        .onAppear {
            if tracker.restoredDraft { showRecord = true }
        }
    }
}
