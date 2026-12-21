import SwiftUI

// MARK: - 《暗流》标签页入口

struct DarkCurrentTab: View {
    @StateObject private var game = GameController()
    @ObservedObject private var lang = LangState.shared
    @EnvironmentObject private var router: AppRouter
    @Environment(\.scenePhase) private var phase
    var autoDemo = false
    var demoSheet: GameSheet? = nil
    var demoMode: String? = nil
    /// 独立的《暗流》app：用重新设计的主界面
    var standalone = false

    var body: some View {
        NavigationStack {
            Group {
                if game.engine != nil {
                    GamePlayView(game: game)
                        .toolbar(.hidden, for: .navigationBar)
                } else if standalone {
                    DarkCurrentHome(game: game)
                        .toolbar(.hidden, for: .navigationBar)
                } else {
                    GameMenuView(game: game)
                        .toolbar(.hidden, for: .navigationBar)
                }
            }
            .id(lang.applied)   // 换了语言，整个界面按新语言重画
        }
        .environment(\.inDarkCurrent, true)
        .onChange(of: phase) { _, p in
            // 1.19：到后台时记下离开的时间、排好提醒；回来时结算离线收益、取消提醒
            if p == .background && !autoDemo { game.leaving() }
            if p == .active && !autoDemo { game.returning() }
            if p != .active { game.save() }
            // 到后台或者锁屏时，时间和地图都停下来
            guard !autoDemo else { return }
            game.suspended = p != .active || router.tab != AppRouter.gameTab
        }
        .onAppear {
            if autoDemo && game.engine == nil { game.demo(sheet: demoSheet, mode: demoMode) }
            game.suspended = !autoDemo && router.tab != AppRouter.gameTab
        }
        .onChange(of: game.engine != nil, initial: true) { _, inGame in
            if !autoDemo { router.hideBar = inGame }
        }
        .onChange(of: router.tab) { _, t in
            guard !autoDemo else { return }
            game.suspended = t != AppRouter.gameTab
            if t != AppRouter.gameTab { game.save() }
        }
    }
}

// MARK: - 主菜单

struct GameMenuView: View {
    @ObservedObject var game: GameController
    @EnvironmentObject var store: DataStore
    @State private var showNew = false
    @State private var showBoard = false
    @State private var showHow = false
    @State private var showMedals = false
    @State private var hasSave = false
    @Namespace private var ns
    private let weekly = WeeklyChallenge.current()

    var body: some View {
        ZStack {
            StarfieldBackground()
            GeometryReader { geo in
                GlobeView(controller: game, interactive: false)
                    .frame(width: geo.size.width, height: geo.size.width * 1.05)
                    .offset(y: geo.size.height * 0.04)
                    .opacity(0.95)
            }
            .ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                VStack(spacing: 6) {
                    Text(LS("暗流")).font(.system(size: 56, weight: .heavy, design: .serif)).glassText()
                        .shadow(color: GameColor.purple.opacity(0.6), radius: 18)
                    Text(LS("扮演神秘的「灯塔」，在贸易、关税和追捕之间穿梭")).font(.subheadline).glassText(.white.opacity(0.8))
                }
                .padding(.horizontal, 26).padding(.vertical, 16)
                .gamePanel(28)
                GlassGroup(spacing: 10) {
                    VStack(spacing: 10) {
                        if hasSave {
                            menuButton(LS("继续游戏"), "play.fill", tint: GameColor.mint, id: "continue") { game.continueGame() }
                        }
                        menuButton(LS("新游戏"), "plus", tint: hasSave ? nil : GameColor.mint, id: "new") { showNew = true }
                        weeklyButton
                        HStack(spacing: 10) {
                            menuButton(LS("排行榜"), "list.number", tint: nil, id: "board") { showBoard = true }
                            menuButton(LS("怎么玩"), "questionmark", tint: nil, id: "how") { showHow = true }
                        }
                        menuButton(LS("勋章墙 · {0}/{1}", AchievementStore.shared.count().got, AchievementStore.shared.count().total), "medal.fill", tint: GameColor.amber, id: "medals") { showMedals = true }
                    }
                }
                Text(LD(game.cloud.statusText)).font(.caption2).multilineTextAlignment(.center).glassText(.white.opacity(0.6))
                    .padding(.horizontal, 14).padding(.vertical, 6).gameCapsule()
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
            .frame(maxWidth: 520)
        }
        .onAppear { hasSave = SaveStore.hasSave }
        .sheet(isPresented: $showNew) {
            NewGameSheet { hq, diff, mode, opts in
                showNew = false
                game.newGame(hq: hq, difficultyID: diff, weekly: nil, store: store, endless: mode == 1, spectator: mode == 2, startOptions: opts)
            }
            .presentationDetents([.large])
            .legacySheetGlass()
        }
        .sheet(isPresented: $showBoard) { LeaderboardView(game: game) }
        .sheet(isPresented: $showHow) { NavigationStack { HowToPlayView() }.legacySheetGlass() }
        .sheet(isPresented: $showMedals) { AchievementsSheet() }
    }

