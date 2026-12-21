import SwiftUI

// MARK: - 游戏主界面：地球 + 玻璃 HUD

enum GameSheet: Identifiable, Equatable {
    case routes, upgrades, world, intel, agent, newRoute(origin: String?, dest: String?), concept(String), howTo, cheats, empire(EmpireTab), offlineMaps, meddle, saves
    case editRoute(Int), autoManage
    /// 1.10：城市详情（城市名、国家）
    case city(String, String)
    /// 1.11：货物流动
    case flow(FlowTab)
    /// 1.12：基地详情
    case base(Int)
    /// 1.14：太空篇
    case space(SpaceTab)
    /// 1.15：多重宇宙篇
    case rift(RiftTab)

    var id: String {
        switch self {
        case .routes: return "routes"
        case .upgrades: return "upgrades"
        case .world: return "world"
        case .intel: return "intel"
        case .agent: return "agent"
        case .newRoute(let o, let d): return "new-\(o ?? "")-\(d ?? "")"
        case .concept(let c): return "concept-\(c)"
        case .howTo: return "howto"
        case .cheats: return "cheats"
        case .empire(let t): return "empire-\(t.rawValue)"
        case .offlineMaps: return "offline-maps"
        case .meddle: return "meddle"
        case .saves: return "saves"
        case .editRoute(let id): return "edit-route-\(id)"
        case .autoManage: return "auto-manage"
        case .city(let c, let n): return "city-\(n)-\(c)"
        case .flow(let t): return "flow-\(t.rawValue)"
        case .base(let id): return "base-\(id)"
        case .space(let t): return "space-\(t.rawValue)"
        case .rift(let t): return "rift-\(t.rawValue)"
        }
    }
}

struct GamePlayView: View {
    @ObservedObject var game: GameController
    @EnvironmentObject var store: DataStore
    @State private var sheet: GameSheet?
    @State private var showMenu = false
    @State private var lastSpeed: Double = 1
    @Namespace private var glassNS
    @AppStorage(GameMapView.modeKey) private var mapMode = "apple"
    @ObservedObject private var energy = EnergyMonitor.shared

    // 1.13.1：这一页的视图类型原来嵌套得太深（顶栏、面板、弹窗、菜单全叠在一个类型里），
    // iOS 27 在真机主线程（只有 1 MB 栈）上解析这个类型时会把栈用完，一进游戏就闪退。
    // 现在按块用 AnyView 隔开，每块的类型都很浅。模拟器主线程栈有 8 MB，所以云端测不出来。
    var body: some View {
        PerfProbe.count(.body)
        return AnyView(lifecycle(AnyView(dialogs(AnyView(sheets(AnyView(layers)))))))
    }

    private var layers: some View {
        ZStack {
            StarfieldBackground()
            GameMapView(controller: game)
                .ignoresSafeArea()
            if let e = game.engine {
                hud(e)
            }
            // 街头追击：全屏街景（旁观模式里由 AI 自己选路）
            if let e = game.engine, let ch = e.state.chase, !game.isSpectating, !e.autoHandles("chase") {
                AnyView(ChaseView(game: game, chase: ch, engine: e)
                    .id(ch.startedDay * 1000 + (e.state.agent.chases ?? 0)))
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(5)
            }
            if let m = game.medal {
                AnyView(VStack {
                    MedalToast(a: m).frame(maxWidth: 420).padding(.horizontal, 16).padding(.top, 70)
                    Spacer()
                })
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
                .zIndex(8)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: game.engine?.state.chase == nil)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: game.medal?.id)
    }

    private var needsDecision: Bool {
        guard let e = game.engine, !game.isSpectating else { return false }
        return (e.state.pending != nil && !e.autoHandles("events")) || (e.state.chase != nil && !e.autoHandles("chase"))
    }

    private func sheets(_ v: AnyView) -> some View {
        v.sheet(item: $sheet) { s in
            GameSheetHost(game: game, sheet: s, open: { sheet = $0 })
                .environmentObject(store)
                .environment(\.inDarkCurrent, true)
        }
        // 1.17：默认看面板时时间照常走（设置里可以改回暂停）；打开游戏菜单时总是暂停
        .onChange(of: sheet) { _, s in
            game.viewingPanel = s != nil
            game.modalPause = (s != nil && GameController.pauseOnView) || showMenu
        }
        .onChange(of: showMenu) { _, m in game.modalPause = m || (sheet != nil && GameController.pauseOnView) }
        // 时间在走时冒出要你决定的事（事件、街头追击），把面板收起来让你看到
        .onChange(of: needsDecision) { _, need in
            if need && sheet != nil && !GameController.pauseOnView { sheet = nil }
        }
        // 地图上点基地、面板里点基地行时，打开对应的面板
        .onChange(of: game.requestedSheet) { _, r in
            guard let r else { return }
            game.requestedSheet = nil
            sheet = r
        }
    }

    private func dialogs(_ v: AnyView) -> some View {
        v.confirmationDialog(LS("游戏菜单"), isPresented: $showMenu, titleVisibility: .visible) {
            menuButtons
        }
    }

    @ViewBuilder
    private var menuButtons: some View {
        Button(LS("保存并回到主菜单")) { game.quitToMenu() }
        Button(LS("另存一份")) { _ = game.saveCopy() }
        Button(LS("存档管理")) { sheet = .saves }
        if !game.isSpectating { Button(LD(game.engine?.isAutoManaged == true ? LS("AI 代管（进行中）") : LS("AI 代管"))) { sheet = .autoManage } }
        Button(LS("怎么玩")) { sheet = .howTo }
        Button(LD(mapMode == "apple" ? LS("地图：切换到离线地球") : LS("地图：切换到苹果 3D 卫星图"))) {
            mapMode = mapMode == "apple" ? "globe" : "apple"
        }
        Button(LS("离线地图")) { sheet = .offlineMaps }
        Button(LS("{0}（点一下切换）", energy.label)) {
            energy.cycle()
            game.showToast(LS("画面：{0}。{1}", energy.chosen.name, Self.energyHint(energy.chosen)))
        }
        Button(LS("作弊")) { sheet = .cheats }
        Button(LS("继续"), role: .cancel) {}
    }

