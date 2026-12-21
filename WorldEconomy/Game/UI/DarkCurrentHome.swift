import SwiftUI

// MARK: - 《暗流》独立 app 的主界面（1.7 重新设计）
// 不再是世界经济 app 里的一个标签页：打开就是游戏。
// 上面一颗慢慢转的地球，下面是一叠 Liquid Glass 卡片：继续这一局、开新局、每周挑战、AI 观战，
// 底部一条玻璃停靠栏放勋章墙、排行榜、离线地图和怎么玩，右上角是设置。

/// 测试用：像玩家一样从主界面新开一局或继续，记下进程内存
enum RealFlowTest {
    static var mode: String? = nil
    private static var done = false

    @MainActor
    static func run(game: GameController, store: DataStore) {
        guard let m = mode, !done else { return }
        done = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            print("DCTEST real \(m) start")
            if m == "new" {
                game.newGame(hq: "CHN", difficultyID: "normal", weekly: nil, store: store, endless: false, spectator: false, startOptions: [])
            } else {
                print("DCTEST real continue \(game.continueGame())")
            }
            var n = 0
            Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
                n += 1
                print("DCTEST real tick \(n) mem \(Int(GameController.footprintMB())) MB marks \(SatelliteMapCoordinator.markCount) day \(game.engine?.state.dayInt ?? -1)")
                if n == 6 { game.save(); print("DCTEST real saved") }
            }
        }
    }
}

struct DarkCurrentHome: View {
    @ObservedObject var game: GameController
    @EnvironmentObject var store: DataStore
    @ObservedObject private var medals = AchievementStore.shared
    @ObservedObject private var net = NetworkStatus.shared
    /// 进主界面时读一次（以前写在属性初值里，界面每次重建都会把整个存档解一遍）
    @State private var save: GameState? = nil
    @State private var crashed = CrashGuard.shared.lastOpenCrashed
    @AppStorage(GameMapView.modeKey) private var mapMode = "apple"
    @State private var sheet: HomeSheet?
    @State private var appear = false
    @Namespace private var ns
    private let weekly = WeeklyChallenge.current()
    private let cfg = GameConfig.shared

    enum HomeSheet: Identifiable {
        case newGame(Int), board, how, medals, maps, settings, saves, space, rift
        var id: String {
            switch self {
            case .newGame(let m): return "new-\(m)"
            case .board: return "board"
            case .how: return "how"
            case .medals: return "medals"
            case .maps: return "maps"
            case .settings: return "settings"
            case .saves: return "saves"
            case .space: return "space"
            case .rift: return "rift"
            }
        }
    }

    static func currentSave() -> GameState? {
        guard let s = SaveStore.load(), !s.outcome.isOver else { return nil }
        return s
    }