    private var weeklyButton: some View {
        Button {
            game.newGame(hq: weekly.hq, difficultyID: weekly.difficultyID, weekly: weekly, store: store)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.clock").font(.title3).glassText(GameColor.amber)
                    .frame(width: 40, height: 40).gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LS("每周挑战 · {0}", weekly.title)).font(.headline).glassText()
                    Text(LS("总部固定在{0}，所有人同一个随机种子", game.world.country(weekly.hq)?.name ?? weekly.hq)).font(.caption).glassText(.white.opacity(0.75))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(GlassPressStyle())
        .gamePanel(24, tint: GameColor.amber, interactive: true)
        .gameGlassID("weekly", in: ns)
    }

    private func menuButton(_ title: String, _ symbol: String, tint: Color?, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(LD(title), systemImage: symbol).font(.headline).glassText()
                .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: tint, interactive: true)
        .gameGlassID(id, in: ns)
    }
}

// MARK: - 新游戏：选总部和难度

struct NewGameSheet: View {
    let start: (String, String, Int, [String]) -> Void   // 总部、难度、模式（0 普通，1 无限，2 AI 旁观）、开局选项
    @State private var hq = "CHN"
    @State private var startPicks: Set<String> = []
    @ObservedObject private var medals = AchievementStore.shared
    @State private var difficulty = "normal"
    @State private var mode: Int
    @State private var meddleLevel: MeddleLevel = .light
    @State private var aiLevel = 0
    @State private var pilotLevel = 3
    @State private var rubber = false
    @State private var search = ""
    private let world = WorldData.shared
    private let cfg = GameConfig.shared

    init(initialMode: Int = 0, start: @escaping (String, String, Int, [String]) -> Void) {
        self.start = start
        _mode = State(initialValue: initialMode)
    }

    private let picks: [(String, String)] = [
        ("CHN", LS("超大市场，起步收入高")), ("SGP", LS("航运枢纽，但本国市场小")), ("NLD", LS("欧洲门户，关税低")),
        ("ARE", LS("航空枢纽，连接亚非欧")), ("USA", LS("最大经济体，海关严格")), ("BRA", LS("南美大国，关税高")),
        ("NGA", LS("非洲人口大国，难度高")), ("IND", LS("高关税，走私诱惑大")), ("TUR", LS("横跨欧亚的陆路枢纽"))
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(LS("难度")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
                        GlassGroup(spacing: 8) {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(cfg.difficulties) { d in
                                    let open = medals.unlocked(d)
                                    let tint = d.id == "nightmare" ? GameColor.coral : GameColor.mint
                                    Button { if open { difficulty = d.id } } label: {
                                        VStack(spacing: 2) {
                                            HStack(spacing: 4) {
                                                if !open { Image(systemName: "lock.fill").font(.caption2) }
                                                Text(LD(d.name)).font(.subheadline.weight(.semibold))
                                            }
                                            Text(LD(open ? LS("目标 {0} · {1} 国", Money.format(d.targetNetWorth), d.targetCountries) : LS("拿到一枚传说勋章解锁"))).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
                                        }
                                        .glassText(difficulty == d.id ? tint : .white.opacity(open ? 1 : 0.45))
                                        .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                                    }
                                    .buttonStyle(GlassPressStyle())
                                    .gameCapsule(tint: difficulty == d.id ? tint : nil, interactive: true)
                                }
                            }
                        }
                        if !medals.startOptions.isEmpty && mode != 2 {
                            Text(LS("开局选项（勋章奖励）")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7)).padding(.top, 4)
                            ForEach(medals.startOptions) { o in
                                Button {
                                    if startPicks.contains(o.id) { startPicks.remove(o.id) } else { startPicks.insert(o.id) }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: startPicks.contains(o.id) ? "checkmark.circle.fill" : "circle").glassText(startPicks.contains(o.id) ? GameColor.amber : .white.opacity(0.6))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(LD(o.name)).font(.footnote.weight(.semibold)).glassText()
                                            Text(LD(o.text)).font(.caption2).glassText(.white.opacity(0.7))
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
                                }
                                .buttonStyle(GlassPressStyle())
                                .gameCapsule(tint: startPicks.contains(o.id) ? GameColor.amber : nil, interactive: true)
                            }
                        }
                        Text(LS("模式")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7)).padding(.top, 4)
                        GlassGroup(spacing: 8) {
                            HStack(spacing: 8) {
                                modeButton(LS("普通"), LS("达到目标就赢"), on: mode == 0) { mode = 0 }
                                modeButton(LS("无限模式"), LS("压力越来越大"), on: mode == 1) { mode = 1 }
                                modeButton(LS("AI 旁观"), LS("看各集团互相厮杀"), on: mode == 2) { mode = 2 }
                            }
                        }
                        if mode == 2 {
                            Text(LS("灯塔和四个对手集团都由 AI 操作，谁先称霸谁赢。所有面板都能点开看。你可以选要不要在背后推一把："))
                                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 8) {
                                ForEach(MeddleLevel.allCases) { l in
                                    modeButton(l.name, l.note, on: meddleLevel == l) { meddleLevel = l }
                                }
                            }
                        }
                        AIStartPicker(level: $aiLevel, pilot: $pilotLevel, rubber: $rubber, spectator: mode == 2)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(LS("总部设在哪里")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
                        TextField(LS("搜索有港口的国家"), text: $search)
                            .textFieldStyle(.plain).padding(.horizontal, 12).padding(.vertical, 9).gameCapsule()
                        ForEach(options, id: \.0) { (id, note) in
                            Button { hq = id } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(LD(world.country(id)?.name ?? id)).font(.subheadline.weight(.semibold)).glassText()
                                        Text(LD(note)).font(.caption).glassText(.white.opacity(0.7))
                                    }
                                    Spacer()
                                    if hq == id { Image(systemName: "checkmark.circle.fill").glassText(GameColor.mint) }
                                }
                                .padding(.vertical, 7).contentShape(Rectangle())
                            }
                            .buttonStyle(GlassPressStyle())
                            GlassDivider()
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)

                    Button { start(hq, difficulty, mode, startOptions) } label: {
                        Text(LD(mode == 2 ? LS("开始观战") : LS("在{0}开张", world.country(hq)?.name ?? hq))).font(.headline).glassText()
                            .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(tint: GameColor.mint, interactive: true)
                }
                .padding(16)
            }
            .navigationTitle(LS("新游戏"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var startOptions: [String] {
        var o = mode == 2 ? [meddleLevel.option, "pilot\(pilotLevel)"] : Array(startPicks).sorted()
        if aiLevel > 0 { o.append("ai\(aiLevel)") }
        if rubber { o.append("rubber") }
        return o
    }

    private func modeButton(_ title: String, _ note: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(LD(title)).font(.subheadline.weight(.semibold))
                Text(LD(note)).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .glassText(on ? GameColor.purple : .white)
            .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.purple : nil, interactive: true)
    }

    private var options: [(String, String)] {
        let q = search.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return picks }
        return world.countries.filter { $0.port != nil && ($0.name.contains(q) || $0.nameEn.localizedCaseInsensitiveContains(q)) }
            .prefix(20).map { ($0.id, $0.regionName) }
    }
}