    private func lifecycle(_ v: AnyView) -> some View {
        v.onAppear {
            OrientationLock.set(true)
            if let r = game.requestedSheet { game.requestedSheet = nil; sheet = r; return }
            if let e = game.engine, !e.state.seenTutorial {
                game.mutate { $0.state.seenTutorial = true }
                sheet = .howTo
            }
        }
        .onDisappear { OrientationLock.set(false) }
        // 联网时，据点或航线变了就补拍街区和航线快照（等几秒，别和动画抢）
        .task(id: game.structureVersion) {
            guard !game.isSpectating, let e = game.engine, e.state.chase == nil else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { return }
            await MapSnapshotCache.shared.refresh(for: e, limit: 3)
        }
    }

    static func energyHint(_ m: EnergyMode) -> String {
        switch m {
        case .smooth: return LS("动画最顺，手机会热一些")
        case .balanced: return LS("顺滑和发热之间折中")
        case .saver: return LS("最凉最省电，地图平面、标记少一些")
        }
    }

    private func hud(_ e: GameEngine) -> AnyView {
        AnyView(ZStack {
            AnyView(hudMain(e))
            AnyView(hudOverlays(e))
        })
    }

    private func hudMain(_ e: GameEngine) -> some View {
        GlassGroup(spacing: 14) {
            VStack(spacing: 10) {
                AnyView(topBar(e))
                if let n = e.state.news.last {
                    AnyView(newsTicker(n))
                }
                // 1.10：点了城市、港口、机场或自己的建筑，左上角显示城市名和国旗
                if let pl = game.selectedPlace {
                    AnyView(CityTag(game: game, engine: e, place: pl, open: { sheet = $0 })
                        .gameGlassID("citytag", in: glassNS))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                if e.state.isSpectator {
                    AnyView(Button { sheet = .empire(.rivals) } label: {
                        StandingsCard(e: e, compact: true).frame(maxWidth: 380)
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameGlassID("standings", in: glassNS)
                    .frame(maxWidth: .infinity, alignment: .leading))
                }
                Spacer(minLength: 0)
                if let rid = game.selectedRoute, let r = e.state.routes.first(where: { $0.id == rid }) {
                    AnyView(RoutePanel(game: game, engine: e, route: r, open: { sheet = $0 })
                        .gameGlassID("panel", in: glassNS))
                        .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
                } else if let sel = game.selectedCountry, let d = e.world.country(sel) {
                    AnyView(CountryPanel(game: game, engine: e, country: d, open: { sheet = $0 })
                        .gameGlassID("panel", in: glassNS))
                        .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
                }
                AnyView(bottomBar(e))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: game.selectedCountry)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: game.selectedRoute)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: game.selectedPlace)
    }

    @ViewBuilder
    private func hudOverlays(_ e: GameEngine) -> some View {
        if let p = e.state.pending, !e.autoHandles("events") {
            Color.black.opacity(0.35).ignoresSafeArea()
            EventCard(pending: p, engine: e, onChoose: { game.resolveEvent($0) }, onConcept: { sheet = .concept($0) })
                .padding(24)
                .frame(maxWidth: 460)
                .transition(AnyTransition(.blurReplace).combined(with: .scale(scale: 0.92)))
        }
        if e.state.outcome.isOver {
            Color.black.opacity(0.45).ignoresSafeArea()
            EndCard(game: game, engine: e)
                .padding(24)
                .frame(maxWidth: 480)
        }
        if let r = game.offlineReport, !e.state.blocked {
            AnyView(VStack {
                OfflineCard(r: r) { game.offlineReport = nil }
                    .padding(.horizontal, 16).padding(.top, 120)
                Spacer()
            }
            .transition(.move(edge: .top).combined(with: .opacity)))
        }
        if let t = game.toast {
            VStack {
                Spacer()
                Text(LD(t)).font(.subheadline.weight(.semibold)).glassText()
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .gameCapsule(tint: GameColor.amber)
                    .padding(.bottom, 120)
            }
            .transition(AnyTransition.move(edge: .bottom).combined(with: AnyTransition(.blurReplace)))
        }
    }

    // MARK: 顶部

    private func topBar(_ e: GameEngine) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                AnyView(statsCapsule(e))
                Spacer(minLength: 4)
                AnyView(timeCapsule(e))
            }
            AnyView(enforcementBar(e))
            AnyView(agentChip(e))
            if e.isAutoManaged { AnyView(AutoManageBanner(game: game, engine: e, open: { sheet = $0 }).gameGlassID("auto", in: glassNS)) }
            if e.ex.wanted { AnyView(wantedBanner(e)) }
            if e.isSpaceGame { AnyView(SpaceBanner(e: e, open: { sheet = .space(.map) }).gameGlassID("space", in: glassNS)) }
            if e.isRiftGame { AnyView(RiftBanner(e: e, open: { sheet = .rift(.worlds) }).gameGlassID("rift", in: glassNS)) }
        }
    }

    /// 全球通缉横幅：贩运违禁品被查后出现
    private func wantedBanner(_ e: GameEngine) -> some View {
        Button { sheet = .empire(.underworld) } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.octagon.fill").font(.caption.weight(.bold)).glassText(GameColor.coral)
                Text(LS("全球红色通缉 · 第 {0} 天", e.wantedDays)).font(.caption.weight(.bold)).glassText(GameColor.coral)
                Spacer(minLength: 4)
                Text(LS("执法每天上涨")).font(.caption2).glassText(.white.opacity(0.75))
                Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: GameColor.coral, interactive: true)
        .gameGlassID("wanted", in: glassNS)
    }

    /// 主角「灯塔」的状态胶囊：追捕等级、身份、包围圈倒计时
    private func agentChip(_ e: GameEngine) -> some View {
        let a = e.agent
        let lv = e.huntLevelDef
        let danger: Color = a.huntLevel >= 3 ? GameColor.coral : a.huntLevel >= 2 ? GameColor.amber : GameColor.mint
        return Button { sheet = .agent } label: {
            HStack(spacing: 8) {
                Image(systemName: e.protagonist.symbol).font(.system(size: 13, weight: .bold)).glassText(GameColor.amber)
                    .frame(width: 26, height: 26)
                    .gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 0) {
                    Text(LD(e.protagonist.codename)).font(.caption.weight(.bold)).glassText()
                    Text(LD(e.identityDef.map { LS("身份：{0}", $0.name) } ?? LS("身份已暴露"))).font(.caption2)
                        .glassText(e.identityDef == nil ? GameColor.coral : .white.opacity(0.7))
                }
                GlassDivider(vertical: true).frame(height: 22)
                Image(systemName: lv.symbol).font(.caption.weight(.bold)).glassText(danger)
                Text(LD(lv.name)).font(.caption.weight(.semibold)).lineLimit(1).glassText(danger)
                Spacer(minLength: 4)
                if let d = e.daysUntilCaptured {
                    Text(LS("包围圈 {0} 天", d)).font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.coral)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .gameCapsule(tint: GameColor.coral)
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: "house.fill").font(.caption2)
                        Text("\(e.state.safehouses.count)").font(.caption.weight(.bold)).monospacedDigit()
                    }
                    .glassText(GameColor.purple)
                }
                Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 5)
            .frame(maxWidth: 520)
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: a.huntLevel >= 2 ? danger : nil, interactive: true)
        .gameGlassID("agent", in: glassNS)
    }

    private func statsCapsule(_ e: GameEngine) -> some View {
        HStack(spacing: 10) {
            stat(LS("资金"), Money.format(e.state.cash), e.state.cash < 0 ? GameColor.coral : GameColor.mint)
            stat(LS("影响力"), "\(Int(e.state.influence))", GameColor.amber)
            stat(LS("分部"), e.state.isEndless ? LS("{0} · 无限", e.countriesAtTarget) : "\(e.countriesAtTarget)/\(e.difficulty.targetCountries)", .white)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .fixedSize()
        .gameCapsule()
        .gameGlassID("stats", in: glassNS)
    }

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LD(label)).font(.caption2).lineLimit(1).glassText(.white.opacity(0.75))
            Text(LD(value)).font(.system(.footnote, design: .rounded).weight(.bold)).monospacedDigit()
                .lineLimit(1).fixedSize().glassText(color)
        }
    }

    /// 紧凑的时间胶囊：天数、暂停/继续、倍速循环、菜单
    private func timeCapsule(_ e: GameEngine) -> some View {
        let paused = game.speed == 0
        return HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                Text(LS("第")).font(.caption2).glassText(.white.opacity(0.7))
                Text(L10n.shared.code == "zh" || L10n.shared.code == "ja" ? LS("{0} 天", e.state.dayInt) : "\(e.state.dayInt)").font(.system(.footnote, design: .rounded).weight(.bold)).monospacedDigit()
                    .lineLimit(1).fixedSize().glassText()
            }
            .padding(.leading, 10).padding(.trailing, 4)
            Button {
                game.speed = paused ? max(1, lastSpeed) : 0
            } label: {
                Image(systemName: paused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.bold))
                    .frame(width: 30, height: 30)
                    .glassText(paused ? GameColor.amber : .white.opacity(0.85))
                    .background { if paused { Circle().fill(GameColor.amber.opacity(0.18)).overlay(Circle().strokeBorder(GameColor.amber.opacity(0.5), lineWidth: 0.7)) } }
                    .contentShape(Circle())
            }
            .buttonStyle(GlassPressStyle())
            Button {
                let all = GameController.speeds
                let next = all[((all.firstIndex(of: lastSpeed) ?? 0) + 1) % all.count]
                lastSpeed = next
                game.speed = next
            } label: {
                Text("×\(Int(max(1, lastSpeed)))").font(.caption.weight(.heavy)).monospacedDigit()
                    .frame(width: 34, height: 30)
                    .glassText(paused ? .white.opacity(0.6) : GameColor.mint)
                    .background { if !paused { Capsule().fill(GameColor.mint.opacity(0.16)).overlay(Capsule().strokeBorder(GameColor.mint.opacity(0.45), lineWidth: 0.7)) } }
                    .contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            Button { showMenu = true } label: {
                Image(systemName: "ellipsis").font(.caption.weight(.bold)).frame(width: 30, height: 30).glassText().contentShape(Circle())
            }
            .buttonStyle(GlassPressStyle())
        }
        .padding(3)
        .fixedSize()
        .gameCapsule(interactive: true)
        .gameGlassID("time", in: glassNS)
        .onChange(of: game.speed) { _, v in if v > 0 { lastSpeed = v } }
    }

    private func enforcementBar(_ e: GameEngine) -> some View {
        let v = e.state.enforcement / 100
        let color = v > 0.7 ? GameColor.coral : v > 0.4 ? GameColor.amber : GameColor.coral.opacity(0.85)
        return HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled").font(.caption).glassText(color)
            Text(LS("全球联合执法")).font(.caption.weight(.semibold)).glassText()
            GlassMeter(value: v, color: color, height: 8)
            Text("\(Int(e.state.enforcement))%").font(.caption.weight(.bold)).monospacedDigit().glassText(color)
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(maxWidth: 520)
        .gameCapsule(tint: v > 0.6 ? GameColor.coral : nil)
        .gameGlassID("enforcement", in: glassNS)
    }

    private func newsTicker(_ n: NewsItem) -> some View {
        Button { sheet = .intel } label: {
            HStack(spacing: 8) {
                GlassDot(color: toneColor(n.tone), size: 8)
                Text(LD(n.text)).font(.caption).lineLimit(1).glassText()
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: 520)
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(interactive: true)
        .gameGlassID("news", in: glassNS)
        .id(n.id)
    }

    // MARK: 底部

    private func bottomBar(_ e: GameEngine) -> some View {
        HStack(spacing: 10) {
            AnyView(navButtons(e))
            AnyView(actionButtons(e))
        }
        .frame(maxWidth: 560)
    }

    private func navButtons(_ e: GameEngine) -> some View {
            HStack(spacing: 2) {
                navButton(LS("航线"), "point.topleft.down.to.point.bottomright.curvepath", badge: e.state.routes.count) { sheet = .routes }
                navButton(LS("升级"), "sparkles", dot: hasAffordableUpgrade(e)) { sheet = .upgrades }
                navButton(LS("世界"), "globe.asia.australia", badge: e.countriesEntered) { sheet = .world }
                navButton(LS("情报"), "dot.radiowaves.left.and.right", dot: !e.state.effects.isEmpty) { sheet = .intel }
                navButton(LS("帝国"), "crown", dot: e.operatives.contains { $0.status == .idle && $0.loyalty < 35 }) { sheet = .empire(.operatives) }
            }
            .padding(4)
            .gameCapsule(interactive: true)
            .gameGlassID("nav", in: glassNS)
    }

    private func actionButtons(_ e: GameEngine) -> some View {
        HStack(spacing: 10) {
            if e.state.isSpectator {
                if e.canMeddleAtAll, let m = e.meddle {
                    Button { sheet = .meddle } label: {
                        VStack(spacing: 1) {
                            Label(LS("干预"), systemImage: "hand.point.up.left.fill").font(.subheadline.weight(.bold))
                            Text(LS("{0} / {1} 点", Int(m.points), Int(m.level.maxPoints))).font(.caption2.weight(.semibold)).monospacedDigit()
                        }
                        .glassText(GameColor.amber)
                        .padding(.horizontal, 14).frame(height: 50)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(tint: GameColor.amber, interactive: true)
                    .gameGlassID("new", in: glassNS)
                } else {
                    Label(LS("旁观"), systemImage: "eye.fill").font(.subheadline.weight(.bold)).glassText(GameColor.amber)
                        .padding(.horizontal, 14).frame(height: 50)
                        .gameCapsule(tint: GameColor.amber)
                        .gameGlassID("new", in: glassNS)
                }
            } else {
                Button { sheet = .newRoute(origin: nil, dest: nil) } label: {
                    // 篇章局底部多一个按钮，地方不够，只显示加号
                    Label(LS("新航线"), systemImage: "plus").labelStyle(CompactLabelStyle(iconOnly: e.isSpaceGame || e.isRiftGame)).font(.subheadline.weight(.bold)).glassText()
                        .padding(.horizontal, 14).frame(height: 50)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: GameColor.mint, interactive: true)
                .gameGlassID("new", in: glassNS)
                Button { sheet = .autoManage } label: {
                    Image(systemName: e.isAutoManaged ? "cpu.fill" : "cpu").font(.subheadline.weight(.bold))
                        .glassText(e.isAutoManaged ? GameColor.mint : .white.opacity(0.85))
                        .frame(width: 50, height: 50).contentShape(Circle())
                }
                .buttonStyle(GlassPressStyle())
                .gameGlass(Circle(), tint: e.isAutoManaged ? GameColor.mint : nil, interactive: true)
                .gameGlassID("autoBtn", in: glassNS)
                if e.isSpaceGame { AnyView(SpaceRocketButton(open: { sheet = .space(.flights) }).gameGlassID("rocket", in: glassNS)) }
                if e.isRiftGame { AnyView(RiftButton(open: { sheet = .rift(.runs) }).gameGlassID("riftBtn", in: glassNS)) }
            }
        }
    }

    private func navButton(_ title: String, _ symbol: String, badge: Int? = nil, dot: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                    .overlay(alignment: .topTrailing) {
                        if dot { GlassDot(color: GameColor.amber, size: 7).offset(x: 6, y: -3) }
                    }
                Text(LD(title)).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .glassText()
            .frame(maxWidth: .infinity, minHeight: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressStyle())
    }

    private func hasAffordableUpgrade(_ e: GameEngine) -> Bool {
        e.cfg.upgrades.contains { e.upgradeStatus($0).available }
    }

    func toneColor(_ t: NewsItem.Tone) -> Color {
        switch t {
        case .good: return GameColor.mint
        case .bad: return GameColor.coral
        case .warn: return GameColor.amber
        case .info: return .white.opacity(0.8)
        }
    }
}

// MARK: - 国家面板

struct CountryPanel: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let country: CountryDef
    let open: (GameSheet) -> Void
    @State private var easing: Agency?
    @State private var picking: String?       // "house" 或设施种类：正在挑城市
    @State private var pickFacility = false
    @State private var confirm: String?        // 1.6：bribe / power / deal

    var body: some View {
        let cs = engine.cstate(country.id) ?? CountryState()
        let isHQ = country.id == engine.state.hq
        let branch = engine.isBranch(country.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LD(country.name)).font(.title3.bold()).glassText()
                    Text("\(country.regionName) · \(isHQ ? LS("总部") : branch ? LS("分部") : cs.penetration > 0 ? LS("已进入") : LS("未进入"))")
                        .font(.caption).glassText(.white.opacity(0.7))
                }
                Spacer()
                HStack(spacing: 6) {
                    if engine.agent.location == country.id { badge("light.beacon.max.fill", GameColor.amber) }
                    if engine.safehouse(in: country.id) != nil { badge("house.fill", GameColor.purple) }
                    if engine.isAlly(country.id) { badge("hand.raised.fill", GameColor.mint) }
                    if engine.isWarZone(country.id) { badge("flame.fill", GameColor.coral) }
                    if engine.hasDeal(country.id) { badge("building.columns.fill", GameColor.sky) }
                }
                GlassIconButton(symbol: "xmark", size: 30) { game.selectedCountry = nil }
            }
            HStack(spacing: 14) {
                meter(LS("渗透"), cs.penetration, "\(Int(cs.penetration * 100))%", GameColor.mint)
                meter(LS("警觉"), cs.alert / 100, "\(Int(cs.alert))", GameColor.alert(cs.alert))
            }
            GlassDivider()
            HStack(spacing: 0) {
                fact(LS("国税"), String(format: "%.1f%%", engine.tariff(from: engine.state.hq, to: country.id)))
                fact(LS("海关"), customsText(country.customs))
                fact(LS("人均 GDP"), "$" + compact(engine.state.econ[engine.idx(country.id) ?? 0].gdpPerCapita))
                fact(LS("港口"), country.port?.name ?? LS("内陆"))
            }
            HStack(spacing: 0) {
                fact(LS("省税"), String(format: "%.1f%%", engine.provinceTax(country.id) * 100))
                fact(LS("市税"), String(format: "%.1f%%", engine.cityTax(country.id) * 100))
                fact(LS("腐败"), "\(engine.corruptionLabel(country.id)) \(Int(engine.corruption(country.id) * 100))")
                fact(LS("口岸"), engine.isFreePort(country.id) ? LS("自由港") : engine.isWarZone(country.id) ? LS("战区") : LS("普通"))
            }
            placesLine
            if let w = engine.war(in: country.id) {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").font(.caption2.weight(.bold)).glassText(GameColor.coral)
                    Text(LS("{0}：货价 ×{1}，海关瘫痪，但货随时会毁于战火", w.title, String(format: "%.1f", engine.exDef.warZone.priceMult))).font(.caption.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8).glassText()
                    Spacer(minLength: 4)
                    Text(LS("{0} 天", max(0, w.endsDay - engine.state.dayInt))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.7))
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .gamePanel(16, tint: GameColor.coral.opacity(0.35))
            }
            let measures = engine.governmentMeasures(country.id)
            if !measures.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(measures) { m in
                        HStack(spacing: 6) {
                            Image(systemName: "building.columns").font(.caption2.weight(.bold)).glassText(GameColor.coral)
                            Text(LD(m.title)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).glassText()
                            Spacer(minLength: 4)
                            Text(LS("还剩 {0} 天", max(0, Int(m.endsDay) - engine.state.dayInt))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.7))
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .gamePanel(16, tint: GameColor.coral.opacity(0.3))
            }
            if cs.oversight != nil { oversightRow }
            underworldRow
            HStack(spacing: 8) {
                Button { open(.newRoute(origin: nil, dest: country.id)) } label: {
                    Label(LS("运货到这里"), systemImage: "arrow.down.forward.circle").font(.subheadline.weight(.semibold)).glassText()
                        .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: GameColor.mint, interactive: true)
                .disabled(isHQ && engine.origins.count == 1)
                if branch {
                    Button { open(.newRoute(origin: country.id, dest: nil)) } label: {
                        Label(LS("从这里出发"), systemImage: "arrow.up.forward.circle").font(.subheadline.weight(.semibold)).glassText()
                            .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(interactive: true)
                }
            }
            agentActions
        }
        .padding(16)
        .frame(maxWidth: 520)
        .gamePanel(26)
        .confirmationDialog(easing.map { LS("{0}{1}：{2}", country.name, $0.name, $0.easeLabel) } ?? "", isPresented: Binding(get: { easing != nil }, set: { if !$0 { easing = nil } }), titleVisibility: .visible) {
            if let a = easing {
                Button(LS("{0}（影响力 {1}{2}）", a.easeLabel, engine.easeCost(country.id, a), a == .tax ? LS("，资金 {0}", Money.format(Double(engine.easeCost(country.id, a)) * 2)) : "")) {
                    let id = country.id
                    game.act { _ = $0.ease(id, a) }
                }
            }
        } message: {
            if let a = easing {
                Text(LS("现在 {0} 级：{1}。降一级，30 天内不能再疏通这个国家。", engine.oversightLevel(country.id, a), a.effectText(engine.oversightLevel(country.id, a))))
            }
        }
    }

    /// 这个国家的主要城市、港口和机场数量
    private var placesLine: some View {
        let pd = PlacesData.shared
        let cities = pd.topCities(country.id).map { LD($0.name) }.joined(separator: LS("、"))
        let ports = pd.count(country.id, .port), airports = pd.count(country.id, .airport)
        return HStack(spacing: 10) {
            if !cities.isEmpty {
                Label(LD(cities), systemImage: "building.2.fill").lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            Label("\(ports)", systemImage: "ferry").monospacedDigit()
            Label("\(airports)", systemImage: "airplane.departure").monospacedDigit()
        }
        .font(.caption2.weight(.semibold))
        .glassText(.white.opacity(0.75))
    }

    /// 当地警察、海关、税务、情报四个部门的监管力度，点一下可以疏通
    private var oversightRow: some View {
        let id = country.id
        return HStack(spacing: 6) {
            ForEach(Agency.allCases) { a in
                let lv = engine.oversightLevel(id, a)
                let c: Color = lv >= 4 ? GameColor.coral : lv >= 2 ? GameColor.amber : lv >= 1 ? GameColor.sky : .white.opacity(0.55)
                Button {
                    if let r = engine.canEase(id, a) { game.showToast(LS("{0} {1} 级：{2}。{3}", a.name, lv, lv > 0 ? a.effectText(lv) : LS("还没盯上你"), lv > 0 ? r : "")) }
                    else { easing = a }
                } label: {
                    VStack(spacing: 3) {
                        HStack(spacing: 3) {
                            Image(systemName: a.symbol).font(.system(size: 10, weight: .bold))
                            Text(LD(a.name)).font(.caption2.weight(.semibold))
                        }
                        .glassText(c)
                        HStack(spacing: 2) {
                            ForEach(0..<5, id: \.self) { k in
                                Capsule().fill(k < lv ? c : Color.white.opacity(0.18)).frame(width: 7, height: 3)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: lv >= 1 ? c.opacity(0.35) : nil, interactive: true)
            }
        }
    }

    /// 1.6：打点海关、地方势力、政府合作
    private var underworldRow: some View {
        let id = country.id
        let x = engine.ex
        let day = engine.state.dayInt
        return HStack(spacing: 6) {
            if let end = x.bribes[id], end > day {
                smallAction(LS("已打点 {0} 天", end - day), "envelope.badge.shield.half.filled", tint: GameColor.amber, reason: LS("海关这边已经打点好了")) {}
            } else {
                smallAction(LS("打点 {0}", Money.format(engine.bribeCost(id))), "envelope.badge.shield.half.filled", tint: GameColor.amber, reason: engine.canBribe(id)) { confirm = "bribe" }
            }
            if let p = x.powers[id], p.endsDay > day {
                smallAction(LS("受保护 {0} 天", p.endsDay - day), "person.3.fill", tint: GameColor.purple, reason: LS("{0}正在照应你", p.name)) {}
            } else {
                smallAction(LS("势力 {0}", Money.format(engine.powerCost(id))), "person.3.fill", tint: GameColor.purple, reason: engine.canHirePower(id)) { confirm = "power" }
            }
            if let d = x.deals[id], d.endsDay > day {
                smallAction(LS("合作中 {0} 天", d.endsDay - day), "building.columns.fill", tint: GameColor.sky, reason: LS("和{0}的合作还在进行", d.name)) {}
            } else {
                smallAction(LS("政府合作"), "building.columns.fill", tint: GameColor.sky, reason: engine.canSignDeal(id)) { confirm = "deal" }
            }
        }
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            switch confirm ?? "" {
            case "bribe": Button(LS("塞 {0}", Money.format(engine.bribeCost(id)))) { game.act { _ = $0.bribe(id) } }
            case "power": Button(LS("付 {0} 保护费", Money.format(engine.powerCost(id)))) { game.act { _ = $0.hirePower(id) } }
            case "deal": Button(LS("签约（{0}，影响力 {1}）", Money.format(engine.exDef.govDeal.cost), Int(engine.exDef.govDeal.influence))) { game.act { _ = $0.signDeal(id) } }
            default: EmptyView()
            }
            Button(LS("取消"), role: .cancel) {}
        } message: {
            switch confirm ?? "" {
            case "bribe": Text(LS("{0} 天内走私被查扣的概率减半。这里{1}，被反腐钓鱼的概率约 {2}%；一旦中招，执法压力和警觉大涨。", engine.exDef.corruption.bribeDays, engine.corruptionLabel(id), Int(engine.stingChance(id) * 100)))
            case "power": Text(LS("{0}接下来 {1} 天照应你：查扣少 {2}%，劫货和战火损失少一半，街头追击更好跑。他们也可能被警方端掉，把你一起抖出来。", engine.powerName(id), engine.exDef.localPower.days, Int(engine.exDef.localPower.seizureCut * 100)))
            case "deal": Text(LS("和{0}合作 {1} 天：合规货物的国税、省税、市税都减半，生意扩张更快。走私比例超过 {2}% 会被翻脸。", engine.dealAgency(id), engine.exDef.govDeal.days, Int(engine.exDef.govDeal.maxSmuggleShare * 100)))
            default: Text("")
            }
        }
    }

    private var confirmTitle: String {
        switch confirm ?? "" {
        case "bribe": return LS("打点{0}海关？", country.name)
        case "power": return LS("请{0}照应？", engine.powerName(country.id))
        case "deal": return LS("和{0}合作？", engine.dealAgency(country.id))
        default: return ""
        }
    }

    /// 灯塔在这个国家能做的事：安全屋（可以挑城市）、设施、转移、暗中资助
    private var agentActions: some View {
        let id = country.id
        let houses = engine.houses(in: id)
        let here = engine.agent.location == id
        return VStack(spacing: 8) {
            if !engine.rivalsIn(id).isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "flag.2.crossed.fill").font(.caption2.weight(.bold)).glassText(GameColor.coral)
                    Text(engine.rivalsIn(id).map { "\(LD($0.short)) \(Int(($0.presence[id] ?? 0) * 100))%" }.joined(separator: " · "))
                        .font(.caption2.weight(.semibold)).lineLimit(1).glassText(.white.opacity(0.8))
                    Spacer(minLength: 0)
                    Button { open(.empire(.rivals)) } label: {
                        Text(LS("商战")).font(.caption2.weight(.bold)).glassText(GameColor.coral).padding(.horizontal, 8).padding(.vertical, 3).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle()).gameCapsule(tint: GameColor.coral, interactive: true)
                }
            }
            HStack(spacing: 8) {
                smallAction(LS("建安全屋 {0}起", Money.format(minHouseCost)), "house.badge.plus", tint: GameColor.purple,
                            reason: engine.canBuildSafehouse(id)) { picking = "house" }
                if !houses.isEmpty {
                    smallAction(here ? LS("灯塔在这里") : LS("转移到这里"), "figure.walk.motion", tint: GameColor.purple,
                                reason: here ? LS("灯塔已经在这里") : engine.canMove(to: id)) {
                        game.act { _ = $0.moveAgent(to: id) }
                    }
                }
            }
            HStack(spacing: 8) {
                smallAction(LS("城市设施"), "building.2.crop.circle", tint: GameColor.amber,
                            reason: nil) { pickFacility = true }
                smallAction(LS("暗中资助 {0}", Money.format(engine.heroCost)), "heart.circle", tint: GameColor.mint,
                            reason: engine.canHelp(id)) {
                    game.act { _ = $0.help(id) }
                }
            }
        }
        .confirmationDialog(LS("建在哪座城市？"), isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }), titleVisibility: .visible) {
            if let kind = picking {
                ForEach(engine.safehouseCities(id), id: \.name) { c in
                    if kind == "house" {
                        let n = engine.houses(inCity: c.name, country: id).count
                        Button("\(LD(c.name))\(c.capital ? LS("（首都）") : "") · \(Money.format(engine.safehouseCost(city: c.name, country: id)))\(LD(cityNote(c.name)))\(n > 0 ? LS(" · 已有 {0} 间", n) : "")") {
                            if let r = engine.canBuildSafehouse(id, city: c.name) { game.showToast(r) }
                            else { game.act { _ = $0.buildSafehouse(id, city: c.name) } }
                        }
                    } else {
                        Button("\(LD(c.name))\(c.capital ? LS("（首都）") : "") · \(Money.format(engine.facilityCost(kind, city: c.name, country: id)))\(LD(cityNote(c.name)))") {
                            if let r = engine.canBuildFacility(kind, country: id, city: c.name) { game.showToast(r) }
                            else { game.act { _ = $0.buildFacility(kind, country: id, city: c.name) } }
                        }
                    }
                }
                Button(LS("取消"), role: .cancel) {}
            }
        } message: {
            if picking == "house" { Text(LS("价格跟着城市房价走。同一座城的安全屋越多，包围圈越难合拢；同国内搬家又快又便宜。点地图上的城市还能看到更多城市。")) }
            else if let k = picking, let f = engine.cfg.business.facility(k) { Text(LS("{0}的价格跟着城市房价走，每天维护 {1}。{2}", f.name, Money.format(f.upkeep), f.text)) }
        }
        .confirmationDialog(LS("开哪种设施？"), isPresented: $pickFacility, titleVisibility: .visible) {
            ForEach(engine.cfg.business.facilities) { f in
                Button(LS("{0} · {1}起{2}", f.name, Money.format(minFacilityCost(f.id)), f.needsPort == true && country.port == nil ? LS("（需要港口）") : "")) {
                    DispatchQueue.main.async { picking = f.id }
                }
            }
            Button(LS("取消"), role: .cancel) {}
        } message: {
            Text(LD(engine.facilities(in: id).isEmpty ? LS("这个国家还没有设施。每座城市每种设施只能开一处。")
                 : LS("已有：") + engine.facilities(in: id).map { "\(LD($0.city))\(LD(engine.cfg.business.facility($0.kind)?.name ?? ""))" }.joined(separator: LS("、"))))
        }
    }

    /// 这个国家里最便宜的那座城市的价格
    private var minHouseCost: Double {
        let costs: [Double] = engine.safehouseCities(country.id).map { engine.safehouseCost(city: $0.name, country: country.id) }
        return costs.min() ?? engine.safehouseCost
    }

    private func minFacilityCost(_ kind: String) -> Double {
        let costs: [Double] = engine.safehouseCities(country.id).map { engine.facilityCost(kind, city: $0.name, country: country.id) }
        return costs.min() ?? engine.facilityCost(kind)
    }

    /// 城市挑选列表里的一句话：特色、港口、房价
    private func cityNote(_ name: String) -> String {
        guard let p = engine.city(name, in: country.id) else { return "" }
        var parts: [String] = []
        if let t = p.tags.first.flatMap({ engine.citiesDef?.tag($0) }) { parts.append(t.name) }
        if p.port { parts.append(LS("港口")) }
        parts.append(LS("房价{0}", p.rentName))
        return " · " + parts.joined(separator: LS("，"))
    }

    private func smallAction(_ title: String, _ symbol: String, tint: Color, reason: String?, action: @escaping () -> Void) -> some View {
        Button {
            if let reason { game.showToast(reason) } else { action() }
        } label: {
            Label(LD(title), systemImage: symbol).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                .glassText(reason == nil ? .white : .white.opacity(0.5))
                .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: reason == nil ? tint : nil, interactive: true)
    }

    private func badge(_ symbol: String, _ c: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .bold)).glassText(c)
            .frame(width: 26, height: 26)
            .gameGlass(Circle(), tint: c)
    }

    private func meter(_ label: String, _ v: Double, _ text: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(LD(label)).font(.caption).glassText(.white.opacity(0.75)); Spacer(); Text(LD(text)).font(.caption.bold()).monospacedDigit().glassText(c) }
            GlassMeter(value: v, color: c, height: 7)
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LD(label)).font(.caption2).glassText(.white.opacity(0.65))
            Text(LD(value)).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).glassText()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func customsText(_ c: Double) -> String { c >= 0.75 ? LS("严格") : c >= 0.5 ? LS("一般") : LS("宽松") }
}

