import SwiftUI

// MARK: - 游戏主界面：地球 + 玻璃 HUD

enum GameSheet: Identifiable, Equatable {
    case routes, upgrades, world, intel, agent, newRoute(origin: String?, dest: String?), concept(String), howTo, cheats, empire(EmpireTab)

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

    var body: some View {
        ZStack {
            StarfieldBackground()
            GameMapView(controller: game)
                .ignoresSafeArea()
            if let e = game.engine {
                hud(e)
            }
            // 街头追击：全屏街景（旁观模式里由 AI 自己选路）
            if let e = game.engine, let ch = e.state.chase, !game.isSpectating {
                ChaseView(game: game, chase: ch, engine: e)
                    .id(ch.startedDay * 1000 + (e.state.agent.chases ?? 0))
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(5)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: game.engine?.state.chase == nil)
        .sheet(item: $sheet) { s in
            GameSheetHost(game: game, sheet: s, open: { sheet = $0 })
                .environmentObject(store)
                .environment(\.inDarkCurrent, true)
        }
        .onChange(of: sheet) { _, s in game.modalPause = s != nil || showMenu }
        // 打开游戏菜单时也暂停时间
        .onChange(of: showMenu) { _, m in game.modalPause = m || sheet != nil }
        .confirmationDialog("游戏菜单", isPresented: $showMenu, titleVisibility: .visible) {
            Button("保存并回到主菜单") { game.quitToMenu() }
            Button("怎么玩") { sheet = .howTo }
            Button(mapMode == "apple" ? "地图：切换到离线地球" : "地图：切换到苹果 3D 卫星图") {
                mapMode = mapMode == "apple" ? "globe" : "apple"
            }
            Button("\(energy.label)（点一下切换）") {
                energy.cycle()
                game.showToast("画面：\(energy.chosen.name)。\(Self.energyHint(energy.chosen))")
            }
            Button("作弊") { sheet = .cheats }
            Button("继续", role: .cancel) {}
        }
        .onAppear {
            OrientationLock.set(true)
            if let r = game.requestedSheet { game.requestedSheet = nil; sheet = r; return }
            if let e = game.engine, !e.state.seenTutorial {
                game.mutate { $0.state.seenTutorial = true }
                sheet = .howTo
            }
        }
        .onDisappear { OrientationLock.set(false) }
    }

    static func energyHint(_ m: EnergyMode) -> String {
        switch m {
        case .smooth: return "动画最顺，手机会热一些"
        case .balanced: return "顺滑和发热之间折中"
        case .saver: return "最凉最省电，地图平面、标记少一些"
        }
    }

    @ViewBuilder
    private func hud(_ e: GameEngine) -> some View {
        GlassGroup(spacing: 14) {
            VStack(spacing: 10) {
                topBar(e)
                if let n = e.state.news.last {
                    newsTicker(n)
                }
                if e.state.isSpectator {
                    Button { sheet = .empire(.rivals) } label: {
                        StandingsCard(e: e, compact: true).frame(maxWidth: 380)
                    }
                    .buttonStyle(.plain)
                    .gameGlassID("standings", in: glassNS)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
                if let sel = game.selectedCountry, let d = e.world.country(sel) {
                    CountryPanel(game: game, engine: e, country: d, open: { sheet = $0 })
                        .gameGlassID("panel", in: glassNS)
                        .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
                }
                bottomBar(e)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: game.selectedCountry)

        if let p = e.state.pending {
            Color.black.opacity(0.35).ignoresSafeArea()
            EventCard(pending: p, engine: e, onChoose: { game.resolveEvent($0) }, onConcept: { sheet = .concept($0) })
                .padding(24)
                .frame(maxWidth: 460)
                .transition(.scale.combined(with: .opacity))
        }
        if e.state.outcome.isOver {
            Color.black.opacity(0.45).ignoresSafeArea()
            EndCard(game: game, engine: e)
                .padding(24)
                .frame(maxWidth: 480)
        }
        if let t = game.toast {
            VStack {
                Spacer()
                Text(t).font(.subheadline.weight(.semibold)).glassText()
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .gameCapsule(tint: GameColor.amber)
                    .padding(.bottom, 120)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: 顶部

    private func topBar(_ e: GameEngine) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                statsCapsule(e)
                Spacer(minLength: 4)
                timeCapsule(e)
            }
            enforcementBar(e)
            agentChip(e)
        }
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
                    Text(e.protagonist.codename).font(.caption.weight(.bold)).glassText()
                    Text(e.identityDef.map { "身份：\($0.name)" } ?? "身份已暴露").font(.caption2)
                        .glassText(e.identityDef == nil ? GameColor.coral : .white.opacity(0.7))
                }
                GlassDivider(vertical: true).frame(height: 22)
                Image(systemName: lv.symbol).font(.caption.weight(.bold)).glassText(danger)
                Text(lv.name).font(.caption.weight(.semibold)).lineLimit(1).glassText(danger)
                Spacer(minLength: 4)
                if let d = e.daysUntilCaptured {
                    Text("包围圈 \(d) 天").font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.coral)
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
        .buttonStyle(.plain)
        .gameCapsule(tint: a.huntLevel >= 2 ? danger : nil, interactive: true)
        .gameGlassID("agent", in: glassNS)
    }

    private func statsCapsule(_ e: GameEngine) -> some View {
        HStack(spacing: 10) {
            stat("资金", Money.format(e.state.cash), e.state.cash < 0 ? GameColor.coral : GameColor.mint)
            stat("影响力", "\(Int(e.state.influence))", GameColor.amber)
            stat("分部", e.state.isEndless ? "\(e.countriesAtTarget) · 无限" : "\(e.countriesAtTarget)/\(e.difficulty.targetCountries)", .white)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .fixedSize()
        .gameCapsule()
        .gameGlassID("stats", in: glassNS)
    }

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption2).lineLimit(1).glassText(.white.opacity(0.75))
            Text(value).font(.system(.footnote, design: .rounded).weight(.bold)).monospacedDigit()
                .lineLimit(1).fixedSize().glassText(color)
        }
    }