// MARK: - 排行榜

struct LeaderboardView: View {
    @ObservedObject var game: GameController
    @State private var weeklyOnly = true
    @State private var entries: [ScoreEntry] = []
    private let weekly = WeeklyChallenge.current()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    GlassGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            tab(LS("本周挑战"), weeklyOnly) { weeklyOnly = true }
                            tab(LS("全部成绩"), !weeklyOnly) { weeklyOnly = false }
                        }
                    }
                    if entries.isEmpty {
                        Text(LD(weeklyOnly ? LS("本周还没有成绩。玩一局每周挑战试试。") : LS("还没有成绩。")))
                            .font(.subheadline).glassText(.white.opacity(0.8))
                            .padding(20).frame(maxWidth: .infinity).gamePanel(22)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(entries.enumerated()), id: \.element.id) { i, s in
                                HStack(spacing: 12) {
                                    Text("\(i + 1)").font(.system(.headline, design: .rounded).weight(.heavy)).monospacedDigit()
                                        .glassText(i < 3 ? GameColor.amber : .white.opacity(0.7))
                                        .frame(width: 34, height: 34).gameGlass(Circle(), tint: i < 3 ? GameColor.amber : nil)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(LS("{0} · 总部{1}", s.player, game.world.country(s.hq)?.name ?? s.hq)).font(.subheadline.weight(.semibold)).glassText()
                                        Text(LS("{0} · 第 {1} 天 · {2}", s.won ? LS("胜利") : LS("失败"), s.days, s.date.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN"))))).font(.caption).glassText(.white.opacity(0.65))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(s.score)").font(.subheadline.weight(.bold)).monospacedDigit().glassText(GameColor.mint)
                                        if s.stars > 0 {
                                            HStack(spacing: 1) { ForEach(0..<s.stars, id: \.self) { _ in Image(systemName: "star.fill").font(.system(size: 9)) } }.glassText(GameColor.amber)
                                        }
                                    }
                                }
                                .padding(.vertical, 8)
                                GlassDivider()
                            }
                        }
                        .padding(14).gamePanel(22)
                    }
                    Text(LD(game.cloud.statusText + LS("。联网排行榜和云存档要接一个服务器，接上之后这里会显示所有玩家的成绩。")))
                        .font(.caption2).glassText(.white.opacity(0.6))
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).gamePanel(18)
                }
                .padding(16)
            }
            .navigationTitle(weeklyOnly ? LS("排行榜 · {0}", weekly.title) : LS("排行榜"))
            .navigationBarTitleDisplayMode(.inline)
            .task(id: weeklyOnly) { entries = await game.cloud.leaderboard(week: weeklyOnly ? weekly.id : nil) }
        }
        .legacySheetGlass()
    }

    private func tab(_ t: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LD(t)).font(.subheadline.weight(.semibold)).glassText(on ? GameColor.mint : .white.opacity(0.8))
                .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: on ? GameColor.mint : nil, interactive: true)
    }
}