    var body: some View {
        ZStack {
            StarfieldBackground()
            GeometryReader { geo in
                GlobeView(controller: game, interactive: false)
                    .frame(width: geo.size.width * 1.25, height: geo.size.width * 1.25)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.30)
                    .opacity(0.95)
            }
            .ignoresSafeArea()
            LinearGradient(colors: [.clear, .black.opacity(0.35), .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            GlassGroup(spacing: 12) {
                VStack(spacing: 12) {
                    topBar
                    Spacer(minLength: 0)
                    wordmark
                    if crashed && save != nil { safeOpenCard }
                    heroCard
                    tiles
                    // 1.14 太空篇、1.15 多重宇宙篇的入口合成一块，主界面的视图类型不再变深
                    AnyView(ChapterHomeStrips(ns: ns, space: { sheet = .space }, rift: { sheet = .rift }))
                    dock
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .frame(maxWidth: 560)
                .opacity(appear ? 1 : 0)
                .offset(y: appear ? 0 : 24)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            save = Self.currentSave()
            crashed = CrashGuard.shared.lastOpenCrashed
            RealFlowTest.run(game: game, store: store)
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85).delay(0.1)) { appear = true }
        }
        .sheet(item: $sheet) { s in sheetView(s) }
    }

    // MARK: 顶部

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: net.online ? "wifi" : "wifi.slash").font(.caption.weight(.bold))
                Text(LD(net.online ? LS("在线 · 苹果 3D 地图") : LS("离线 · 用存好的地图"))).font(.caption.weight(.semibold))
            }
            .glassText(net.online ? .white.opacity(0.85) : GameColor.amber)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .gameCapsule(tint: net.online ? nil : GameColor.amber)
            Spacer()
            Button { sheet = .medals } label: {
                HStack(spacing: 5) {
                    Image(systemName: "medal.fill").font(.caption.weight(.bold))
                    Text("\(medals.count().got)/\(medals.count().total)").font(.caption.weight(.bold)).monospacedDigit()
                }
                .glassText(GameColor.amber)
                .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: GameColor.amber, interactive: true)
            .gameGlassID("medal-chip", in: ns)
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape.fill").font(.subheadline.weight(.bold)).glassText()
                    .frame(width: 36, height: 36).contentShape(Circle())
            }
            .buttonStyle(GlassPressStyle())
            .gameGlass(Circle(), interactive: true)
            .gameGlassID("settings", in: ns)
        }
        .padding(.top, 4)
    }

    private var wordmark: some View {
        VStack(spacing: 2) {
            Text(LS("暗流")).font(.system(size: 64, weight: .heavy, design: .serif)).glassText()
                .shadow(color: GameColor.purple.opacity(0.7), radius: 22)
            Text("DARK CURRENT").font(.system(size: 11, weight: .bold, design: .rounded)).tracking(6).glassText(.white.opacity(0.6))
            Text(LS("扮演神秘的「灯塔」，在贸易、关税和追捕之间穿梭")).font(.footnote).glassText(.white.opacity(0.8)).padding(.top, 6)
        }
        .padding(.bottom, 4)
    }

    // MARK: 上次打开时闪退了（1.13）

    private var safeOpenCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").font(.headline).glassText(GameColor.amber)
                Text(LS("上次打开这一局时 app 退出了")).font(.subheadline.weight(.bold)).glassText()
            }
            Text(LS("可以先用安全方式打开：地图换成离线地球，画面调到省电。设置里能导出闪退报告。"))
                .font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button {
                    mapMode = "globe"
                    EnergyMonitor.shared.chosen = .saver
                    crashed = false
                    _ = game.continueGame()
                } label: {
                    Text(LS("安全打开")).font(.caption.weight(.bold)).glassText(GameColor.amber)
                        .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle()).gameCapsule(tint: GameColor.amber, interactive: true)
                Button {
                    crashed = false
                    _ = game.continueGame()
                } label: {
                    Text(LS("照常打开")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.85))
                        .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle()).gameCapsule(tint: nil, interactive: true)
            }
        }
        .padding(14)
        .gamePanel(22, tint: GameColor.amber, interactive: false)
    }

    // MARK: 继续这一局

    @ViewBuilder
    private var heroCard: some View {
        if let s = save {
            Button { _ = game.continueGame() } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Image(systemName: "play.fill").font(.title3.weight(.bold)).glassText(GameColor.mint)
                            .frame(width: 48, height: 48).gameGlass(Circle(), tint: GameColor.mint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LS("继续这一局")).font(.title3.weight(.bold)).glassText()
                            Text(LS("总部{0} · {1}{2}{3}", game.world.country(s.hq)?.name ?? s.hq, cfg.difficulty(s.difficultyID).name, s.endless == true ? LS(" · 无限") : "", s.isSpectator ? LS(" · 观战") : ""))
                                .font(.caption).glassText(.white.opacity(0.75))
                        }
                        Spacer()
                        Text(LS("第 {0} 天", Int(s.day))).font(.system(.headline, design: .rounded).weight(.heavy)).monospacedDigit().glassText(GameColor.mint)
                    }
                    GlassDivider()
                    HStack(spacing: 0) {
                        stat(LS("现金"), Money.format(s.cash), GameColor.mint)
                        stat(LS("航线"), "\(s.routes.count)")
                        stat(LS("安全屋"), "\(s.safehouses.count)", GameColor.purple)
                        stat(LS("追捕"), LS("{0} 级", s.agent.huntLevel), s.agent.huntLevel >= 3 ? GameColor.coral : .white)
                    }
                }
                .padding(16).contentShape(RoundedRectangle(cornerRadius: 28))
            }
            .buttonStyle(GlassPressStyle())
            .gamePanel(28, tint: GameColor.mint, interactive: true)
            .gameGlassID("hero", in: ns)
        } else {
            Button { sheet = .newGame(0) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "light.beacon.max.fill").font(.title3.weight(.bold)).glassText(GameColor.amber)
                        .frame(width: 48, height: 48).gameGlass(Circle(), tint: GameColor.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LS("开始第一局")).font(.title3.weight(.bold)).glassText()
                        Text(LS("选一个总部，把第一批货运出去")).font(.caption).glassText(.white.opacity(0.75))
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).glassText(.white.opacity(0.6))
                }
                .padding(16).contentShape(RoundedRectangle(cornerRadius: 28))
            }
            .buttonStyle(GlassPressStyle())
            .gamePanel(28, tint: GameColor.amber, interactive: true)
            .gameGlassID("hero", in: ns)
        }
    }

    private func stat(_ t: String, _ v: String, _ c: Color = .white) -> some View {
        VStack(spacing: 2) {
            Text(LD(v)).font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).glassText(c)
            Text(LD(t)).font(.caption2).glassText(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 三张卡

    private var tiles: some View {
        HStack(spacing: 10) {
            tile(LS("新的一局"), save == nil ? LS("普通或无限") : LS("会覆盖当前存档"), "plus", GameColor.sky, id: "t-new") { sheet = .newGame(0) }
            tile(LS("每周挑战"), weekly.title, "calendar.badge.clock", GameColor.amber, id: "t-week") {
                game.newGame(hq: weekly.hq, difficultyID: weekly.difficultyID, weekly: weekly, store: store)
            }
            tile(LS("AI 观战"), LS("看集团互相厮杀"), "eye.fill", GameColor.purple, id: "t-ai") { sheet = .newGame(2) }
        }
    }

    private func tile(_ title: String, _ note: String, _ symbol: String, _ c: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.headline).glassText(c)
                    .frame(width: 38, height: 38).gameGlass(Circle(), tint: c)
                Spacer(minLength: 0)
                Text(LD(title)).font(.subheadline.weight(.bold)).lineLimit(1).glassText()
                Text(LD(note)).font(.caption2).lineLimit(1).minimumScaleFactor(0.75).glassText(.white.opacity(0.65))
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .padding(12)
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(GlassPressStyle())
        .gamePanel(24, interactive: true)
        .gameGlassID(id, in: ns)
    }

    // MARK: 停靠栏

    private var dock: some View {
        HStack(spacing: 0) {
            dockItem(LS("存档"), "tray.full.fill", GameColor.purple) { sheet = .saves }
            dockItem(LS("勋章墙"), "medal.fill", GameColor.amber) { sheet = .medals }
            dockItem(LS("排行榜"), "list.number", GameColor.mint) { sheet = .board }
            dockItem(LS("离线地图"), "map.fill", GameColor.sky) { sheet = .maps }
            dockItem(LS("怎么玩"), "questionmark.circle.fill", .white) { sheet = .how }
        }
        .padding(.vertical, 6).padding(.horizontal, 6)
        .gameCapsule()
        .gameGlassID("dock", in: ns)
    }

    private func dockItem(_ t: String, _ symbol: String, _ c: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).glassText(c)
                Text(LD(t)).font(.system(size: 10, weight: .semibold)).glassText(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
    }

    // MARK: 面板

    @ViewBuilder
    private func sheetView(_ s: HomeSheet) -> some View {
        switch s {
        case .newGame(let m):
            NewGameSheet(initialMode: m) { hq, diff, mode, opts in
                sheet = nil
                game.newGame(hq: hq, difficultyID: diff, weekly: nil, store: store, endless: mode == 1, spectator: mode == 2, startOptions: opts)
            }
            .presentationDetents([.large])
            .legacySheetGlass()
        case .board: LeaderboardView(game: game)
        case .how: NavigationStack { HowToPlayView() }.legacySheetGlass()
        case .medals: AchievementsSheet()
        case .maps: OfflineMapsView().legacySheetGlass()
        case .settings: DarkCurrentSettings().legacySheetGlass()
        case .saves:
            SavesView(game: game) { sheet = nil }
                .presentationDetents([.large])
                .legacySheetGlass()
                .onDisappear { save = Self.currentSave() }
        case .space:
            // 每个篇章的开局页都包成 AnyView，主界面的视图类型不再随篇章变深
            AnyView(SpaceStartSheet { hq, diff in
                sheet = nil
                game.newGame(hq: hq, difficultyID: diff, weekly: nil, store: store, startOptions: ["space", "prestige\(Int(SpaceUnlock.prestige))"])
            }
            .presentationDetents([.large])
            .legacySheetGlass())
        case .rift:
            AnyView(RiftStartSheet { hq, diff in
                sheet = nil
                game.newGame(hq: hq, difficultyID: diff, weekly: nil, store: store, startOptions: ["rift", "prestige\(Int(RiftUnlock.prestige))"])
            }
            .presentationDetents([.large])
            .legacySheetGlass())
        }
    }
}