    /// 紧凑的时间胶囊：天数、暂停/继续、倍速循环、菜单
    private func timeCapsule(_ e: GameEngine) -> some View {
        let paused = game.speed == 0
        return HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                Text("第").font(.caption2).glassText(.white.opacity(0.7))
                Text("\(e.state.dayInt) 天").font(.system(.footnote, design: .rounded).weight(.bold)).monospacedDigit()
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
            .buttonStyle(.plain)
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
            .buttonStyle(.plain)
            Button { showMenu = true } label: {
                Image(systemName: "ellipsis").font(.caption.weight(.bold)).frame(width: 30, height: 30).glassText().contentShape(Circle())
            }
            .buttonStyle(.plain)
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
            Text("全球联合执法").font(.caption.weight(.semibold)).glassText()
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
                Text(n.text).font(.caption).lineLimit(1).glassText()
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: 520)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .gameCapsule(interactive: true)
        .gameGlassID("news", in: glassNS)
        .id(n.id)
    }

    // MARK: 底部

    private func bottomBar(_ e: GameEngine) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                navButton("航线", "point.topleft.down.to.point.bottomright.curvepath", badge: e.state.routes.count) { sheet = .routes }
                navButton("升级", "sparkles", dot: hasAffordableUpgrade(e)) { sheet = .upgrades }
                navButton("世界", "globe.asia.australia", badge: e.countriesEntered) { sheet = .world }
                navButton("情报", "dot.radiowaves.left.and.right", dot: !e.state.effects.isEmpty) { sheet = .intel }
                navButton("帝国", "crown", dot: e.operatives.contains { $0.status == .idle && $0.loyalty < 35 }) { sheet = .empire(.operatives) }
            }
            .padding(4)
            .gameCapsule(interactive: true)
            .gameGlassID("nav", in: glassNS)

            if e.state.isSpectator {
                Label("旁观", systemImage: "eye.fill").font(.subheadline.weight(.bold)).glassText(GameColor.amber)
                    .padding(.horizontal, 14).frame(height: 50)
                    .gameCapsule(tint: GameColor.amber)
                    .gameGlassID("new", in: glassNS)
            } else {
                Button { sheet = .newRoute(origin: nil, dest: nil) } label: {
                    Label("新航线", systemImage: "plus").font(.subheadline.weight(.bold)).glassText()
                        .padding(.horizontal, 14).frame(height: 50)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .gameCapsule(tint: GameColor.mint, interactive: true)
                .gameGlassID("new", in: glassNS)
            }
        }
        .frame(maxWidth: 560)
    }

    private func navButton(_ title: String, _ symbol: String, badge: Int? = nil, dot: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                    .overlay(alignment: .topTrailing) {
                        if dot { GlassDot(color: GameColor.amber, size: 7).offset(x: 6, y: -3) }
                    }
                Text(title).font(.caption2.weight(.medium))
            }
            .glassText()
            .frame(maxWidth: .infinity, minHeight: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    var body: some View {
        let cs = engine.cstate(country.id) ?? CountryState()
        let isHQ = country.id == engine.state.hq
        let branch = engine.isBranch(country.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(country.name).font(.title3.bold()).glassText()
                    Text("\(country.regionName) · \(isHQ ? "总部" : branch ? "分部" : cs.penetration > 0 ? "已进入" : "未进入")")
                        .font(.caption).glassText(.white.opacity(0.7))
                }
                Spacer()
                HStack(spacing: 6) {
                    if engine.agent.location == country.id { badge("light.beacon.max.fill", GameColor.amber) }
                    if engine.safehouse(in: country.id) != nil { badge("house.fill", GameColor.purple) }
                    if engine.isAlly(country.id) { badge("hand.raised.fill", GameColor.mint) }
                }
                GlassIconButton(symbol: "xmark", size: 30) { game.selectedCountry = nil }
            }
            HStack(spacing: 14) {
                meter("渗透", cs.penetration, "\(Int(cs.penetration * 100))%", GameColor.mint)
                meter("警觉", cs.alert / 100, "\(Int(cs.alert))", GameColor.alert(cs.alert))
            }
            GlassDivider()
            HStack(spacing: 0) {
                fact("关税", String(format: "%.1f%%", engine.tariff(from: engine.state.hq, to: country.id)))
                fact("海关", customsText(country.customs))
                fact("人均 GDP", "$" + compact(engine.state.econ[engine.idx(country.id) ?? 0].gdpPerCapita))
                fact("港口", country.port?.name ?? "内陆")
            }
            placesLine
            let measures = engine.governmentMeasures(country.id)
            if !measures.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(measures) { m in
                        HStack(spacing: 6) {
                            Image(systemName: "building.columns").font(.caption2.weight(.bold)).glassText(GameColor.coral)
                            Text(m.title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).glassText()
                            Spacer(minLength: 4)
                            Text("还剩 \(max(0, Int(m.endsDay) - engine.state.dayInt)) 天").font(.caption2).monospacedDigit().glassText(.white.opacity(0.7))
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .gamePanel(16, tint: GameColor.coral.opacity(0.3))
            }
            if cs.oversight != nil { oversightRow }
            HStack(spacing: 8) {
                Button { open(.newRoute(origin: nil, dest: country.id)) } label: {
                    Label("运货到这里", systemImage: "arrow.down.forward.circle").font(.subheadline.weight(.semibold)).glassText()
                        .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .gameCapsule(tint: GameColor.mint, interactive: true)
                .disabled(isHQ && engine.origins.count == 1)
                if branch {
                    Button { open(.newRoute(origin: country.id, dest: nil)) } label: {
                        Label("从这里出发", systemImage: "arrow.up.forward.circle").font(.subheadline.weight(.semibold)).glassText()
                            .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .gameCapsule(interactive: true)
                }
            }
            agentActions
        }
        .padding(16)
        .frame(maxWidth: 520)
        .gamePanel(26)
        .confirmationDialog(easing.map { "\(country.name)\($0.name)：\($0.easeLabel)" } ?? "", isPresented: Binding(get: { easing != nil }, set: { if !$0 { easing = nil } }), titleVisibility: .visible) {
            if let a = easing {
                Button("\(a.easeLabel)（影响力 \(engine.easeCost(country.id, a))\(a == .tax ? "，资金 \(Money.format(Double(engine.easeCost(country.id, a)) * 2))" : "")）") {
                    let id = country.id
                    game.mutate { _ = $0.ease(id, a) }
                }
            }
        } message: {
            if let a = easing {
                Text("现在 \(engine.oversightLevel(country.id, a)) 级：\(a.effectText(engine.oversightLevel(country.id, a)))。降一级，30 天内不能再疏通这个国家。")
            }
        }
    }

    /// 这个国家的主要城市、港口和机场数量
    private var placesLine: some View {
        let pd = PlacesData.shared
        let cities = pd.topCities(country.id).map(\.name).joined(separator: "、")
        let ports = pd.count(country.id, .port), airports = pd.count(country.id, .airport)
        return HStack(spacing: 10) {
            if !cities.isEmpty {
                Label(cities, systemImage: "building.2.fill").lineLimit(1).minimumScaleFactor(0.75)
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
                    if let r = engine.canEase(id, a) { game.showToast("\(a.name) \(lv) 级：\(lv > 0 ? a.effectText(lv) : "还没盯上你")。\(lv > 0 ? r : "")") }
                    else { easing = a }
                } label: {
                    VStack(spacing: 3) {
                        HStack(spacing: 3) {
                            Image(systemName: a.symbol).font(.system(size: 10, weight: .bold))
                            Text(a.name).font(.caption2.weight(.semibold))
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
                .buttonStyle(.plain)
                .gameCapsule(tint: lv >= 1 ? c.opacity(0.35) : nil, interactive: true)
            }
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
                    Text(engine.rivalsIn(id).map { "\($0.short) \(Int(($0.presence[id] ?? 0) * 100))%" }.joined(separator: " · "))
                        .font(.caption2.weight(.semibold)).lineLimit(1).glassText(.white.opacity(0.8))
                    Spacer(minLength: 0)
                    Button { open(.empire(.rivals)) } label: {
                        Text("商战").font(.caption2.weight(.bold)).glassText(GameColor.coral).padding(.horizontal, 8).padding(.vertical, 3).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).gameCapsule(tint: GameColor.coral, interactive: true)
                }
            }
            HStack(spacing: 8) {
                smallAction("建安全屋 \(Money.format(engine.safehouseCost))", "house.badge.plus", tint: GameColor.purple,
                            reason: engine.canBuildSafehouse(id)) { picking = "house" }
                if !houses.isEmpty {
                    smallAction(here ? "灯塔在这里" : "转移到这里", "figure.walk.motion", tint: GameColor.purple,
                                reason: here ? "灯塔已经在这里" : engine.canMove(to: id)) {
                        game.mutate { _ = $0.moveAgent(to: id) }
                    }
                }
            }
            HStack(spacing: 8) {
                smallAction("城市设施", "building.2.crop.circle", tint: GameColor.amber,
                            reason: engine.state.isSpectator ? "旁观模式" : nil) { pickFacility = true }
                smallAction("暗中资助 \(Money.format(engine.heroCost))", "heart.circle", tint: GameColor.mint,
                            reason: engine.canHelp(id)) {
                    game.mutate { _ = $0.help(id) }
                }
            }
        }
        .confirmationDialog("建在哪座城市？", isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }), titleVisibility: .visible) {
            if let kind = picking {
                ForEach(engine.safehouseCities(id), id: \.name) { c in
                    if kind == "house" {
                        let n = engine.houses(inCity: c.name, country: id).count
                        Button("\(c.name)\(c.capital ? "（首都）" : "")\(n > 0 ? " · 已有 \(n) 间" : "")") {
                            if let r = engine.canBuildSafehouse(id, city: c.name) { game.showToast(r) }
                            else { game.mutate { _ = $0.buildSafehouse(id, city: c.name) } }
                        }
                    } else {
                        Button("\(c.name)\(c.capital ? "（首都）" : "")") {
                            if let r = engine.canBuildFacility(kind, country: id, city: c.name) { game.showToast(r) }
                            else { game.mutate { _ = $0.buildFacility(kind, country: id, city: c.name) } }
                        }
                    }
                }
                Button("取消", role: .cancel) {}
            }
        } message: {
            if picking == "house" { Text("同一座城的安全屋越多，包围圈越难合拢；同国内搬家又快又便宜。") }
            else if let k = picking, let f = engine.cfg.business.facility(k) { Text("\(f.name) \(Money.format(engine.facilityCost(k)))，每天维护 \(Money.format(f.upkeep))。\(f.text)") }
        }
        .confirmationDialog("开哪种设施？", isPresented: $pickFacility, titleVisibility: .visible) {
            ForEach(engine.cfg.business.facilities) { f in
                Button("\(f.name) · \(Money.format(engine.facilityCost(f.id)))\(f.needsPort == true && country.port == nil ? "（需要港口）" : "")") {
                    DispatchQueue.main.async { picking = f.id }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(engine.facilities(in: id).isEmpty ? "这个国家还没有设施。每座城市每种设施只能开一处。"
                 : "已有：" + engine.facilities(in: id).map { "\($0.city)\(engine.cfg.business.facility($0.kind)?.name ?? "")" }.joined(separator: "、"))
        }
    }

    private func smallAction(_ title: String, _ symbol: String, tint: Color, reason: String?, action: @escaping () -> Void) -> some View {
        Button {
            if let reason { game.showToast(reason) } else { action() }
        } label: {
            Label(title, systemImage: symbol).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                .glassText(reason == nil ? .white : .white.opacity(0.5))
                .frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .gameCapsule(tint: reason == nil ? tint : nil, interactive: true)
    }

    private func badge(_ symbol: String, _ c: Color) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .bold)).glassText(c)
            .frame(width: 26, height: 26)
            .gameGlass(Circle(), tint: c)
    }

    private func meter(_ label: String, _ v: Double, _ text: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(label).font(.caption).glassText(.white.opacity(0.75)); Spacer(); Text(text).font(.caption.bold()).monospacedDigit().glassText(c) }
            GlassMeter(value: v, color: c, height: 7)
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).glassText(.white.opacity(0.65))
            Text(value).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).glassText()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func customsText(_ c: Double) -> String { c >= 0.75 ? "严格" : c >= 0.5 ? "一般" : "宽松" }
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
                        Label("当地政府", systemImage: "building.columns").font(.caption2.weight(.bold))
                            .glassText(GameColor.coral)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .gameCapsule(tint: GameColor.coral)
                    }
                    Text(pending.title).font(.title3.bold()).glassText()
                }
            }
            Text(pending.text).font(.subheadline).lineSpacing(3).glassText(.white.opacity(0.9))
            if let cid = pending.concept, let c = Concept.with(id: cid) {
                Button { onConcept(cid) } label: {
                    HStack(spacing: 8) {
                        Text(c.emoji)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("经济学小卡").font(.caption2).glassText(.white.opacity(0.7))
                            Text(c.term).font(.footnote.weight(.semibold)).glassText()
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).glassText(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .gameCapsule(tint: .cyan, interactive: true)
            }
            if isGov {
                Text("灯塔的应对").font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
            }
            ScrollView {
                GlassGroup(spacing: 8) {
                    VStack(spacing: 8) {
                        if pending.choices.isEmpty {
                            simpleButton("知道了") { onChoose(nil) }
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
    }

    private func simpleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold)).glassText()
                .frame(maxWidth: .infinity).padding(.vertical, 12).contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
                    Text(c.label).font(.subheadline.weight(.semibold))
                        .glassText(blocked == nil ? .white : .white.opacity(0.5))
                    if let blocked {
                        Text(blocked).font(.caption2.weight(.semibold)).glassText(GameColor.coral.opacity(0.9))
                    } else if let h = c.hint {
                        Text(h).font(.caption2).glassText(.white.opacity(0.7))
                    }
                }
                .frame(maxWidth: .infinity, alignment: simple ? .center : .leading)
            }
            .padding(.horizontal, simple ? 0 : 14).padding(.vertical, simple ? 12 : 9)
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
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

    var body: some View {
        let s = engine.state
        let won = s.outcome == .won
        VStack(spacing: 16) {
            Image(systemName: won ? "crown.fill" : "xmark.octagon.fill")
                .font(.system(size: 34)).glassText(won ? GameColor.amber : GameColor.coral)
                .frame(width: 70, height: 70)
                .gameGlass(Circle(), tint: won ? GameColor.amber : GameColor.coral)
            Text(s.isEndless && !won ? "灯塔撑了 \(s.endDay ?? s.dayInt) 天" : s.outcome.title).font(.title2.bold()).glassText()
            if won {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < s.stars ? "star.fill" : "star").font(.title2)
                            .glassText(i < s.stars ? GameColor.amber : .white.opacity(0.4))
                    }
                }
            }
            Text(reason).font(.subheadline).multilineTextAlignment(.center).glassText(.white.opacity(0.85))
            GlassDivider()
            Grid(horizontalSpacing: 18, verticalSpacing: 8) {
                GridRow { stat("天数", "\(s.endDay ?? s.dayInt)"); stat("身家", Money.format(engine.netWorth)) }
                GridRow { stat("进入国家", "\(engine.countriesEntered)"); stat("分部", "\(engine.countriesAtTarget)") }
                GridRow { stat("被查扣", "\(s.totalSeizures) 次"); stat("执法最高", "\(Int(s.maxEnforcement))%") }
            }
            Text("得分 \(engine.score)").font(.system(.title3, design: .rounded).weight(.heavy)).monospacedDigit().glassText(GameColor.mint)
                .padding(.horizontal, 18).padding(.vertical, 8).gameCapsule(tint: GameColor.mint)
            if let w = s.weekly { Text("每周挑战 \(w)").font(.caption).glassText(.white.opacity(0.7)) }
            if s.isSpectator { StandingsCard(e: engine) }
            if s.cheated == true {
                Label("这局开过作弊，不进排行榜", systemImage: "wand.and.stars").font(.caption).glassText(GameColor.amber)
            }
            GlassGroup(spacing: 8) {
                VStack(spacing: 8) {
                    if won && !s.isEndless {
                        endButton("接着玩下去（无限模式）", tint: GameColor.purple) { game.continueAfterWin() }
                    }
                    HStack(spacing: 8) {
                        endButton("排行榜", tint: nil) { showBoard = true }
                        endButton("回到主菜单", tint: GameColor.mint) { game.quitToMenu() }
                    }
                }
            }
        }
        .padding(22)
        .gamePanel(32)
        .sheet(isPresented: $showBoard) { LeaderboardView(game: game) }
    }

    private var reason: String {
        let prefix = engine.state.isEndless ? "\(engine.state.outcome.title)。" : ""
        return prefix + baseReason
    }

    private var baseReason: String {
        switch engine.state.outcome {
        case .won: return "身家和分部数都达到了目标。"
        case .lostEnforcement: return "太多国家盯上了你的走私网络，联合执法把它连根拔起。"
        case .lostBankrupt: return "资金连续 30 天是负数，供应商不再给你发货。"
        case .lostHQ: return "总部所在国的警觉到顶，公司被查封了。"
        case .lostCaptured: return "灯塔在街头追击里被捕了。"
        case .rivalWon: return "\(engine.state.winnerName ?? "对手集团")抢先拿下了足够多的市场，成了地下贸易的新霸主。"
        case .playing: return ""
        }
    }

    private func stat(_ l: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(l).font(.caption2).glassText(.white.opacity(0.65))
            Text(v).font(.subheadline.weight(.bold)).monospacedDigit().glassText()
        }
        .frame(maxWidth: .infinity)
    }

    private func endButton(_ t: String, tint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(.semibold)).glassText().frame(maxWidth: .infinity).padding(.vertical, 12).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .gameCapsule(tint: tint, interactive: true)
    }
}
