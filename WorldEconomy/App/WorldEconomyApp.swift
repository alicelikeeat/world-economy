import SwiftUI

@main
struct WorldEconomyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = DataStore()
    @StateObject private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(router)
                .tint(.cyan)
                .preferredColorScheme(.dark)
                .task { await store.refreshIfStale() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var router: AppRouter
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
        GlassTabContainer()
    }
}

enum ShotScreen: String {
    case dashboard, countries, country, indicator, compare, analysis, quadrant, learn, school, quiz, bank, concept
    case game, gameplay, agent, gameroutes, gameupgrades, gamechase, gameempire, gamespectate, gameunderworld, gamemedals
}

/// 截图模式下直接打开某个页面
struct ShotHost: View {
    let screen: ShotScreen
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        switch screen {
        case .dashboard, .countries, .compare, .analysis, .learn, .game:
            GlassTabContainer()
                .onAppear {
                    switch screen {
                    case .countries: router.tab = 1
                    case .compare: router.tab = 2
                    case .analysis: router.tab = 3
                    case .learn: router.tab = 4
                    case .game: router.tab = 5
                    default: router.tab = 0
                    }
                }
        case .gameplay:
            DarkCurrentTab(autoDemo: true)
        case .agent:
            DarkCurrentTab(autoDemo: true, demoSheet: .agent)
        case .gameroutes:
            DarkCurrentTab(autoDemo: true, demoSheet: .routes)
        case .gameupgrades:
            DarkCurrentTab(autoDemo: true, demoSheet: .upgrades)
        case .gamechase:
            DarkCurrentTab(autoDemo: true, demoMode: "chase")
        case .gameempire:
            DarkCurrentTab(autoDemo: true, demoSheet: .empire(.rivals))
        case .gamespectate:
            DarkCurrentTab(autoDemo: true, demoMode: "spectate")
        case .gameunderworld:
            DarkCurrentTab(autoDemo: true, demoSheet: .empire(.underworld))
        case .gamemedals:
            ZStack {
                StarfieldBackground().ignoresSafeArea()
                AchievementsSheet()
            }
            .preferredColorScheme(.dark)
            .onAppear {
                let ids = ["firstBranch", "houses10", "taxDodger", "partner", "heroActs", "spymaster", "fakeDeath", "cityLord", "warTrader", "starMerchant", "escapeArtist"]
                AchievementStore.shared.record(ids, hq: "CHN", day: 412, difficulty: "normal")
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

// MARK: - 自定义玻璃标签栏
// iPhone 的系统标签栏最多放 5 个，第 6 个会被折进「More」。
// 这里自己排 6 个页面，每个页面第一次打开后一直保留状态，底部是一条 Liquid Glass 标签栏。

struct AppTab: Identifiable {
    let id: Int
    let title: String
    let symbol: String

    static let all: [AppTab] = [
        AppTab(id: 0, title: "总览", symbol: "globe.asia.australia"),
        AppTab(id: 1, title: "国家", symbol: "flag"),
        AppTab(id: 2, title: "对比", symbol: "chart.xyaxis.line"),
        AppTab(id: 3, title: "分析", symbol: "function"),
        AppTab(id: 4, title: "学堂", symbol: "graduationcap"),
        AppTab(id: AppRouter.gameTab, title: "暗流", symbol: "light.beacon.max")
    ]
}

struct GlassTabContainer: View {
    @EnvironmentObject private var router: AppRouter
    @State private var visited: Set<Int> = []

    private var showBar: Bool { !(router.tab == AppRouter.gameTab && router.hideBar) }

    var body: some View {
        ZStack {
            ForEach(AppTab.all) { t in
                if visited.contains(t.id) || router.tab == t.id {
                    page(t.id)
                        .opacity(router.tab == t.id ? 1 : 0)
                        .allowsHitTesting(router.tab == t.id)
                        .accessibilityHidden(router.tab != t.id)
                        .zIndex(router.tab == t.id ? 1 : 0)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showBar {
                GlassTabBar(selection: $router.tab)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.3), value: showBar)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear { visited.insert(router.tab) }
        .onChange(of: router.tab) { _, t in visited.insert(t) }
    }

    @ViewBuilder private func page(_ id: Int) -> some View {
        switch id {
        case 0: DashboardView()
        case 1: CountryListView()
        case 2: CompareView()
        case 3: AnalysisView()
        case 4: LearnView()
        default: DarkCurrentTab()
        }
    }
}

struct GlassTabBar: View {
    @Binding var selection: Int
    @Namespace private var ns

    var body: some View {
        bar
            .padding(.horizontal, 14)
            .padding(.bottom, 2)
            .sensoryFeedback(.selection, trigger: selection)
    }

    @ViewBuilder private var bar: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 12) { items }
        } else {
            items
        }
        #else
        items
        #endif
    }

    private var items: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.all) { t in
                let on = selection == t.id
                let tint: Color = t.id == AppRouter.gameTab ? GameColor.purple : .cyan
                Button {
                    withAnimation(.smooth(duration: 0.32)) { selection = t.id }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.symbol)
                            .symbolVariant(on ? .fill : .none)
                            .font(.system(size: 17, weight: on ? .semibold : .regular))
                            .frame(height: 22)
                        Text(t.title).font(.system(size: 10, weight: on ? .bold : .medium))
                            .lineLimit(1)
                    }
                    .glassText(on ? tint : .white.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background {
                        if on {
                            Capsule()
                                .fill(tint.opacity(0.16))
                                .overlay(Capsule().strokeBorder(
                                    LinearGradient(colors: [.white.opacity(0.55), tint.opacity(0.35), .white.opacity(0.08)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                                .shadow(color: tint.opacity(0.35), radius: 8)
                                .matchedGeometryEffect(id: "selected", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .frame(maxWidth: 560)
        .gameCapsule(interactive: true)
    }
}
