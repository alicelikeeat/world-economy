import SwiftUI

// MARK: - 《暗流》独立 app 的主界面（1.7 重新设计）
// 不再是世界经济 app 里的一个标签页：打开就是游戏。
// 上面一颗慢慢转的地球，下面是一叠 Liquid Glass 卡片：继续这一局、开新局、每周挑战、AI 观战，
// 底部一条玻璃停靠栏放勋章墙、排行榜、离线地图和怎么玩，右上角是设置。

struct DarkCurrentHome: View {
    @ObservedObject var game: GameController
    @EnvironmentObject var store: DataStore
    @ObservedObject private var medals = AchievementStore.shared
    @ObservedObject private var net = NetworkStatus.shared
    @State private var save: GameState? = DarkCurrentHome.currentSave()
    @State private var sheet: HomeSheet?
    @State private var appear = false
    @Namespace private var ns
    private let weekly = WeeklyChallenge.current()
    private let cfg = GameConfig.shared

    enum HomeSheet: Identifiable {
        case newGame(Int), board, how, medals, maps, settings, saves
        var id: String {
            switch self {
            case .newGame(let m): return "new-\(m)"
            case .board: return "board"
            case .how: return "how"
            case .medals: return "medals"
            case .maps: return "maps"
            case .settings: return "settings"
            case .saves: return "saves"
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
                    heroCard
                    tiles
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
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85).delay(0.1)) { appear = true }
        }
        .sheet(item: $sheet) { s in sheetView(s) }
    }

    // MARK: 顶部

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: net.online ? "wifi" : "wifi.slash").font(.caption.weight(.bold))
                Text(net.online ? "在线 · 苹果 3D 地图" : "离线 · 用存好的地图").font(.caption.weight(.semibold))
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
            .buttonStyle(.plain)
            .gameCapsule(tint: GameColor.amber, interactive: true)
            .gameGlassID("medal-chip", in: ns)
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape.fill").font(.subheadline.weight(.bold)).glassText()
                    .frame(width: 36, height: 36).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .gameGlass(Circle(), interactive: true)
            .gameGlassID("settings", in: ns)
        }
        .padding(.top, 4)
    }

    private var wordmark: some View {
        VStack(spacing: 2) {
            Text("暗流").font(.system(size: 64, weight: .heavy, design: .serif)).glassText()
                .shadow(color: GameColor.purple.opacity(0.7), radius: 22)
            Text("DARK CURRENT").font(.system(size: 11, weight: .bold, design: .rounded)).tracking(6).glassText(.white.opacity(0.6))
            Text("扮演神秘的「灯塔」，在贸易、关税和追捕之间穿梭").font(.footnote).glassText(.white.opacity(0.8)).padding(.top, 6)
        }
        .padding(.bottom, 4)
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
                            Text("继续这一局").font(.title3.weight(.bold)).glassText()
                            Text("总部\(game.world.country(s.hq)?.name ?? s.hq) · \(cfg.difficulty(s.difficultyID).name)\(s.endless == true ? " · 无限" : "")\(s.isSpectator ? " · 观战" : "")")
                                .font(.caption).glassText(.white.opacity(0.75))
                        }
                        Spacer()
                        Text("第 \(Int(s.day)) 天").font(.system(.headline, design: .rounded).weight(.heavy)).monospacedDigit().glassText(GameColor.mint)
                    }
                    GlassDivider()
                    HStack(spacing: 0) {
                        stat("现金", Money.format(s.cash), GameColor.mint)
                        stat("航线", "\(s.routes.count)")
                        stat("安全屋", "\(s.safehouses.count)", GameColor.purple)
                        stat("追捕", "\(s.agent.huntLevel) 级", s.agent.huntLevel >= 3 ? GameColor.coral : .white)
                    }
                }
                .padding(16).contentShape(RoundedRectangle(cornerRadius: 28))
            }
            .buttonStyle(.plain)
            .gamePanel(28, tint: GameColor.mint, interactive: true)
            .gameGlassID("hero", in: ns)
        } else {
            Button { sheet = .newGame(0) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "light.beacon.max.fill").font(.title3.weight(.bold)).glassText(GameColor.amber)
                        .frame(width: 48, height: 48).gameGlass(Circle(), tint: GameColor.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("开始第一局").font(.title3.weight(.bold)).glassText()
                        Text("选一个总部，把第一批货运出去").font(.caption).glassText(.white.opacity(0.75))
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).glassText(.white.opacity(0.6))
                }
                .padding(16).contentShape(RoundedRectangle(cornerRadius: 28))
            }
            .buttonStyle(.plain)
            .gamePanel(28, tint: GameColor.amber, interactive: true)
            .gameGlassID("hero", in: ns)
        }
    }

    private func stat(_ t: String, _ v: String, _ c: Color = .white) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).glassText(c)
            Text(t).font(.caption2).glassText(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 三张卡

    private var tiles: some View {
        HStack(spacing: 10) {
            tile("新的一局", save == nil ? "普通或无限" : "会覆盖当前存档", "plus", GameColor.sky, id: "t-new") { sheet = .newGame(0) }
            tile("每周挑战", weekly.title, "calendar.badge.clock", GameColor.amber, id: "t-week") {
                game.newGame(hq: weekly.hq, difficultyID: weekly.difficultyID, weekly: weekly, store: store)
            }
            tile("AI 观战", "看集团互相厮杀", "eye.fill", GameColor.purple, id: "t-ai") { sheet = .newGame(2) }
        }
    }

    private func tile(_ title: String, _ note: String, _ symbol: String, _ c: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.headline).glassText(c)
                    .frame(width: 38, height: 38).gameGlass(Circle(), tint: c)
                Spacer(minLength: 0)
                Text(title).font(.subheadline.weight(.bold)).lineLimit(1).glassText()
                Text(note).font(.caption2).lineLimit(1).minimumScaleFactor(0.75).glassText(.white.opacity(0.65))
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .padding(12)
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .gamePanel(24, interactive: true)
        .gameGlassID(id, in: ns)
    }

    // MARK: 停靠栏

    private var dock: some View {
        HStack(spacing: 0) {
            dockItem("存档", "tray.full.fill", GameColor.purple) { sheet = .saves }
            dockItem("勋章墙", "medal.fill", GameColor.amber) { sheet = .medals }
            dockItem("排行榜", "list.number", GameColor.mint) { sheet = .board }
            dockItem("离线地图", "map.fill", GameColor.sky) { sheet = .maps }
            dockItem("怎么玩", "questionmark.circle.fill", .white) { sheet = .how }
        }
        .padding(.vertical, 6).padding(.horizontal, 6)
        .gameCapsule()
        .gameGlassID("dock", in: ns)
    }

    private func dockItem(_ t: String, _ symbol: String, _ c: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).glassText(c)
                Text(t).font(.system(size: 10, weight: .semibold)).glassText(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
        }
    }
}

