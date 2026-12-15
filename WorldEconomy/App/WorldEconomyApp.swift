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
    /// 截图模式：启动参数 -shot <名称>，只用于在模拟器里自动截图
    private let shot: String? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()

    var body: some View {
        if let shot, let screen = ShotScreen(rawValue: shot) {
            ShotHost(screen: screen)
        } else {
            tabs
        }
    }

    private var tabs: some View {
        TabView {
            DashboardView()
                .tabItem { Label("总览", systemImage: "globe.asia.australia") }
            CountryListView()
                .tabItem { Label("国家", systemImage: "flag") }
            CompareView()
                .tabItem { Label("对比", systemImage: "chart.xyaxis.line") }
            AnalysisView()
                .tabItem { Label("分析", systemImage: "function") }
            LearnView()
                .tabItem { Label("学堂", systemImage: "graduationcap") }
        }
        .minimizingTabBar()
    }
}

enum ShotScreen: String {
    case dashboard, countries, country, indicator, compare, analysis, quadrant, learn, school, quiz, bank, concept
}

/// 截图模式下直接打开某个页面
struct ShotHost: View {
    let screen: ShotScreen
    @State private var tab = 0

    var body: some View {
        switch screen {
        case .dashboard, .countries, .compare, .analysis, .learn:
            TabView(selection: $tab) {
                DashboardView().tabItem { Label("总览", systemImage: "globe.asia.australia") }.tag(0)
                CountryListView().tabItem { Label("国家", systemImage: "flag") }.tag(1)
                CompareView().tabItem { Label("对比", systemImage: "chart.xyaxis.line") }.tag(2)
                AnalysisView().tabItem { Label("分析", systemImage: "function") }.tag(3)
                LearnView().tabItem { Label("学堂", systemImage: "graduationcap") }.tag(4)
            }
            .minimizingTabBar()
            .onAppear {
                switch screen {
                case .countries: tab = 1
                case .compare: tab = 2
                case .analysis: tab = 3
                case .learn: tab = 4
                default: tab = 0
                }
            }
        default:
            NavigationStack { detail.economyScreen() }
        }
    }

    @ViewBuilder private var detail: some View {
        let china = Country.with(id: "CHN") ?? Country.world
        switch screen {
        case .country: CountryDetailView(country: china)
        case .indicator: IndicatorDetailView(country: china, indicator: .gdpGrowth)
        case .quadrant: QuadrantView().navigationTitle("增长与通胀四象限")
        case .school: SchoolDetailView(school: School.all.first { $0.id == "keynesian" } ?? School.all[0])
        case .quiz: QuizView()
        case .bank: CentralBankGame()
        case .concept: ConceptDetailView(concept: Concept.all[0])
        default: EmptyView()
        }
    }
}