func compact(_ v: Double) -> String {
    if v >= 1_000_000 { return String(format: "%.1fM", v / 1_000_000) }
    if v >= 1000 { return String(format: "%.1fk", v / 1000) }
    return String(format: "%.0f", v)
}

// MARK: - 事件卡

struct EventCard: View {
    let pending: PendingEvent
    let engine: GameEngine
    let onChoose: (Int?) -> Void
    let onConcept: (String) -> Void

    private var isGov: Bool { pending.government == true }
    private var accent: Color { isGov ? GameColor.coral : GameColor.amber }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: pending.symbol ?? icon).font(.title2).glassText(accent)
                    .frame(width: 46, height: 46)
                    .gameGlass(Circle(), tint: accent)
                VStack(alignment: .leading, spacing: 3) {
                    if isGov {
                        Label(LS("当地政府"), systemImage: "building.columns").font(.caption2.weight(.bold))
                            .glassText(GameColor.coral)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .gameCapsule(tint: GameColor.coral)
                    }
                    Text(LD(pending.title)).font(.title3.bold()).glassText()
                }
            }
            Text(LD(pending.text)).font(.subheadline).lineSpacing(3).glassText(.white.opacity(0.9))
            if let cid = pending.concept, let c = Concept.with(id: cid) {
                Button { onConcept(cid) } label: {
                    HStack(spacing: 8) {
                        Text(LD(c.emoji))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(LS("经济学小卡")).font(.caption2).glassText(.white.opacity(0.7))
                            Text(LD(c.term)).font(.footnote.weight(.semibold)).glassText()
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: .cyan, interactive: true)
            }
            if isGov {
                Text(LS("灯塔的应对")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            }
            ScrollView {
                GlassGroup(spacing: 8) {
                    VStack(spacing: 8) {
                        if pending.choices.isEmpty {
                            simpleButton(LS("知道了")) { onChoose(nil) }
                        } else {
                            let firstOK = pending.choices.indices.first { engine.choiceBlockReason(pending.choices[$0], in: pending) == nil }
                            ForEach(Array(pending.choices.enumerated()), id: \.offset) { i, c in
                                choiceButton(c, blocked: engine.choiceBlockReason(c, in: pending), prominent: i == firstOK) { onChoose(i) }
                            }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 420)
        }
        .padding(20)
        .gamePanel(30, tint: isGov ? GameColor.coral.opacity(0.35) : nil)
        .auroraEdge(30, trigger: pending.eventID.hashValue)
    }

    private func simpleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LD(title)).font(.subheadline.weight(.semibold)).glassText()
                .frame(maxWidth: .infinity).padding(.vertical, 12).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: GameColor.mint, interactive: true)
    }

    private func choiceButton(_ c: ChoiceDef, blocked: String?, prominent: Bool, action: @escaping () -> Void) -> some View {
        let simple = c.hint == nil && blocked == nil && c.symbol == nil
        return Button(action: action) {
            HStack(spacing: 10) {
                if let sym = c.symbol {
                    Image(systemName: blocked == nil ? sym : "lock.fill").font(.subheadline.weight(.semibold))
                        .glassText(blocked == nil ? (prominent ? GameColor.mint : .white) : .white.opacity(0.45))
                        .frame(width: 22)
                }
                VStack(alignment: simple ? .center : .leading, spacing: 2) {
                    Text(LD(c.label)).font(.subheadline.weight(.semibold))
                        .glassText(blocked == nil ? .white : .white.opacity(0.5))
                    if let blocked {
                        Text(LD(blocked)).font(.caption2.weight(.semibold)).glassText(GameColor.coral.opacity(0.9))
                    } else if let h = c.hint {
                        Text(LD(h)).font(.caption2).glassText(.white.opacity(0.7))
                    }
                }
                .frame(maxWidth: .infinity, alignment: simple ? .center : .leading)
            }
            .padding(.horizontal, simple ? 0 : 14).padding(.vertical, simple ? 12 : 9)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(GlassPressStyle())
        .disabled(blocked != nil)
        .gameGlass(RoundedRectangle(cornerRadius: 18, style: .continuous),
                   tint: blocked != nil ? nil : (prominent ? GameColor.mint : nil), interactive: blocked == nil)
        .accessibilityHint(blocked ?? c.hint ?? "")
    }

    private var icon: String {
        switch pending.concept {
        case "chokepoint": return "ferry"
        case "fx": return "dollarsign.arrow.circlepath"
        case "tariff": return "building.columns"
        case "multiplier": return "chart.line.downtrend.xyaxis"
        case "comparative": return "hand.raised.fingers.spread"
        case "sanctions": return "shield.lefthalf.filled"
        case "institutions": return "envelope.badge"
        default: return "exclamationmark.bubble"
        }
    }
}

