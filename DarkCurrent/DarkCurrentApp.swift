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
        var name = args[i + 1]
        for l in ["_en", "_ja", "_es", "_zh"] where name.hasSuffix(l) { name.removeLast(l.count) }
        return DarkShot(rawValue: name)
    }()

    var body: some View {
        if let shot { DarkShotHost(screen: shot) } else { DarkCurrentTab(standalone: true) }
    }
}

enum DarkShot: String {
    case home, settings, offlinemaps, gameplay, agent, gameroutes, gameupgrades, gamechase, gamechaseoffline
    case gameempire, gamecities, gamespectate, gameunderworld, gamemedals, gamemeddle, gamespectatemarket
    case gameops, gamefaith, gamesaves, gamegoods
    case gamenation, gamenationmap, gameaistrength, gameroutepanel, gamerouteedit, gameautomanage
    case gamecity, gamecitysheet, gameflow, gameflowbatch, gameflowmarket, gameflowmap, gamebases, gamebasesheet, gamebasehire, gamebasemap
    case gamestress, gameload, gamecontinue
    /// 1.14 太空篇
    case gamespace, gamespacehud, gamespaceplanet, gamespacemoon, gamespacecolonies, gamespacelaunch, gamespacepad, gamespaceincident, gamespacestart, gamespacesim, gamespacehome
    /// 1.15 多重宇宙篇
    /// 1.16 星球建国
    case gamespacestates, gamespaceflights2, gamespacecorona, gamespacecoronamap
    case gamenationbudget, gamenationdebt, gamenationindustry
    case gameplanetledger, gameplanetbudget, gameplanetdebt, gameoffline
    case gamerift, gamerifthud, gameriftworld, gameriftcold, gameriftfuture, gameriftruns, gameriftsend, gameriftechoes, gameriftchrono, gameriftincident, gameriftstart, gamerifthome
    /// 测试用：走真实的主界面流程（新开一局 / 继续这一局），不用演示数据
    case realnew, realcontinue
    /// 1.21 新界面
    case gamemapclean, gameevent, gamelens
}

struct DarkShotHost: View {
    let screen: DarkShot

    init(screen: DarkShot) {
        self.screen = screen
        guard !Self.seeded else { return }
        Self.seeded = true
        if screen == .home { Self.seedSave() }
        if screen == .realnew { RealFlowTest.mode = "new" }
        if screen == .realcontinue { RealFlowTest.mode = "continue" }
        if screen == .offlinemaps { Self.seedPacks() }
        if screen == .gamesaves { Self.seedSlots() }
        if screen == .gameriftstart || screen == .gamerifthome {
            UserDefaults.standard.set(true, forKey: SpaceUnlock.key)
            UserDefaults.standard.set(true, forKey: RiftUnlock.key)
            UserDefaults.standard.set(60.0, forKey: RiftUnlock.prestigeKey)
            if screen == .gamerifthome { Self.seedSave() }
        }
        if screen == .gamespacestart || screen == .gamespacehome {
            UserDefaults.standard.set(true, forKey: SpaceUnlock.key)
            UserDefaults.standard.set(60.0, forKey: SpaceUnlock.prestigeKey)
            if screen == .gamespacehome { Self.seedSave() }
        }
    }

