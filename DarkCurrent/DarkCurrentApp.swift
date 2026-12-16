import SwiftUI

// MARK: - 《暗流》独立 app
// 和「世界经济」共用同一个仓库和全部游戏代码，只是入口不同：打开就是游戏主界面。

@main
struct DarkCurrentApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = DataStore()
    @StateObject private var router: AppRouter = {
        let r = AppRouter()
        r.tab = AppRouter.gameTab     // 只有游戏这一页
        return r
    }()

    var body: some Scene {
        WindowGroup {
            DarkCurrentRoot()
                .environmentObject(store)
                .environmentObject(router)
                .tint(GameColor.amber)
                .preferredColorScheme(.dark)
        }
    }
}

struct DarkCurrentRoot: View {
    /// 截图模式：启动参数 -shot <名称>
    private let shot: DarkShot? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-shot"), i + 1 < args.count else { return nil }
        return DarkShot(rawValue: args[i + 1])
    }()

    var body: some View {
        if let shot { DarkShotHost(screen: shot) } else { DarkCurrentTab(standalone: true) }
    }
}

enum DarkShot: String {
    case home, settings, offlinemaps, gameplay, agent, gameroutes, gameupgrades, gamechase, gamechaseoffline
    case gameempire, gamecities, gamespectate, gameunderworld, gamemedals, gamemeddle, gamespectatemarket
}

struct DarkShotHost: View {
    let screen: DarkShot

    init(screen: DarkShot) {
        self.screen = screen
        guard !Self.seeded else { return }
        Self.seeded = true
        if screen == .home { Self.seedSave() }
        if screen == .offlinemaps { Self.seedPacks() }
    }

    var body: some View {
        switch screen {
        case .home:
            DarkCurrentTab(standalone: true)
        case .settings:
            DarkCurrentSettings()
        case .offlinemaps:
            OfflineMapsView()
        case .gameplay: DarkCurrentTab(autoDemo: true)
        case .agent: DarkCurrentTab(autoDemo: true, demoSheet: .agent)
        case .gameroutes: DarkCurrentTab(autoDemo: true, demoSheet: .routes)
        case .gameupgrades: DarkCurrentTab(autoDemo: true, demoSheet: .upgrades)
        case .gamechase, .gamechaseoffline: DarkCurrentTab(autoDemo: true, demoMode: "chase")
        case .gameempire: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.rivals))
        case .gamecities: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.cities))
        case .gamespectate: DarkCurrentTab(autoDemo: true, demoMode: "spectate")
        case .gamemeddle: DarkCurrentTab(autoDemo: true, demoSheet: .meddle, demoMode: "spectate")
        case .gamespectatemarket: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.market), demoMode: "spectate")
        case .gameunderworld: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.underworld))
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
        }
    }

    private static var seeded = false

    /// 主界面截图：放一个正在进行的存档，好显示「继续这一局」
    static func seedSave() {
        let g = GameController()
        g.demo(days: 180)
        if let s = g.engine?.state { SaveStore.save(s) }
    }

    /// 离线地图截图：示例的下载列表
    static func seedPacks() {
        func p(_ name: String, _ c: String) -> GeoPoint {
            PlacesData.shared.all.first { $0.kind == .city && $0.name == name && $0.country == c }?.point ?? GeoPoint(lat: 31.23, lon: 121.47)
        }
        OfflinePackManager.shared.useDemo([
            ("上海", "CHN", p("上海", "CHN"), .city, .complete, 1),
            ("新加坡", "SGP", p("新加坡", "SGP"), .district, .complete, 1),
            ("鹿特丹", "NLD", p("鹿特丹", "NLD"), .district, .downloading, 0.62),
        ])
    }
}
