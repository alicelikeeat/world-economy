import SwiftUI

@main
struct WorldEconomyApp: App {
    @StateObject private var store = DataStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(.cyan)
                .preferredColorScheme(.dark)
                .task { await store.refreshIfStale() }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("总览", systemImage: "globe.asia.australia") }
            CountryListView()
                .tabItem { Label("国家", systemImage: "flag") }
            CompareView()
                .tabItem { Label("对比", systemImage: "chart.xyaxis.line") }
            AnalysisView()
                .tabItem { Label("分析", systemImage: "function") }
            DataSettingsView()
                .tabItem { Label("数据", systemImage: "externaldrive") }
        }
        .minimizingTabBar()
    }
}