// MARK: - 设置

struct DarkCurrentSettings: View {
    @ObservedObject private var energy = EnergyMonitor.shared
    @ObservedObject private var cache = MapSnapshotCache.shared
    @AppStorage(GameMapView.modeKey) private var mapMode = "apple"
    @State private var auto = MapSnapshotCache.shared.autoCache

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v)（build \(b)）"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassGroup(spacing: 12) {
                    VStack(spacing: 12) {
                        group("画面", "sparkles.tv", GameColor.purple) {
                            HStack(spacing: 8) {
                                ForEach(EnergyMode.allCases) { m in
                                    choice(m.name, energy.chosen == m, GameColor.purple) { energy.chosen = m }
                                }
                            }
                            Text(energy.effective != energy.chosen ? energy.label : GamePlayView.energyHint(energy.chosen))
                                .font(.caption).glassText(.white.opacity(0.7))
                        }
                        group("游戏地图", "globe.asia.australia.fill", GameColor.sky) {
                            HStack(spacing: 8) {
                                choice("苹果 3D 卫星图", mapMode == "apple", GameColor.sky) { mapMode = "apple" }
                                choice("离线地球", mapMode != "apple", GameColor.sky) { mapMode = "globe" }
                            }
                            Text("断网时会自动换成离线地球；追击时用存好的街道图。").font(.caption).glassText(.white.opacity(0.7))
                        }
                        group("离线地图", "map.fill", GameColor.mint) {
                            Toggle(isOn: Binding(get: { auto }, set: { auto = $0; cache.autoCache = $0 })) {
                                Text("联网时自动拍下据点街区和航线").font(.subheadline).glassText()
                            }
                            .tint(GameColor.mint)
                            NavigationLink {
                                OfflineMapsView(embedded: true)
                            } label: {
                                HStack {
                                    Text("管理离线地图").font(.subheadline.weight(.semibold)).glassText()
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.6))
                                }
                                .padding(.vertical, 6).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        group("关于", "info.circle.fill", .white) {
                            Text("暗流 \(version)").font(.subheadline.weight(.semibold)).glassText()
                            Text("存档、排行榜和勋章都只存在这台设备上。")
                                .font(.caption).glassText(.white.opacity(0.7))
                            Text("数据和地图：世界银行（经济数据）、Natural Earth（城市港口机场，公有领域）、NASA Blue Marble（地球贴图，公有领域）、Apple 地图、\(OfflineMapSource.attribution)。\(OfflineMapSource.license)")
                                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(16).padding(.bottom, 20)
                }
            }
            .background(StarfieldBackground().ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private func group<C: View>(_ title: String, _ symbol: String, _ c: Color, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.headline).glassText(c)
            content()
        }
        .sheetCard()
    }

    private func choice(_ t: String, _ on: Bool, _ c: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .glassText(on ? c : .white.opacity(0.85))
                .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .gameCapsule(tint: on ? c : nil, interactive: true)
    }
}