// MARK: - 结算

struct EndCard: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    @State private var showBoard = false
    @State private var showMedals = false

    var body: some View {
        let s = engine.state
        let medals = s.ex.earned.compactMap { engine.exDef.achievement($0) }
        let won = s.outcome == .won
        VStack(spacing: 16) {
            Image(systemName: won ? "crown.fill" : "xmark.octagon.fill")
                .font(.system(size: 34)).glassText(won ? GameColor.amber : GameColor.coral)
                .frame(width: 70, height: 70)
                .gameGlass(Circle(), tint: won ? GameColor.amber : GameColor.coral)
            Text(LD(s.isEndless && !won ? LS("灯塔撑了 {0} 天", s.endDay ?? s.dayInt) : s.outcome.title)).font(.title2.bold()).glassText()
            if won {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < s.stars ? "star.fill" : "star").font(.title2)
                            .glassText(i < s.stars ? GameColor.amber : .white.opacity(0.4))
                    }
                }
            }
            Text(LD(reason)).font(.subheadline).multilineTextAlignment(.center).glassText(.white.opacity(0.85))
            GlassDivider()
            Grid(horizontalSpacing: 18, verticalSpacing: 8) {
                GridRow { stat(LS("天数"), "\(s.endDay ?? s.dayInt)"); stat(LS("身家"), Money.format(engine.netWorth)) }
                GridRow { stat(LS("进入国家"), "\(engine.countriesEntered)"); stat(LS("分部"), "\(engine.countriesAtTarget)") }
                GridRow { stat(LS("被查扣"), LS("{0} 次", s.totalSeizures)); stat(LS("执法最高"), "\(Int(s.maxEnforcement))%") }
            }
            Text(LS("得分 {0}", engine.score)).font(.system(.title3, design: .rounded).weight(.heavy)).monospacedDigit().glassText(GameColor.mint)
                .padding(.horizontal, 18).padding(.vertical, 8).gameCapsule(tint: GameColor.mint)
            if let w = s.weekly { Text(LS("每周挑战 {0}", w)).font(.caption).glassText(.white.opacity(0.7)) }
            if s.isSpectator { StandingsCard(e: engine) }
            if let a = s.autoManage, a.days > 0, !s.isSpectator {
                Label(LS("AI 代管了 {0} 天，那些天达成的成就不算", a.days), systemImage: "cpu").font(.caption).glassText(GameColor.mint)
            }
            if s.cheated == true {
                Label(LS("这局开过作弊，不进排行榜，也不拿勋章"), systemImage: "wand.and.stars").font(.caption).glassText(GameColor.amber)
            }
            if !medals.isEmpty {
                VStack(spacing: 6) {
                    Text(LS("这局拿到 {0} 枚勋章", medals.count)).font(.caption.weight(.semibold)).glassText(GameColor.amber)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(medals) { a in GlassMedal(a: a, earned: true, size: 36) }
                        }
                        .padding(2)
                    }
                }
            }
            GlassGroup(spacing: 8) {
                VStack(spacing: 8) {
                    if won && !s.isEndless {
                        endButton(LS("接着玩下去（无限模式）"), tint: GameColor.purple) { game.continueAfterWin() }
                    }
                    HStack(spacing: 8) {
                        endButton(LS("排行榜"), tint: nil) { showBoard = true }
                        endButton(LS("勋章墙"), tint: GameColor.amber) { showMedals = true }
                        endButton(LS("回到主菜单"), tint: GameColor.mint) { game.quitToMenu() }
                    }
                }
            }
        }
        .padding(22)
        .gamePanel(32)
        .auroraEdge(32)
        .sheet(isPresented: $showBoard) { LeaderboardView(game: game) }
        .sheet(isPresented: $showMedals) { AchievementsSheet() }
    }

    private var reason: String {
        let prefix = engine.state.isEndless ? LS("{0}。", engine.state.outcome.title) : ""
        return prefix + baseReason
    }

    private var baseReason: String {
        switch engine.state.outcome {
        case .won: return LS("身家和分部数都达到了目标。")
        case .lostEnforcement: return LS("太多国家盯上了你的走私网络，联合执法把它连根拔起。")
        case .lostBankrupt: return LS("资金连续 30 天是负数，供应商不再给你发货。")
        case .lostHQ: return LS("总部所在国的警觉到顶，公司被查封了。")
        case .lostCaptured: return engine.ex.wanted ? LS("全球通缉之下，灯塔没能再一次消失。") : LS("灯塔在街头追击里被捕了。")
        case .rivalWon: return LS("{0}抢先拿下了足够多的市场，成了地下贸易的新霸主。", engine.state.winnerName ?? LS("对手集团"))
        case .playing: return ""
        }
    }

    private func stat(_ l: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(LD(l)).font(.caption2).glassText(.white.opacity(0.65))
            Text(LD(v)).font(.subheadline.weight(.bold)).monospacedDigit().glassText()
        }
        .frame(maxWidth: .infinity)
    }

    private func endButton(_ t: String, tint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LD(t)).font(.subheadline.weight(.semibold)).glassText().frame(maxWidth: .infinity).padding(.vertical, 12).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: tint, interactive: true)
    }
}