    var body: some View {
        switch screen {
        case .home:
            DarkCurrentTab(standalone: true)
        case .realnew:
            DarkCurrentTab(standalone: true)
        case .realcontinue:
            DarkCurrentTab(standalone: true)
        case .settings:
            DarkCurrentSettings()
        case .offlinemaps:
            OfflineMapsView()
        case .gameplay: DarkCurrentTab(autoDemo: true)
        case .gamelens: DarkCurrentTab(autoDemo: true)
        case .gamemapclean: DarkCurrentTab(autoDemo: true, demoMode: "mapclean")
        case .gameevent: DarkCurrentTab(autoDemo: true, demoMode: "event")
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
        case .gameops: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.operatives))
        case .gamefaith: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.faith))
        case .gamesaves: DarkCurrentTab(autoDemo: true, demoSheet: .saves)
        case .gamenation: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.nation), demoMode: "nation")
        case .gamenationbudget: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.nation), demoMode: "nationbudget")
        case .gamenationdebt: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.nation), demoMode: "nationdebt")
        case .gamenationindustry: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.nation), demoMode: "nationindustry")
        case .gamenationmap: DarkCurrentTab(autoDemo: true, demoMode: "nation")
        case .gameaistrength: DarkCurrentTab(autoDemo: true, demoSheet: .empire(.rivals), demoMode: "spectate")
        case .gameroutepanel: DarkCurrentTab(autoDemo: true, demoMode: "route")
        case .gamerouteedit: DarkCurrentTab(autoDemo: true, demoMode: "routeedit")
        case .gameautomanage: DarkCurrentTab(autoDemo: true, demoSheet: .autoManage, demoMode: "auto")
        case .gamecity: DarkCurrentTab(autoDemo: true, demoMode: "city")
        case .gamecitysheet: DarkCurrentTab(autoDemo: true, demoMode: "citysheet")
        case .gameflow: DarkCurrentTab(autoDemo: true, demoMode: "flow")
        case .gameflowbatch: DarkCurrentTab(autoDemo: true, demoMode: "flowbatch")
        case .gameflowmarket: DarkCurrentTab(autoDemo: true, demoMode: "flowmarket")
        case .gameflowmap: DarkCurrentTab(autoDemo: true, demoMode: "flowmap")
        case .gamebases: DarkCurrentTab(autoDemo: true, demoMode: "bases")
        case .gamebasesheet: DarkCurrentTab(autoDemo: true, demoMode: "basesheet")
        case .gamebasehire: DarkCurrentTab(autoDemo: true, demoMode: "basehire")
        case .gamebasemap: DarkCurrentTab(autoDemo: true, demoMode: "basemap")
        case .gamestress: DarkCurrentTab(autoDemo: true, demoMode: "stress")
        case .gameload: DarkCurrentTab(autoDemo: true, demoMode: "load")
        case .gamecontinue: DarkCurrentTab(autoDemo: true, demoMode: "continue")
        case .gamegoods: DarkCurrentTab(autoDemo: true, demoSheet: .newRoute(origin: "CHN", dest: "BRA"))
        case .gamespace: DarkCurrentTab(autoDemo: true, demoSheet: .space(.map), demoMode: "space")
        case .gamespacehud: DarkCurrentTab(autoDemo: true, demoMode: "spacehud")
        case .gamespaceplanet: DarkCurrentTab(autoDemo: true, demoSheet: .space(.map), demoMode: "spaceplanet")
        case .gamespacemoon: DarkCurrentTab(autoDemo: true, demoSheet: .space(.map), demoMode: "spacemoon")
        case .gamespacecolonies: DarkCurrentTab(autoDemo: true, demoSheet: .space(.colonies), demoMode: "space")
        case .gamespacelaunch: DarkCurrentTab(autoDemo: true, demoSheet: .space(.flights), demoMode: "spacelaunch")
        case .gamespacepad: DarkCurrentTab(autoDemo: true, demoSheet: .space(.pad), demoMode: "space")
        case .gamespaceincident: DarkCurrentTab(autoDemo: true, demoMode: "spaceincident")
        case .gamespacesim: DarkCurrentTab(autoDemo: true, demoSheet: .space(.flights), demoMode: "spacesim")
        case .gamespacehome: DarkCurrentTab(standalone: true)
        case .gamespacestates: DarkCurrentTab(autoDemo: true, demoSheet: .space(.states), demoMode: "spacestates")
        case .gameplanetledger: DarkCurrentTab(autoDemo: true, demoSheet: .space(.states), demoMode: "spacestatesecon")
        case .gameplanetbudget: DarkCurrentTab(autoDemo: true, demoSheet: .space(.states), demoMode: "spacestateseconbudget")
        case .gameplanetdebt: DarkCurrentTab(autoDemo: true, demoSheet: .space(.states), demoMode: "spacestatesecondebt")
        case .gameoffline: DarkCurrentTab(autoDemo: true, demoMode: "spaceoffline")
        case .gamespaceflights2: DarkCurrentTab(autoDemo: true, demoSheet: .space(.flights), demoMode: "spacestates")
        case .gamespacecorona: DarkCurrentTab(autoDemo: true, demoSheet: .space(.map), demoMode: "spacecorona")
        case .gamespacecoronamap: DarkCurrentTab(autoDemo: true, demoSheet: .space(.map), demoMode: "spacecoronamap")
        case .gamerift: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.worlds), demoMode: "rift")
        case .gamerifthud: DarkCurrentTab(autoDemo: true, demoMode: "rifthud")
        case .gameriftworld: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.worlds), demoMode: "riftworld")
        case .gameriftcold: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.worlds), demoMode: "riftcold")
        case .gameriftfuture: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.worlds), demoMode: "riftfuture")
        case .gameriftruns: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.runs), demoMode: "rift")
        case .gameriftsend: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.runs), demoMode: "riftsend")
        case .gameriftechoes: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.echoes), demoMode: "rift")
        case .gameriftchrono: DarkCurrentTab(autoDemo: true, demoSheet: .rift(.chrono), demoMode: "rift")
        case .gameriftincident: DarkCurrentTab(autoDemo: true, demoMode: "riftincident")
        case .gamerifthome: DarkCurrentTab(standalone: true)
        case .gameriftstart:
            ZStack {
                StarfieldBackground().ignoresSafeArea()
                RiftStartSheet { _, _ in }
            }
            .preferredColorScheme(.dark)
        case .gamespacestart:
            ZStack {
                StarfieldBackground().ignoresSafeArea()
                SpaceStartSheet { _, _ in }
            }
            .preferredColorScheme(.dark)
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

    /// 存档截图：先放两份别的存档
    static func seedSlots() {
        let g = GameController()
        g.demo(days: 90)
        g.stop()
        guard let s = g.engine?.state else { return }
        SaveSlots.create(s, name: LS("第一局 · 中国 · 普通"), kind: .manual)
        var s2 = s
        s2.hq = "BRA"
        s2.day = 263
        s2.spectator = true
        SaveSlots.create(s2, name: LS("巴西 · AI 旁观"), kind: .imported)
        SaveSlots.activeID = nil
    }

    /// 离线地图截图：示例的下载列表
    static func seedPacks() {
        func p(_ name: String, _ c: String) -> GeoPoint {
            PlacesData.shared.all.first { $0.kind == .city && $0.name == name && $0.country == c }?.point ?? GeoPoint(lat: 31.23, lon: 121.47)
        }
        OfflinePackManager.shared.useDemo([
            (LS("上海"), "CHN", p(LS("上海"), "CHN"), .city, .complete, 1),
            (LS("新加坡"), "SGP", p(LS("新加坡"), "SGP"), .district, .complete, 1),
            (LS("鹿特丹"), "NLD", p(LS("鹿特丹"), "NLD"), .district, .downloading, 0.62),
        ])
    }
}
