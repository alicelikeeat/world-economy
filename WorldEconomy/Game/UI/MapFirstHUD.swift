import SwiftUI

// MARK: - 1.21 新界面：地图就是界面
// 屏幕上不留固定面板：钱和天数贴在灵动岛两侧，全球联合执法是屏幕顶边的一条光，
// 灯塔的状态贴在地图上的灯塔旁边（地图那边画），所有按钮收进右下角一颗指令球（长按展开花瓣），
// 左下角只留暂停、倍速和菜单。设置里可以换回经典界面。
//
// 发热：盖在地图上的实时玻璃只剩灵动岛旁边一块、右下角一颗球和左下角三颗小球；没有循环动画。

enum UIStyle {
    static let key = "darkcurrent.uiStyle"
    /// 新界面（地图为主）还是经典界面
    static var mapFirst: Bool { (UserDefaults.standard.string(forKey: key) ?? "mapFirst") != "classic" }
}

struct MapFirstHUD: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let open: (GameSheet) -> Void
    let menu: () -> Void
    @State private var lastSpeed: Double = 1
    @State private var petals = false
    @State private var newsOpen = false
    @State private var newsID: Int = -1
    @Namespace private var ns

    var body: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let portrait = geo.size.height > geo.size.width
            // 灵动岛的手机顶部安全区约 59～62 点；刘海屏 47 点；横屏 0
            let island = portrait && top >= 51
            ZStack(alignment: .top) {
                AnyView(EnforcementEdge(value: engine.state.enforcement / 100))
                    .offset(y: -top)
                AnyView(islandBar(island: island, width: geo.size.width))
                    .offset(y: island ? -top + 8 : 2)
                AnyView(chips)
                    .padding(.top, island ? 4 : 52)
                    .padding(.horizontal, 12)
                AnyView(bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .onAppear {
            lastSpeed = max(1, game.speed)
            if !UserDefaults.standard.bool(forKey: "darkcurrent.orbHint") {
                UserDefaults.standard.set(true, forKey: "darkcurrent.orbHint")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    game.showToast(LS("右下角的球：点一下开新航线，按住打开航线、升级、情报、帝国"))
                }
            }
        }
        .onChange(of: game.speed) { _, v in if v > 0 { lastSpeed = v } }
    }

    // MARK: 灵动岛两侧：钱和天数

    private func islandBar(island: Bool, width: CGFloat) -> some View {
        let paused = game.speed == 0
        let cashColor = engine.state.cash < 0 ? GameColor.coral : GameColor.mint
        return HStack(spacing: 0) {
            Button { open(.empire(.operatives)) } label: {
                Text(Money.format(engine.state.cash))
                    .font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .glassText(cashColor)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressStyle())
            // 灵动岛的位置：留空
            if island { Color.clear.frame(width: 132, height: 44).allowsHitTesting(false) }
            else { Rectangle().fill(.white.opacity(0.18)).frame(width: 0.7, height: 22) }
            Button { game.speed = paused ? max(1, lastSpeed) : 0 } label: {
                HStack(spacing: 5) {
                    if paused { Image(systemName: "pause.fill").font(.system(size: 11, weight: .heavy)).glassText(GameColor.amber) }
                    VStack(spacing: -1) {
                        Text(L10n.shared.code == "zh" || L10n.shared.code == "ja" ? LS("{0} 天", engine.state.dayInt) : LS("第 {0} 天", engine.state.dayInt))
                            .font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.6).glassText(paused ? GameColor.amber : .white)
                        Text(paused ? LS("已暂停") : "×\(Int(max(1, game.speed)))")
                            .font(.system(size: 10, weight: .bold)).glassText(paused ? GameColor.amber.opacity(0.8) : GameColor.mint)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressStyle())
        }
        .padding(.horizontal, 10)
        .frame(width: min(width - 24, island ? 400 : 300), height: 44)
        .gameCapsule(interactive: true)
        .gameGlassID("island", in: ns)
    }

    // MARK: 岛下面：只有要紧的时候才出现的小条

    private var chips: some View {
        VStack(spacing: 6) {
            if let n = engine.state.news.last {
                AnyView(newsBubble(n))
            }
            if engine.agent.huntLevel >= 2 || engine.daysUntilCaptured != nil {
                AnyView(dangerChip)
            }
            if engine.isAutoManaged { AnyView(AutoManageBanner(game: game, engine: engine, open: open).frame(maxWidth: 420)) }
            if engine.ex.wanted {
                AnyView(Button { open(.empire(.underworld)) } label: {
                    Label(LS("全球红色通缉 · 第 {0} 天", engine.wantedDays), systemImage: "exclamationmark.octagon.fill")
                        .font(.caption.weight(.bold)).glassText(GameColor.coral)
                        .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: GameColor.coral, interactive: true))
            }
            if engine.isSpaceGame { AnyView(SpaceBanner(e: engine, open: { open(.space(.map)) }).frame(maxWidth: 420)) }
            if engine.isRiftGame { AnyView(RiftBanner(e: engine, open: { open(.rift(.worlds)) }).frame(maxWidth: 420)) }
            if engine.state.isSpectator {
                AnyView(Button { open(.empire(.rivals)) } label: {
                    StandingsCard(e: engine, compact: true).frame(maxWidth: 380)
                }
                .buttonStyle(GlassPressStyle()))
            }
            if let pl = game.selectedPlace {
                AnyView(CityTag(game: game, engine: engine, place: pl, open: open))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(GlassMotion.spring, value: newsOpen)
        .animation(GlassMotion.spring, value: game.selectedPlace)
    }

    /// 新闻：新的一条进来时展开 5 秒，然后缩成一个小点；点一下看情报
    private func newsBubble(_ n: NewsItem) -> some View {
        Button { open(.intel) } label: {
            HStack(spacing: 7) {
                GlassDot(color: tone(n.tone), size: 7)
                if newsOpen {
                    Text(LD(n.text)).font(.caption.weight(.medium)).lineLimit(1).glassText()
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, newsOpen ? 12 : 9).padding(.vertical, 7)
            .frame(maxWidth: newsOpen ? 360 : nil)
            .contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(interactive: true)
        .task(id: n.id) {
            guard n.id != newsID else { return }
            newsID = n.id
            newsOpen = true
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled { newsOpen = false }
        }
    }

    /// 灯塔被盯紧了（追捕 2 级以上或者包围圈在合拢）才在岛下面出现
    private var dangerChip: some View {
        let lv = engine.huntLevelDef
        let c: Color = engine.agent.huntLevel >= 3 ? GameColor.coral : GameColor.amber
        return Button { open(.agent) } label: {
            HStack(spacing: 6) {
                Image(systemName: lv.symbol).font(.caption.weight(.bold))
                Text(LD(lv.name)).font(.caption.weight(.semibold)).lineLimit(1)
                if let d = engine.daysUntilCaptured {
                    Text(LS("包围圈 {0} 天", d)).font(.caption.weight(.heavy)).monospacedDigit()
                }
            }
            .glassText(c)
            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: c, interactive: true)
    }

    // MARK: 底部：左边暂停、倍速、菜单；右边指令球

    private var bottom: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            if let rid = game.selectedRoute, let r = engine.state.routes.first(where: { $0.id == rid }) {
                AnyView(RoutePanel(game: game, engine: engine, route: r, open: open))
                    .padding(.horizontal, 12)
                    .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
            }
            HStack(alignment: .bottom) {
                // 留出地图左下角的 Apple 标志和“法律”链接
                AnyView(leftCluster).padding(.bottom, 30)
                Spacer(minLength: 0)
                AnyView(OrbMenu(game: game, engine: engine, open: open, petals: $petals))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .animation(GlassMotion.spring, value: game.selectedRoute)
    }

    private var leftCluster: some View {
        let paused = game.speed == 0
        return HStack(spacing: 8) {
            Button { game.speed = paused ? max(1, lastSpeed) : 0 } label: {
                Image(systemName: paused ? "play.fill" : "pause.fill").font(.system(size: 17, weight: .bold))
                    .glassText(paused ? GameColor.amber : .white)
                    .frame(width: 50, height: 50).contentShape(Circle())
            }
            .buttonStyle(GlassPressStyle())
            .gameGlass(Circle(), tint: paused ? GameColor.amber : nil, interactive: true)
            Button {
                let all = GameController.speeds
                let next = all[((all.firstIndex(of: lastSpeed) ?? 0) + 1) % all.count]
                lastSpeed = next
                game.speed = next
            } label: {
                Text("×\(Int(max(1, lastSpeed)))").font(.system(size: 15, weight: .heavy, design: .rounded)).monospacedDigit()
                    .glassText(paused ? .white.opacity(0.6) : GameColor.mint)
                    .frame(width: 50, height: 50).contentShape(Circle())
            }
            .buttonStyle(GlassPressStyle())
            .gameGlass(Circle(), tint: paused ? nil : GameColor.mint, interactive: true)
            Button(action: menu) {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).glassText()
                    .frame(width: 42, height: 42).contentShape(Circle())
            }
            .buttonStyle(GlassPressStyle())
            .gameGlass(Circle(), interactive: true)
        }
    }

    private func tone(_ t: NewsItem.Tone) -> Color {
        switch t {
        case .good: return GameColor.mint
        case .bad: return GameColor.coral
        case .warn: return GameColor.amber
        case .info: return .white.opacity(0.8)
        }
    }
}

// MARK: - 屏幕顶边的执法光条

struct EnforcementEdge: View {
    let value: Double

    var body: some View {
        let v = max(0, min(1, value))
        let c = v > 0.7 ? GameColor.coral : v > 0.4 ? GameColor.amber : GameColor.sky
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(c.opacity(0.9)).frame(width: max(6, geo.size.width * v), height: 3)
                    .blur(radius: 6)
                Capsule().fill(c).frame(width: max(6, geo.size.width * v), height: 3)
            }
        }
        .frame(height: 6)
        .allowsHitTesting(false)
        .accessibilityLabel(LS("全球联合执法 {0}%", Int(v * 100)))
    }
}

// MARK: - 右下角的指令球

struct OrbMenu: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let open: (GameSheet) -> Void
    @Binding var petals: Bool

    private struct Petal: Identifiable { let id: String; let title: String; let symbol: String; let tint: Color; let dot: Bool; let sheet: GameSheet }

    private var items: [Petal] {
        var a: [Petal] = [
            Petal(id: "routes", title: LS("航线"), symbol: "point.topleft.down.to.point.bottomright.curvepath", tint: GameColor.mint, dot: false, sheet: .routes),
            Petal(id: "upgrades", title: LS("升级"), symbol: "sparkles", tint: GameColor.amber, dot: engine.cfg.upgrades.contains { engine.upgradeStatus($0).available }, sheet: .upgrades),
            Petal(id: "intel", title: LS("情报"), symbol: "dot.radiowaves.left.and.right", tint: GameColor.sky, dot: !engine.state.effects.isEmpty, sheet: .intel),
            Petal(id: "empire", title: LS("帝国"), symbol: "crown.fill", tint: GameColor.purple, dot: engine.operatives.contains { $0.status == .idle && $0.loyalty < 35 }, sheet: .empire(.operatives)),
            Petal(id: "world", title: LS("世界"), symbol: "globe.asia.australia.fill", tint: .white, dot: false, sheet: .world)
        ]
        if !engine.state.isSpectator {
            a.append(Petal(id: "auto", title: LS("AI 代管"), symbol: engine.isAutoManaged ? "cpu.fill" : "cpu", tint: GameColor.mint, dot: false, sheet: .autoManage))
        }
        if engine.isSpaceGame { a.append(Petal(id: "space", title: LS("太空"), symbol: "airplane.departure", tint: GameColor.sky, dot: false, sheet: .space(.flights))) }
        if engine.isRiftGame { a.append(Petal(id: "rift", title: LS("裂隙"), symbol: "hurricane", tint: GameColor.purple, dot: false, sheet: .rift(.runs))) }
        return a
    }

    var body: some View {
        let list = items
        let anyDot = list.contains { $0.dot }
        return ZStack(alignment: .bottomTrailing) {
            if petals {
                // 点空白处收起
                Color.black.opacity(0.001).frame(width: 2000, height: 2000)
                    .offset(x: 900, y: 900)
                    .onTapGesture { withAnimation(GlassMotion.spring) { petals = false } }
                ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                    AnyView(petal(p))
                        .offset(petalOffset(i, count: list.count))
                        .transition(.scale(scale: 0.3, anchor: .bottomTrailing).combined(with: .opacity))
                }
            }
            AnyView(orb(anyDot: anyDot))
        }
        .frame(width: 84, height: 84, alignment: .bottomTrailing)
        .animation(GlassMotion.spring, value: petals)
    }

    /// 花瓣排在球的左上方：前 5 个一圈，多出来的排在外面一圈
    private func petalOffset(_ i: Int, count: Int) -> CGSize {
        let inner = min(count, 5)
        let ring = i < inner ? 0 : 1
        let k = i < inner ? i : i - inner
        let n = ring == 0 ? inner : max(1, count - inner)
        let r: CGFloat = ring == 0 ? 128 : 196
        let a0 = 180.0, a1 = 270.0
        let ang = (n == 1 ? (a0 + a1) / 2 : a0 + (a1 - a0) * Double(k) / Double(n - 1)) * .pi / 180
        // 球（72 点）和花瓣（58 点）都靠右下角对齐，两者中心差 7 点
        return CGSize(width: CGFloat(cos(ang)) * r - 7, height: CGFloat(sin(ang)) * r - 7)
    }

    private func petal(_ p: Petal) -> some View {
        Button {
            withAnimation(GlassMotion.spring) { petals = false }
            open(p.sheet)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: p.symbol).font(.system(size: 18, weight: .bold))
                    .overlay(alignment: .topTrailing) { if p.dot { GlassDot(color: GameColor.amber, size: 7).offset(x: 6, y: -3) } }
                Text(LD(p.title)).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .glassText(p.tint)
            .frame(width: 58, height: 58).contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .gameGlass(Circle(), tint: p.tint == .white ? nil : p.tint.opacity(0.55), interactive: true)
    }

    private func orb(anyDot: Bool) -> some View {
        let spectator = engine.state.isSpectator
        let symbol = petals ? "xmark" : spectator ? (engine.canMeddleAtAll ? "hand.point.up.left.fill" : "eye.fill") : "plus"
        let tint = spectator ? GameColor.amber : GameColor.mint
        return Image(systemName: symbol).font(.system(size: petals ? 22 : 28, weight: .bold))
            .glassText()
            .frame(width: 72, height: 72)
            .overlay(alignment: .topTrailing) { if anyDot && !petals { GlassDot(color: GameColor.amber, size: 9).offset(x: -6, y: 6) } }
            .contentShape(Circle())
            .gameGlass(Circle(), tint: tint, interactive: true)
            .shadow(color: tint.opacity(0.35), radius: 14)
            .onTapGesture {
                if petals { withAnimation(GlassMotion.spring) { petals = false }; return }
                if spectator {
                    if engine.canMeddleAtAll { open(.meddle) } else { withAnimation(GlassMotion.spring) { petals = true } }
                } else {
                    open(.newRoute(origin: nil, dest: nil))
                }
            }
            .onLongPressGesture(minimumDuration: 0.35) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(GlassMotion.spring) { petals = true }
            }
            .accessibilityLabel(spectator ? LS("干预") : LS("新航线"))
            .accessibilityHint(LS("按住打开更多"))
    }
}