// MARK: - 设置

/// 语言切换：设置里换语言时先刷新设置页，关掉设置页后再刷新整个界面
final class LangState: ObservableObject {
    static let shared = LangState()
    @Published var code = L10n.shared.code
    @Published var applied = L10n.shared.code
}

struct DarkCurrentSettings: View {
    @ObservedObject private var energy = EnergyMonitor.shared
    @ObservedObject private var lang = LangState.shared
    @State private var langChoice = L10n.choice
    @ObservedObject private var cache = MapSnapshotCache.shared
    @AppStorage(GameMapView.modeKey) private var mapMode = "apple"
    @State private var auto = MapSnapshotCache.shared.autoCache
    @State private var reports: [URL] = CrashGuard.reports()

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return LS("{0}（build {1}）", v, b)
    }

    @AppStorage(GameController.pauseOnViewKey) private var pauseOnView = false

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassGroup(spacing: 12) {
                    VStack(spacing: 12) {
                        group(LS("画面"), "sparkles.tv", GameColor.purple) {
                            HStack(spacing: 8) {
                                ForEach(EnergyMode.allCases) { m in
                                    choice(m.name, energy.chosen == m, GameColor.purple) { energy.chosen = m }
                                }
                            }
                            Text(LD(energy.effective != energy.chosen ? energy.label : GamePlayView.energyHint(energy.chosen)))
                                .font(.caption).glassText(.white.opacity(0.7))
                            AnyView(UIStyleRow())
                            AnyView(HeatSettingsGroup())
                        }
                        group(LS("时间"), "clock.fill", GameColor.sky) {
                            Toggle(isOn: $pauseOnView) {
                                Text(LS("看面板时暂停时间")).font(.subheadline).glassText()
                            }
                            .tint(GameColor.sky)
                            Text(LS("关着时，打开面板时间照常走；遇到要你决定的事，面板会自动收起。打开游戏菜单时总是暂停。"))
                                .font(.caption).glassText(.white.opacity(0.7))
                            AnyView(AwaySettings())
                        }
                        group(LS("语言"), "character.bubble.fill", GameColor.amber) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                                ForEach(GameLanguage.allCases) { l in
                                    choice(l.label, langChoice == l, GameColor.amber) {
                                        langChoice = l
                                        L10n.choice = l
                                        lang.code = L10n.shared.code
                                    }
                                }
                            }
                            Text(LS("城市、港口和机场在英文、日文、西班牙文里都用英文名。")).font(.caption).glassText(.white.opacity(0.7))
                        }
                        group(LS("游戏地图"), "globe.asia.australia.fill", GameColor.sky) {
                            HStack(spacing: 8) {
                                choice(LS("苹果 3D 卫星图"), mapMode == "apple", GameColor.sky) { mapMode = "apple" }
                                choice(LS("离线地球"), mapMode != "apple", GameColor.sky) { mapMode = "globe" }
                            }
                            Text(LS("断网时会自动换成离线地球；追击时用存好的街道图。")).font(.caption).glassText(.white.opacity(0.7))
                        }
                        group(LS("离线地图"), "map.fill", GameColor.mint) {
                            Toggle(isOn: Binding(get: { auto }, set: { auto = $0; cache.autoCache = $0 })) {
                                Text(LS("联网时自动拍下据点街区和航线")).font(.subheadline).glassText()
                            }
                            .tint(GameColor.mint)
                            NavigationLink {
                                OfflineMapsView(embedded: true)
                            } label: {
                                HStack {
                                    Text(LS("管理离线地图")).font(.subheadline.weight(.semibold)).glassText()
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.6))
                                }
                                .padding(.vertical, 6).contentShape(Rectangle())
                            }
                            .buttonStyle(GlassPressStyle())
                        }
                        group(LS("闪退报告"), "ladybug.fill", GameColor.coral) {
                            if reports.isEmpty {
                                Text(LS("还没有闪退报告。app 闪退以后，下次打开时 iPhone 会把报告交到这里，有时要等一会儿。"))
                                    .font(.caption).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text(LS("收到 {0} 份闪退报告，导出后发给开发者就能看到是哪里出的问题。", reports.count))
                                    .font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 8) {
                                    ShareLink(items: reports) {
                                        Text(LS("导出闪退报告")).font(.caption.weight(.bold)).glassText(GameColor.coral)
                                            .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
                                    }
                                    .buttonStyle(GlassPressStyle()).gameCapsule(tint: GameColor.coral, interactive: true)
                                    choice(LS("清除"), false, GameColor.coral) {
                                        CrashGuard.clearReports()
                                        reports = CrashGuard.reports()
                                    }
                                }
                            }
                            Text(LS("也可以在 iPhone 的「设置 → 隐私与安全性 → 分析与改进 → 分析数据」里找 DarkCurrent 开头的记录。"))
                                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                        }
                        group(LS("关于"), "info.circle.fill", .white) {
                            Text(LS("暗流 {0}", version)).font(.subheadline.weight(.semibold)).glassText()
                            Text(LS("存档、排行榜和勋章都只存在这台设备上。"))
                                .font(.caption).glassText(.white.opacity(0.7))
                            Text(LS("数据和地图：世界银行（经济数据）、Natural Earth（城市港口机场，公有领域）、NASA Blue Marble（地球贴图，公有领域）、NASA / USGS 行星贴图（月球、火星、金星、谷神星，公有领域）、Apple 地图、{0}。{1}", OfflineMapSource.attribution, OfflineMapSource.license))
                                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(16).padding(.bottom, 20)
                }
            }
            .background(StarfieldBackground().ignoresSafeArea())
            .navigationTitle(LS("设置"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .onDisappear { lang.applied = lang.code }
    }

    private func group<C: View>(_ title: String, _ symbol: String, _ c: Color, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(LD(title), systemImage: symbol).font(.headline).glassText(c)
            content()
        }
        .sheetCard()
    }

    private func choice(_ t: String, _ on: Bool, _ c: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LD(t)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .glassText(on ? c : .white.opacity(0.85))
                .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? c : nil, interactive: true)
    }
}
