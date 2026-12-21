import SwiftUI

// MARK: - 游戏里的各个面板（iOS 26 上的半屏面板本身就是 Liquid Glass）

struct GameSheetHost: View {
    @ObservedObject var game: GameController
    let sheet: GameSheet
    let open: (GameSheet) -> Void

    var body: some View {
        Group {
            switch sheet {
            case .routes: RoutesSheet(game: game, open: open)
            case .flow(let t): FlowSheet(game: game, tab: t)
            case .base(let id): BaseSheet(game: game, id: id)
            case .space(let t): SpaceSheet(game: game, tab: t)
            case .rift(let t): RiftSheet(game: game, tab: t)
            case .upgrades: UpgradesSheet(game: game)
            case .world: WorldSheet(game: game)
            case .intel: IntelSheet(game: game, open: open)
            case .agent: AgentSheet(game: game)
            case .newRoute(let o, let d): NewRouteSheet(game: game, origin: o, dest: d, open: open)
            case .concept(let c): ConceptSheet(conceptID: c)
            case .howTo: NavigationStack { HowToPlayView() }
            case .cheats: CheatSheet(game: game)
            case .empire(let t): EmpireSheet(game: game, tab: t)
            case .offlineMaps: OfflineMapsView(engine: game.engine, game: game)
            case .meddle: MeddleSheet(game: game)
            case .saves: SavesView(game: game)
            case .editRoute(let id): NewRouteSheet(game: game, editing: id, open: open)
            case .autoManage: AutoManageSheet(game: game)
            case .city(let c, let n): CitySheet(game: game, city: c, country: n)
            }
        }
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .legacySheetGlass()
        .preferredColorScheme(.dark)
    }

    private var detents: Set<PresentationDetent> {
        switch sheet {
        case .newRoute, .editRoute, .concept, .howTo, .agent, .empire, .offlineMaps, .meddle, .saves, .space, .rift: return [.large]
        case .cheats: return [.medium, .large]
        default: return [.medium, .large]
        }
    }
}

extension View {
    /// iOS 26 的半屏面板自带 Liquid Glass；旧系统用磨砂材质代替
    @ViewBuilder
    func legacySheetGlass() -> some View {
        if #available(iOS 26.0, *) { self } else { self.presentationBackground(.ultraThinMaterial) }
    }
}

/// 面板里的玻璃卡片
extension View {
    func sheetCard(tint: Color? = nil) -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(20, tint: tint).glassEntrance()
    }
}

struct SheetTitle: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(LD(title)).font(.title2.bold()).glassText()
            if let subtitle { Text(LD(subtitle)).font(.footnote).glassText(.white.opacity(0.7)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 18)
    }
}

// MARK: 航线列表

struct RoutesSheet: View {
    @ObservedObject var game: GameController
    let open: (GameSheet) -> Void
    @State private var closing: RouteState?

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 10) {
                        SheetTitle(title: LS("航线"), subtitle: LS("{0} 条航线 · 被动收入每天 {1}", e.state.routes.count, Money.format(e.dailyPassive)))
                        flowButton(e)
                        if e.state.routes.isEmpty {
                            Text(LS("还没有航线。点「新航线」，把第一批货运出去。")).font(.subheadline).glassText(.white.opacity(0.8)).sheetCard()
                        }
                        ForEach(e.state.routes) { r in routeCard(e, r) }
                        Button { open(.newRoute(origin: nil, dest: nil)) } label: {
                            Label(LS("开一条新航线"), systemImage: "plus").font(.headline).glassText()
                                .frame(maxWidth: .infinity).padding(.vertical, 14).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: GameColor.mint, interactive: true)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
        .confirmationDialog(LS("关闭这条航线？"), isPresented: Binding(get: { closing != nil }, set: { if !$0 { closing = nil } }), titleVisibility: .visible) {
            Button(LS("关闭航线"), role: .destructive) {
                if let r = closing { game.act { $0.closeRoute(r.id) } }
                closing = nil
            }
        } message: {
            Text(LS("会收回开通费的 30%。"))
        }
    }

    /// 1.11：货物流动入口，有库存时显示金额
    private func flowButton(_ e: GameEngine) -> some View {
        let stock = e.stockValue()
        return Button { open(.flow(stock > 0 ? .stock : .batches)) } label: {
            HStack(spacing: 10) {
                Image(systemName: "shippingbox.and.arrow.backward.fill").font(.system(size: 17, weight: .semibold)).glassText(GameColor.amber)
                    .frame(width: 34, height: 34).gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("货物流动")).font(.subheadline.weight(.semibold)).glassText()
                    Text(LD(stock > 0 ? LS("库存 {0} · 仓储费每天 {1}", Money.format(stock), Money.format(e.dailyStorageFees)) : LS("看每一批货的去向、市场饱和和海关排队")))
                        .font(.caption).lineLimit(1).minimumScaleFactor(0.8).glassText(.white.opacity(0.7))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).glassText(.white.opacity(0.6))
            }
            .padding(12).contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(GlassPressStyle())
        .gamePanel(20, tint: stock > 0 ? GameColor.amber : nil, interactive: true)
    }

    private func routeCard(_ e: GameEngine, _ r: RouteState) -> some View {
        let g = e.cfg.good(r.goodID)
        let est = e.estimate(for: r)
        let tint: Color = r.smuggling ? GameColor.purple : GameColor.mode(r.mode)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: r.mode.symbol).glassText(tint)
                    .frame(width: 32, height: 32).gameGlass(Circle(), tint: tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(LD(e.name(r.origin))) → \(LD(e.name(r.dest)))").font(.headline).glassText()
                    Text(LS("{0} {1} · {2} · {3} 公里", g?.emoji ?? "", g?.name ?? r.goodID, r.mode.name, Int(r.lengthKm))).font(.caption).glassText(.white.opacity(0.7))
                }
                Spacer()
                Button { open(.editRoute(r.id)) } label: {
                    Label(LS("调整"), systemImage: "slider.horizontal.3").font(.caption.weight(.semibold)).glassText(GameColor.mint)
                        .padding(.horizontal, 10).frame(height: 28).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: GameColor.mint, interactive: true)
                .disabled(e.state.isSpectator)
                .opacity(e.state.isSpectator ? 0.4 : 1)
                Button { closing = r } label: {
                    Image(systemName: "trash").font(.caption).glassText(.white.opacity(0.7)).frame(width: 28, height: 28).contentShape(Circle())
                }
                .buttonStyle(GlassPressStyle())
            }
            RouteSnapshotThumb(route: r, tint: tint)
            HStack(spacing: 0) {
                miniStat(LS("送达"), LS("{0} 趟", r.trips))
                miniStat(LS("累计利润"), Money.format(r.profit), r.profit >= 0 ? GameColor.mint : GameColor.coral)
                miniStat(LS("预计每天"), est.map { Money.format($0.perDay) } ?? "-")
                miniStat(LS("被查扣"), LS("{0} 次", r.seized), r.seized > 0 ? GameColor.coral : .white)
            }
            if let last = r.lastResult {
                Text(LD(r.needsReroute ? LS("正在改道…") : last)).font(.caption).glassText(.white.opacity(0.75))
            }
            routeFlowLine(e, r)
            escortMenu(e, r, est)
            if e.smugglingAllowed || r.smuggling {
                Toggle(isOn: Binding(get: { r.smuggling }, set: { v in game.act { $0.setSmuggling(r.id, v) } })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LS("走私")).font(.subheadline.weight(.semibold)).glassText(r.smuggling ? GameColor.purple : .white)
                        Text(LD(r.smuggling ? LS("不交关税，被查扣概率约 {0}%", Int((est?.seizure ?? 0) * 100)) : LS("现在合规报关，关税约 {0}%", Int((est?.tariffRate ?? 0) * 100))))
                            .font(.caption2).glassText(.white.opacity(0.7))
                    }
                }
                .tint(GameColor.purple)
            }
        }
        .sheetCard(tint: r.smuggling ? GameColor.purple : nil)
    }

    /// 1.11：这条线的流量和目的地市场饱和
    @ViewBuilder
    private func routeFlowLine(_ e: GameEngine, _ r: RouteState) -> some View {
        let lv = e.glutLevel(r.dest, r.goodID)
        let tier = e.flowTier(r.id)
        if lv > 0.05 || tier > 0 {
            let c: Color = lv >= 1 ? GameColor.coral : lv >= 0.7 ? GameColor.amber : GameColor.mint
            HStack(spacing: 6) {
                Image(systemName: "chart.bar.fill").font(.caption2).glassText(c)
                Text(LD(lv >= 1 ? LS("{0}的这种货饱和了，下批只能卖 {1}%", LD(e.name(r.dest)), Int((e.sellShare(r.dest, r.goodID) * 100).rounded())) : LS("{0}的市场 {1}% 满", LD(e.name(r.dest)), Int((min(1, lv) * 100).rounded()))))
                    .font(.caption).lineLimit(1).minimumScaleFactor(0.8).glassText(c)
                Spacer()
                Text(LD([LS("流量小"), LS("流量中"), LS("流量大"), LS("主干线")][tier])).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.7))
            }
        }
    }

    private func escortMenu(_ e: GameEngine, _ r: RouteState, _ est: GameEngine.Estimate?) -> some View {
        let cur = e.exDef.escort(r.escort)
        let loss = est?.loss ?? 0
        return Menu {
            Button { game.act { _ = $0.setEscort(r.id, nil) } } label: { Label(LS("不护航"), systemImage: r.escort == nil ? "checkmark" : "xmark.shield") }
            ForEach(e.escortOptions(r.mode)) { x in
                Button { game.act { _ = $0.setEscort(r.id, x.id) } } label: {
                    Label(LS("{0} · 货值 {1}%", x.name, Int(x.costShare * 100)), systemImage: r.escort == x.id ? "checkmark" : x.symbol)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: cur?.symbol ?? "shield.slash").glassText(cur == nil ? .white.opacity(0.7) : GameColor.sky)
                Text(LD(cur.map { LS("护航：{0}", $0.name) } ?? LS("没有护航"))).font(.caption.weight(.semibold)).glassText(cur == nil ? .white.opacity(0.8) : GameColor.sky)
                Spacer()
                Text(LD(loss > 0.005 ? LS("劫货/战火 {0}%", Int((loss * 100).rounded())) : LS("路上很安全"))).font(.caption2).glassText(loss > 0.05 ? GameColor.coral : .white.opacity(0.6))
                Image(systemName: "chevron.up.chevron.down").font(.caption2).glassText(.white.opacity(0.6))
            }
            .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: cur == nil ? nil : GameColor.sky, interactive: true)
    }

    private func miniStat(_ l: String, _ v: String, _ c: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LD(l)).font(.caption2).glassText(.white.opacity(0.6))
            Text(LD(v)).font(.footnote.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).glassText(c)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: 新航线

struct NewRouteSheet: View {
    @ObservedObject var game: GameController
    @Environment(\.dismiss) private var dismiss
    let open: (GameSheet) -> Void
    @State private var origin: String
    @State private var dest: String?
    @State private var mode: TransportMode = .sea
    @State private var goodID = "electronics"
    @State private var smuggling = false
    @State private var escort: String?
    @State private var askContraband = false
    @State private var search = ""
    @State private var working = false
    @State private var error: String?
    /// 1.9：在改哪条航线（nil = 新开）
    var editing: Int? = nil

    init(game: GameController, editing id: Int, open: @escaping (GameSheet) -> Void) {
        self.game = game
        self.open = open
        self.editing = id
        let r = game.engine?.state.routes.first { $0.id == id }
        _origin = State(initialValue: r?.origin ?? game.engine?.state.hq ?? "CHN")
        _dest = State(initialValue: r?.dest)
        _mode = State(initialValue: r?.mode ?? .sea)
        _goodID = State(initialValue: r?.goodID ?? "electronics")
        _smuggling = State(initialValue: r?.smuggling ?? false)
        _escort = State(initialValue: r?.escort)
    }

    private var editingRoute: RouteState? { editing.flatMap { id in game.engine?.state.routes.first { $0.id == id } } }

    private func editSubtitle(_ e: GameEngine, _ r: RouteState) -> String {
        guard let d = dest else { return LS("先选一个目的地") }
        let cost = e.editCost(r, origin: origin, dest: d, mode: mode, goodID: goodID, smuggling: smuggling)
        if e.editNeedsReroute(r, origin: origin, dest: d, mode: mode) { return LS("改起点、终点或运输方式要重新规划，改线费 {0}；送达和利润记录都保留", Money.format(cost)) }
        if r.goodID != goodID { return LS("换货要重新装箱，费用 {0}", Money.format(cost)) }
        return LS("改报关方式和护航不花钱")
    }

    init(game: GameController, origin: String?, dest: String?, open: @escaping (GameSheet) -> Void) {
        self.game = game
        self.open = open
        let e = game.engine
        var o = origin ?? e?.state.hq ?? "CHN"
        if let d = dest, d == o, let alt = e?.origins.first(where: { $0 != d }) { o = alt }
        _origin = State(initialValue: o)
        _dest = State(initialValue: dest)
        if let d = dest, let def = game.world.country(d), def.port == nil || game.world.country(o)?.port == nil {
            _mode = State(initialValue: .air)
        }
    }

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        if let r = editingRoute {
                            SheetTitle(title: LS("调整航线"), subtitle: editSubtitle(e, r))
                            if editing != nil && e.canReverseRoute(r.id) == nil {
                                Button {
                                    origin = r.dest; dest = r.origin
                                } label: {
                                    Label(LS("掉个头：从{0}发往{1}", LD(e.name(r.dest)), LD(e.name(r.origin))), systemImage: "arrow.left.arrow.right")
                                        .font(.subheadline.weight(.semibold)).glassText(GameColor.sky)
                                        .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                                }
                                .buttonStyle(GlassPressStyle())
                                .gameCapsule(tint: GameColor.sky, interactive: true)
                            }
                        } else {
                            SheetTitle(title: LS("新航线"), subtitle: LS("开通费 {0}，航线越多越贵", Money.format(e.openCost(mode))))
                        }
                        originCard(e)
                        destCard(e)
                        modeGoodCard(e)
                        legalityCard(e)
                        escortCard(e)
                        if let d = dest { estimateCard(e, d) }
                        if let error { Text(LD(error)).font(.footnote).glassText(GameColor.coral).sheetCard(tint: GameColor.coral) }
                        Button { Task { await submit() } } label: {
                            HStack {
                                if working || game.computingRoute {
                                    ProgressView().tint(.white)
                                    ShimmerText(text: LS("正在规划航线…")).font(.headline)
                                } else {
                                    Text(LD(editing != nil ? LS("保存修改") : LS("开通航线"))).font(.headline)
                                }
                            }
                            .glassText()
                            .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: GameColor.mint, interactive: true)
                        .disabled(dest == nil || working)
                        .opacity(dest == nil ? 0.5 : 1)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
        .onChange(of: origin) { _, _ in fixMode() }
        .onChange(of: dest) { _, _ in fixMode() }
        .onChange(of: mode) { _, m in
            if let x = escort, game.engine?.exDef.escort(x)?.modes.contains(m) != true { escort = nil }
        }
        .confirmationDialog(LS("碰违禁品？"), isPresented: $askContraband, titleVisibility: .visible) {
            if let e = game.engine {
                Button(LS("我想清楚了（影响力 {0}）", Int(e.exDef.contraband.unlockInfluence)), role: .destructive) {
                    game.act { _ = $0.unlockContraband() }
                    goodID = e.exDef.contraband.goodID
                    smuggling = true
                }
            }
            Button(LS("算了"), role: .cancel) {}
        } message: {
            Text(LS("违禁品利润极高，只能走私。每送到一批，当地社区和经济都会被拖垮，你的民间声望下降。只要被查到一次，国际刑警就会发出红色通缉令：执法压力每天上涨，军队级的追捕，包围圈收得更快。这很可能让你输掉这一局。"))
        }
    }

    private func escortCard(_ e: GameEngine) -> some View {
        let opts = e.escortOptions(mode)
        return VStack(alignment: .leading, spacing: 8) {
            label(LS("护航"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(LS("不护航"), selected: escort == nil, tint: GameColor.mint) { escort = nil }
                    ForEach(opts) { x in
                        chip(LS("{0} · 货值 {1}%", x.name, Int(x.costShare * 100)), selected: escort == x.id, tint: GameColor.sky) { escort = x.id }
                    }
                }
                .padding(2)
            }
            Text(LD(e.exDef.escort(escort)?.text ?? LS("海峡里有海盗，战区里有炮火。护航要花钱，有的还很惹眼。")))
                .font(.caption).glassText(.white.opacity(0.75))
        }
        .sheetCard(tint: escort == nil ? nil : GameColor.sky)
    }

    private func fixMode() {
        guard let d = dest else { return }
        if mode == .sea && (game.world.country(d)?.port == nil || game.world.country(origin)?.port == nil) { mode = .air }
        if mode == .land, let e = game.engine, e.landPath(from: origin, to: d) == nil { mode = .air }
    }

    private func submit() async {
        guard let d = dest else { return }
        working = true
        error = nil
        if let id = editing {
            let err = await game.editRoute(id, origin: origin, dest: d, mode: mode, goodID: goodID, smuggling: smuggling, escort: escort)
            working = false
            if let err { error = err } else {
                game.showToast(LS("航线已调整"))
                dismiss()
            }
            return
        }
        let err = await game.openRoute(origin: origin, dest: d, mode: mode, goodID: goodID, smuggling: smuggling, escort: escort)
        working = false
        if let err { error = err } else {
            game.showToast(LS("航线已开通，货物出发了"))
            dismiss()
        }
    }

    private func label(_ s: String) -> some View {
        Text(LD(s)).font(.caption.weight(.semibold)).glassText(.white.opacity(0.7))
    }

    private func originChoices(_ e: GameEngine) -> [String] {
        var list = e.origins
        if let r = editingRoute, !list.contains(r.origin) { list.insert(r.origin, at: 0) }
        return list
    }

    private func originCard(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(LS("出发地（总部和分部）"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(originChoices(e), id: \.self) { o in
                        chip(LD(e.name(o)) + (o == e.state.hq ? LS(" · 总部") : ""), selected: origin == o, tint: GameColor.mint) { origin = o }
                    }
                }
                .padding(2)
            }
        }
        .sheetCard()
    }

    private func destCard(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(LS("目的地"))
            if let d = dest, let def = e.def(d) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LD(def.name)).font(.headline).glassText()
                        Text(LS("{0} · 关税 {1}% · {2}", def.regionName, String(format: "%.1f", e.tariff(from: origin, to: d)), def.port?.name ?? LS("内陆，只能空运")))
                            .font(.caption).glassText(.white.opacity(0.7))
                    }
                    Spacer()
                    Button(LS("换一个")) { dest = nil }.font(.footnote.weight(.semibold)).foregroundStyle(GameColor.mint)
                }
            } else {
                TextField(LS("搜索国家"), text: $search)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .gameCapsule()
                ForEach(Array(candidates(e).prefix(search.isEmpty ? 8 : 20))) { opt in
                    let c = opt.country, perDay = opt.perDay
                    Button { dest = c.id } label: {
                        HStack {
                            Text(LD(c.name)).font(.subheadline.weight(.medium)).glassText()
                            if let cs = e.cstate(c.id), cs.penetration > 0 {
                                Text("\(Int(cs.penetration * 100))%").font(.caption2).glassText(GameColor.mint)
                            }
                            Spacer()
                            Text(LS("约 {0}/天", Money.format(perDay))).font(.caption).monospacedDigit().glassText(perDay > 0 ? GameColor.mint : GameColor.coral)
                            Image(systemName: "chevron.right").font(.caption2).glassText(.white.opacity(0.5))
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GlassPressStyle())
                    GlassDivider()
                }
            }
        }
        .sheetCard()
    }

    /// 按预计每天利润排序的目的地（海运按直线距离 × 1.3 估算）
    struct DestOption: Identifiable {
        let country: CountryDef
        let perDay: Double
        var id: String { country.id }
    }

    private func candidates(_ e: GameEngine) -> [DestOption] {
        guard let g = e.cfg.good(goodID), let o = e.def(origin) else { return [] }
        let q = search.trimmingCharacters(in: .whitespaces)
        return e.world.countries.compactMap { c -> DestOption? in
            if c.id == origin { return nil }
            if !q.isEmpty && !c.name.contains(q) && !c.nameEn.localizedCaseInsensitiveContains(q) { return nil }
            var m: TransportMode = mode
            if m == .sea && (c.port == nil || o.port == nil) { m = .air }
            guard let km = e.roughKm(origin: origin, dest: c.id, mode: m) else { return nil }   // 陆运只列陆路相通的国家
            let est = e.estimate(origin: origin, dest: c.id, mode: m, good: g, smuggling: smuggling, lengthKm: km)
            return DestOption(country: c, perDay: est.perDay)
        }
        .sorted { $0.perDay > $1.perDay }
    }

    private func modeGoodCard(_ e: GameEngine) -> some View {
        let noPort = dest.map { e.def($0)?.port == nil } == true || e.def(origin)?.port == nil
        let noLand = dest.map { e.landPath(from: origin, to: $0) == nil } == true || (e.def(origin)?.neighbors.isEmpty ?? true)
        return VStack(alignment: .leading, spacing: 10) {
            label(LS("运输方式"))
            HStack(spacing: 8) {
                chip(LS("🚢 海运  慢、量大、便宜"), selected: mode == .sea, tint: GameColor.mint) { if !noPort { mode = .sea } }
                    .opacity(noPort ? 0.4 : 1)
                chip(LS("✈️ 空运  快、量小、贵"), selected: mode == .air, tint: GameColor.amber) { mode = .air }
            }
            chip(LS("🚛 陆运  沿陆地走，便宜，过境有关卡"), selected: mode == .land, tint: GameColor.sky) { if !noLand { mode = .land } }
                .opacity(noLand ? 0.4 : 1)
            label(LS("货物"))
            ForEach(e.cfg.playableGoods) { g in
                let unlocked = e.state.unlockedGoods.contains(g.id)
                Button {
                    if unlocked { goodID = g.id; if g.isContraband { smuggling = true } }
                    else if g.isContraband {
                        if let r = e.canUnlockContraband() { game.showToast(r) } else { askContraband = true }
                    } else { open(.upgrades) }
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Text(LD(g.emoji)).font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(LD(g.name)).font(.subheadline.weight(.semibold)).glassText()
                                Text(LD(g.categoryName)).font(.caption2).glassText(.white.opacity(0.6))
                                if !unlocked { Image(systemName: "lock.fill").font(.caption2).glassText(GameColor.amber) }
                            }
                            Text(LD(unlocked ? g.blurb : g.isContraband ? LS("极高利润，极重惩罚。点一下了解代价") : LS("在「升级」里用影响力解锁"))).font(.caption).glassText(g.isContraband ? GameColor.coral.opacity(0.9) : .white.opacity(0.7))
                        }
                        Spacer()
                        if goodID == g.id { Image(systemName: "checkmark.circle.fill").glassText(GameColor.mint) }
                    }
                    .padding(10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GlassPressStyle())
                .gamePanel(14, tint: goodID == g.id ? (g.isContraband ? GameColor.coral : GameColor.mint) : nil, interactive: true)
                .opacity(unlocked ? 1 : 0.6)
            }
        }
        .sheetCard()
    }

    private func legalityCard(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(LS("报关方式"))
            HStack(spacing: 8) {
                chip(LS("合规报关"), selected: !smuggling, tint: GameColor.mint) { if !(e.cfg.good(goodID)?.isContraband ?? false) { smuggling = false } }
                chip(LS("走私"), selected: smuggling, tint: GameColor.purple) { if e.smugglingAllowed { smuggling = true } }
                    .opacity(e.smugglingAllowed ? 1 : 0.4)
            }
            Text(LD(smuggling
                 ? LS("不交关税，赚得多，网络扩散也更快。但每次都可能被海关查扣，目的国的警觉会上升，太多国家警觉就会触发全球联合执法。")
                 : LS("老老实实交关税和杂费，利润薄一些，但几乎不会引起警觉。")))
                .font(.caption).glassText(.white.opacity(0.75))
            Button { open(.concept("tariff")) } label: {
                Label(LS("经济学小卡：关税是什么？"), systemImage: "graduationcap").font(.caption.weight(.semibold)).glassText(.cyan)
            }
            .buttonStyle(GlassPressStyle())
        }
        .sheetCard(tint: smuggling ? GameColor.purple : nil)
    }

    private func estimateCard(_ e: GameEngine, _ d: String) -> some View {
        let g = e.cfg.good(goodID) ?? e.cfg.goods[0]
        let o = e.def(origin), dd = e.def(d)
        let km: Double = {
            guard let o, let dd else { return 5000 }
            if let k = e.roughKm(origin: origin, dest: d, mode: mode) { return k }
            return Geo.distanceKm(o.airport, dd.airport)
        }()
        let transit = mode == .land ? (e.landPath(from: origin, to: d) ?? []) : []
        let est = e.estimate(origin: origin, dest: d, mode: mode, good: g, smuggling: smuggling, lengthKm: km, transit: transit, escort: escort)
        let t = est.taxes
        return VStack(alignment: .leading, spacing: 8) {
            label(mode == .land ? LS("预计（陆运沿边境走，每过一国多一道关卡）") : LS("预计（海运距离按估算，开通后按真实航道计算）"))
            if mode == .land {
                Label(LD(transit.isEmpty ? LS("两国直接接壤，不用过境") : LS("途经 {0}，过境 {1} 次", transit.map { LD(e.name($0)) }.joined(separator: " → "), transit.count)),
                      systemImage: "road.lanes").font(.caption).glassText(GameColor.sky)
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                GridRow { kv(LS("每趟收入"), Money.format(est.revenue)); kv(LS("每趟运费"), Money.format(est.tripCost)) }
                GridRow { kv(smuggling ? LS("被查扣概率") : LS("关税"), smuggling ? "\(Int(est.seizure * 100))%" : "\(Int(est.tariffRate * 100))%"); kv(LS("往返"), LS("{0} 天", Int(est.roundTripDays.rounded()))) }
                GridRow { kv(LS("预计每天利润"), Money.format(est.perDay), est.perDay > 0 ? GameColor.mint : GameColor.coral); kv(LS("距离"), LS("约 {0} 公里", Int(km))) }
            }
            if let t {
                GlassDivider()
                Text(LD(smuggling ? LS("走私省下的税（按货值）") : LS("要交的税费（按货值）"))).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                HStack(spacing: 0) {
                    kv(LS("国税"), pct(t.national)); kv(LS("省税"), pct(t.province)); kv(LS("市税"), pct(t.city)); kv(LS("灰色规费"), pct(t.informal))
                }
                HStack(spacing: 0) {
                    kv(mode == .land ? LS("过路费") : mode == .sea ? LS("运河费") : LS("机场费"), mode == .sea ? (t.canal > 0 ? pct(t.canal) : LS("开通后按航道算")) : pct(t.feesTotal))
                    kv(LS("劫货/战火"), est.loss > 0 ? "\(Int((est.loss * 100).rounded()))%" : LS("很低"), est.loss > 0.05 ? GameColor.coral : .white)
                    kv(LS("护航费"), est.escortCost > 0 ? Money.format(est.escortCost) : LS("无"))
                    if est.warPremium { kv(LS("战区"), LS("价格 ×{0}", String(format: "%.1f", e.exDef.warZone.priceMult)), GameColor.amber) }
                }
            }
        }
        .sheetCard()
    }

    private func pct(_ v: Double) -> String { v < 0.0005 ? "0" : String(format: "%.1f%%", v * 100) }

    private func kv(_ k: String, _ v: String, _ c: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LD(k)).font(.caption2).glassText(.white.opacity(0.6))
            Text(LD(v)).font(.subheadline.weight(.semibold)).monospacedDigit().glassText(c)
        }
    }

    private func chip(_ title: String, selected: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LD(title)).font(.footnote.weight(.semibold)).lineLimit(1).glassText(selected ? tint : .white.opacity(0.85))
                .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: selected ? tint : nil, interactive: true)
    }
}

// MARK: 升级

struct UpgradesSheet: View {
    @ObservedObject var game: GameController

    var body: some View {
        ScrollView {
            if let e = game.engine {
                VStack(spacing: 14) {
                    SheetTitle(title: LS("升级"), subtitle: LS("影响力 {0}。各国渗透率达到 10%、30%、60%，以及点地图上的机会气泡，都能拿到影响力。买下来的升级还能一级级往上升，每条树另有没有上限的专精。", Int(e.state.influence)))
                    ForEach(["logistics", "network", "stealth"], id: \.self) { tree in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(LD(UpgradeDef.treeName(tree))).font(.headline).glassText(treeColor(tree))
                            masteryRow(e, tree)
                            GlassGroup(spacing: 8) {
                                VStack(spacing: 8) {
                                    ForEach(e.cfg.upgrades.filter { $0.tree == tree }) { u in card(e, u) }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
    }

    private func masteryRow(_ e: GameEngine, _ tree: String) -> some View {
        let lv = e.masteryLevel(tree)
        let reason = e.canMaster(tree)
        return HStack(spacing: 10) {
            Image(systemName: "star.leadinghalf.filled").font(.subheadline.weight(.bold)).glassText(treeColor(tree))
            VStack(alignment: .leading, spacing: 1) {
                Text(LS("专精 {0} 级", lv)).font(.subheadline.weight(.semibold)).glassText()
                Text(LD(lv == 0 ? LS("这条树所有效果每级再强 3%，没有上限") : LS("这条树的效果现在强了 {0}%", lv * 3)))
                    .font(.caption2).glassText(.white.opacity(0.7))
                if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
            }
            Spacer(minLength: 4)
            Button { game.act { _ = $0.master(tree) } } label: {
                Text(LS("升 {0}", e.masteryCost(tree))).font(.subheadline.weight(.bold)).monospacedDigit()
                    .glassText(reason == nil ? GameColor.amber : .white.opacity(0.5))
                    .padding(.horizontal, 14).padding(.vertical, 7).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: reason == nil ? GameColor.amber : nil, interactive: true)
            .disabled(reason != nil)
        }
        .padding(12)
        .gamePanel(18, tint: treeColor(tree).opacity(0.25))
    }

    private func treeColor(_ t: String) -> Color { t == "logistics" ? GameColor.mint : t == "network" ? .cyan : GameColor.purple }

    private func card(_ e: GameEngine, _ u: UpgradeDef) -> some View {
        let st = e.upgradeStatus(u)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: u.symbol).font(.title3).glassText(st.owned ? GameColor.mint : treeColor(u.tree))
                .frame(width: 42, height: 42).gameGlass(Circle(), tint: st.owned ? GameColor.mint : nil)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(LD(u.name)).font(.subheadline.weight(.semibold)).glassText()
                    if st.owned && e.maxLevel(u) > 1 {
                        Text(LS("{0}/{1} 级", e.level(u), e.maxLevel(u))).font(.caption2.weight(.bold)).monospacedDigit().glassText(GameColor.mint)
                    }
                }
                Text(LD(u.text)).font(.caption).glassText(.white.opacity(0.75))
                if st.owned && e.maxLevel(u) > 1 {
                    HStack(spacing: 3) {
                        ForEach(1...e.maxLevel(u), id: \.self) { i in
                            Capsule().fill(i <= e.level(u) ? GameColor.mint : .white.opacity(0.15)).frame(width: 14, height: 4)
                        }
                    }
                    Text(LD(e.level(u) >= e.maxLevel(u) ? LS("满级：效果是一级的 {0}%", Int((1 + 0.3 * Double(e.maxLevel(u) - 1)) * 100)) : LS("每升一级效果再加三成")))
                        .font(.caption2).glassText(.white.opacity(0.6))
                }
                if let r = st.reason, !st.owned { Text(LD(r)).font(.caption2).glassText(GameColor.amber) }
            }
            Spacer(minLength: 4)
            if st.owned {
                if e.level(u) < e.maxLevel(u) {
                    let ok = e.canLevelUp(u) == nil
                    Button { game.act { _ = $0.levelUp(u.id) } } label: {
                        Label("\(e.levelUpCost(u))", systemImage: "arrow.up").font(.subheadline.weight(.bold)).monospacedDigit()
                            .glassText(ok ? GameColor.mint : .white.opacity(0.5))
                            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(tint: ok ? GameColor.mint : nil, interactive: true)
                    .disabled(!ok)
                } else {
                    Image(systemName: "checkmark.seal.fill").glassText(GameColor.mint)
                }
            } else {
                Button { game.act { _ = $0.buy(u.id) } } label: {
                    Text("\(u.cost)").font(.subheadline.weight(.bold)).monospacedDigit().glassText(st.available ? GameColor.amber : .white.opacity(0.5))
                        .padding(.horizontal, 14).padding(.vertical, 7).contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
                .gameCapsule(tint: st.available ? GameColor.amber : nil, interactive: true)
                .disabled(!st.available)
            }
        }
        .padding(12)
        .gamePanel(18, tint: st.owned ? GameColor.mint : nil)
        .opacity(st.owned || st.available ? 1 : 0.7)
    }
}

// MARK: 灯塔

struct AgentSheet: View {
    @ObservedObject var game: GameController
    @State private var confirmDeath = false

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        SheetTitle(title: e.protagonist.title, subtitle: LS("隐匿身份的暗夜船长。被追捕时只能躲和跑。"))
                        profileCard(e)
                        huntCard(e)
                        identityCard(e)
                        safehouseCard(e)
                        heroCard(e)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
        .confirmationDialog(LS("伪造死亡现场？"), isPresented: $confirmDeath, titleVisibility: .visible) {
            Button(LS("伪造死亡"), role: .destructive) { game.act { _ = $0.fakeDeath() } }
            Button(LS("再想想"), role: .cancel) {}
        } message: {
            if let e = game.engine {
                Text(LS("会甩掉追捕，执法压力大降。代价：{0}的安全屋全部废弃，现金损失 {1}%，之后 {2} 天不能再用。", e.regionName(e.def(e.agent.location)?.region), Int(e.cfg.fakeDeath.cashLoss * 100), Int(e.cfg.fakeDeath.cooldownDays)))
            }
        }
    }

    private func profileCard(_ e: GameEngine) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: e.protagonist.symbol).font(.system(size: 26, weight: .bold)).glassText(GameColor.amber)
                .frame(width: 58, height: 58)
                .gameGlass(Circle(), tint: GameColor.amber)
            VStack(alignment: .leading, spacing: 6) {
                Text(LD(e.protagonist.bio)).font(.footnote).lineSpacing(2).glassText(.white.opacity(0.85))
                HStack(spacing: 6) {
                    pill(LS("藏身 {0}", LD(e.name(e.agent.location))), "mappin.and.ellipse", GameColor.amber)
                    pill(LS("假死 {0} 次", e.agent.fakeDeaths), "theatermasks.fill", .white)
                    pill(LS("脱身 {0} 次", e.agent.escapes), "figure.run", GameColor.mint)
                }
            }
        }
        .agentCard()
    }

    private func huntCard(_ e: GameEngine) -> some View {
        let a = e.agent
        return VStack(alignment: .leading, spacing: 10) {
            header(LS("追捕"), "scope", GameColor.coral)
            HStack(spacing: 6) {
                ForEach(e.cfg.hunt.levels) { lv in
                    let on = a.huntLevel >= lv.level && lv.level > 0
                    let current = a.huntLevel == lv.level
                    VStack(spacing: 3) {
                        Image(systemName: lv.symbol).font(.system(size: 14, weight: .semibold))
                        Text(LD(lv.name)).font(.caption2.weight(current ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .glassText(on ? huntColor(lv.level) : .white.opacity(current ? 0.9 : 0.45))
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .gamePanel(14, tint: current ? huntColor(lv.level) : nil)
                }
            }
            if let margin = e.huntMarginKm {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(LS("离包围圈边缘")).font(.caption).glassText(.white.opacity(0.75))
                        Spacer()
                        Text(LS("{0} 公里 · 每天收紧 {1} 公里", Int(margin), Int(e.huntShrinkPerDay))).font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.coral)
                    }
                    GlassMeter(value: min(1, margin / e.cfg.hunt.startRadiusKm), color: GameColor.coral, height: 8)
                    if let d = e.daysUntilCaptured {
                        Text(LS("按现在的速度，大约 {0} 天后收拢。转移到圈外的安全屋、换身份、盟友报信都能撑开包围圈。", d)).font(.caption2).glassText(.white.opacity(0.7))
                    }
                }
            } else {
                Text(LD(a.huntLevel == 0 ? LS("现在没人在追灯塔。走私被查扣、联合执法升高都会引来追捕。") : LS("海关在留意灯塔，但还没有锁定位置。联合执法到 {0}% 时，情报机构会画出包围圈。", Int(e.cfg.huntLevel(2).enforcement))))
                    .font(.caption).glassText(.white.opacity(0.75))
            }
            actionButton(e.canFakeDeath == nil ? LS("伪造死亡现场") : LS("伪造死亡现场（{0}）", e.canFakeDeath!), "theatermasks.fill",
                         tint: GameColor.coral, enabled: e.canFakeDeath == nil) { confirmDeath = true }
        }
        .agentCard(tint: a.huntLevel >= 2 ? GameColor.coral : nil)
    }

    private func identityCard(_ e: GameEngine) -> some View {
        let a = e.agent
        return VStack(alignment: .leading, spacing: 10) {
            header(LS("掩护身份"), "person.text.rectangle", .cyan)
            HStack {
                Text(LD(e.identityDef.map { LS("现在是{0}", $0.name) } ?? LS("身份已暴露，到安全屋换一个"))).font(.subheadline.weight(.semibold))
                    .glassText(e.identityDef == nil ? GameColor.coral : .white)
                Spacer()
                Text(LS("暴露度 {0}", Int(a.exposure))).font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.alert(a.exposure))
            }
            GlassMeter(value: a.exposure / 100, color: GameColor.alert(a.exposure), height: 7)
            ForEach(e.cfg.identities) { idf in
                let reason = e.canSwitchIdentity(to: idf.id)
                let current = a.identity == idf.id
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: idf.symbol).font(.system(size: 15, weight: .semibold)).glassText(current ? GameColor.mint : .cyan)
                        .frame(width: 36, height: 36).gameGlass(Circle(), tint: current ? GameColor.mint : nil)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LD(idf.name)).font(.footnote.weight(.semibold)).glassText()
                        Text(LD(idf.text)).font(.caption2).glassText(.white.opacity(0.7))
                        if !current, let reason, !e.identityAvailable(idf.id) || reason != LS("要在安全屋里才能换身份") {
                            Text(LD(reason)).font(.caption2).glassText(GameColor.amber)
                        }
                    }
                    Spacer(minLength: 4)
                    if current {
                        Image(systemName: "checkmark.seal.fill").glassText(GameColor.mint)
                    } else {
                        Button {
                            if let reason { game.showToast(reason) } else { game.act { _ = $0.switchIdentity(to: idf.id) } }
                        } label: {
                            Text(LD(Money.format(idf.switchCost))).font(.caption.weight(.bold)).monospacedDigit()
                                .glassText(reason == nil ? GameColor.amber : .white.opacity(0.5))
                                .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: reason == nil ? GameColor.amber : nil, interactive: true)
                    }
                }
            }
        }
        .agentCard()
    }

    private func safehouseCard(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(LS("安全屋 {0}/{1}", e.state.safehouses.count, e.cfg.safehouse.maxCount), "house.fill", GameColor.purple)
            Text(LS("安全屋让附近的走私更难被查，也是转移、换身份和藏钱的地方。每间每天 {0} 维护费，也会慢慢引来当地注意。在地图上点一个渗透率 {1}% 以上的国家就能开新的。", Money.format(e.cfg.safehouse.upkeepPerDay), Int(e.cfg.safehouse.minPenetration * 100)))
                .font(.caption).glassText(.white.opacity(0.75))
            ForEach(e.state.safehouses) { h in
                let here = e.agent.location == h.country
                let alert = e.cstate(h.country)?.alert ?? 0
                HStack(spacing: 10) {
                    Image(systemName: here ? "light.beacon.max.fill" : "house.fill").font(.system(size: 13, weight: .bold))
                        .glassText(here ? GameColor.amber : GameColor.purple)
                        .frame(width: 32, height: 32).gameGlass(Circle(), tint: here ? GameColor.amber : GameColor.purple)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(LD(e.name(h.country))).font(.footnote.weight(.semibold)).glassText()
                        Text(LS("警觉 {0} · 藏款 {1}", Int(alert), Money.format(h.stash))).font(.caption2).monospacedDigit().glassText(GameColor.alert(alert))
                    }
                    Spacer(minLength: 4)
                    miniButton(LS("藏钱"), enabled: e.state.cash > 1) {
                        game.act { $0.stash(h.country, amount: max(1, ($0.state.cash * 0.25).rounded())) }
                    }
                    if h.stash > 0 {
                        miniButton(LS("取出"), enabled: true) { game.act { $0.stash(h.country, amount: -h.stash) } }
                    }
                    if !here {
                        let reason = e.canMove(to: h.country)
                        miniButton(LS("转移"), enabled: reason == nil, tint: GameColor.purple) {
                            if let reason { game.showToast(reason) } else { game.act { _ = $0.moveAgent(to: h.country) } }
                        }
                    }
                }
            }
        }
        .agentCard(tint: GameColor.purple)
    }

    private func heroCard(_ e: GameEngine) -> some View {
        let a = e.agent
        return VStack(alignment: .leading, spacing: 10) {
            header(LS("暗中行善"), "heart.circle.fill", GameColor.mint)
            HStack {
                Text(LS("民间声望")).font(.caption).glassText(.white.opacity(0.75))
                Spacer()
                Text("\(Int(a.reputation))").font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.mint)
            }
            GlassMeter(value: a.reputation / 100, color: GameColor.mint, height: 7)
            Text(LS("在地图上点一个国家，选「暗中资助」，或者在灾难发生时出手相救。声望越高，各国海关越手下留情；受助的国家会暗中帮灯塔通风报信，让包围圈收得更慢。"))
                .font(.caption).glassText(.white.opacity(0.75))
            if !a.allies.isEmpty {
                AllyChips(items: a.allies.map { LD(e.name($0)) })
            }
            Text(LS("善举 {0} 次 · 盟友 {1} 个", a.heroActs, a.allies.count)).font(.caption2).glassText(.white.opacity(0.6))
        }
        .agentCard(tint: GameColor.mint)
    }

    private func huntColor(_ l: Int) -> Color { l >= 3 ? GameColor.coral : l == 2 ? GameColor.amber : l == 1 ? .cyan : GameColor.mint }

    private func header(_ t: String, _ symbol: String, _ c: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).glassText(c)
            Text(LD(t)).font(.headline).glassText()
        }
    }

    private func pill(_ t: String, _ symbol: String, _ c: Color) -> some View {
        Label(LD(t), systemImage: symbol).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).glassText(c)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .gameCapsule()
    }

    private func actionButton(_ t: String, _ symbol: String, tint: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(LD(t), systemImage: symbol).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .glassText(enabled ? .white : .white.opacity(0.5))
                .frame(maxWidth: .infinity).padding(.vertical, 11).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: enabled ? tint : nil, interactive: true)
        .disabled(!enabled)
    }

    private func miniButton(_ t: String, enabled: Bool, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LD(t)).font(.caption.weight(.semibold)).glassText(enabled ? .white : .white.opacity(0.45))
                .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: enabled ? tint : nil, interactive: true)
    }
}

/// 一排会自动换行的玻璃小标签
struct AllyChips: View {
    let items: [String]
    var body: some View {
        let rows = stride(from: 0, to: items.count, by: 4).map { Array(items[$0..<min(items.count, $0 + 4)]) }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 6) {
                    ForEach(rows[r], id: \.self) { t in
                        Label(LD(t), systemImage: "hand.raised.fill").font(.caption2.weight(.semibold)).glassText(GameColor.mint)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .gameCapsule(tint: GameColor.mint)
                    }
                }
            }
        }
    }
}

private extension View {
    func agentCard(tint: Color? = nil) -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22, tint: tint)
    }
}

// MARK: 世界

struct WorldSheet: View {
    @ObservedObject var game: GameController

    var body: some View {
        ScrollView {
            if let e = game.engine {
                let rows = e.world.countries.indices
                    .filter { e.state.countries[$0].penetration > 0.001 || e.state.countries[$0].alert > 1 }
                    .sorted { e.state.countries[$0].penetration > e.state.countries[$1].penetration }
                VStack(spacing: 12) {
                    SheetTitle(title: LS("世界"), subtitle: e.state.isEndless
                        ? LS("无限模式 · 进入 {0} 国 · 分部 {1} · 身家 {2} · 压力 ×{3}", e.countriesEntered, e.countriesAtTarget, Money.format(e.netWorth), String(format: "%.1f", e.pressureScale))
                        : LS("进入 {0} 国 · 分部 {1}/{2} · 身家 {3}/{4}", e.countriesEntered, e.countriesAtTarget, e.difficulty.targetCountries, Money.format(e.netWorth), Money.format(e.difficulty.targetNetWorth)))
                    if e.isSpaceGame { AnyView(SpaceGoalCard(e: e)) } else if e.isRiftGame { AnyView(RiftGoalCard(e: e)) } else { AnyView(goalCard(e)) }
                    VStack(spacing: 0) {
                        ForEach(rows, id: \.self) { i in
                            let c = e.world.countries[i], s = e.state.countries[i]
                            Button {
                                game.selectedCountry = c.id
                            } label: {
                                HStack(spacing: 10) {
                                    Text(LD(c.name)).font(.subheadline.weight(.medium)).glassText().frame(width: 84, alignment: .leading)
                                    VStack(spacing: 4) {
                                        GlassMeter(value: s.penetration, color: GameColor.mint, height: 6)
                                        GlassMeter(value: s.alert / 100, color: GameColor.alert(s.alert), height: 4)
                                    }
                                    Text("\(Int(s.penetration * 100))%").font(.caption.bold()).monospacedDigit().glassText(GameColor.mint).frame(width: 36, alignment: .trailing)
                                }
                                .padding(.vertical, 8).contentShape(Rectangle())
                            }
                            .buttonStyle(GlassPressStyle())
                            GlassDivider()
                        }
                    }
                    .sheetCard()
                    HStack(spacing: 14) {
                        HStack(spacing: 5) { GlassDot(color: GameColor.mint, size: 8); Text(LS("渗透")).font(.caption2).glassText() }
                        HStack(spacing: 5) { GlassDot(color: GameColor.amber, size: 8); Text(LS("警觉")).font(.caption2).glassText() }
                        HStack(spacing: 5) { GlassDot(color: GameColor.purple, size: 8); Text(LS("走私航线")).font(.caption2).glassText() }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8).gameCapsule()
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
    }

    private func goalCard(_ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(LS("胜利目标")).font(.headline).glassText()
            HStack { Text(LS("身家")).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(Money.format(e.netWorth)) / \(Money.format(e.difficulty.targetNetWorth))").font(.caption.bold()).monospacedDigit().glassText(GameColor.mint) }
            GlassMeter(value: e.netWorth / e.difficulty.targetNetWorth, color: GameColor.mint)
            HStack { Text(LS("渗透率 ≥ 30% 的国家")).font(.caption).glassText(.white.opacity(0.7)); Spacer(); Text("\(e.countriesAtTarget) / \(e.difficulty.targetCountries)").font(.caption.bold()).monospacedDigit().glassText(GameColor.mint) }
            GlassMeter(value: Double(e.countriesAtTarget) / Double(e.difficulty.targetCountries), color: GameColor.mint)
            Text(LS("失败条件：全球联合执法到 100%、资金连续 30 天为负，或总部所在国警觉到顶。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: GameColor.mint)
    }
}

// MARK: 情报

struct IntelSheet: View {
    @ObservedObject var game: GameController
    let open: (GameSheet) -> Void

    var body: some View {
        ScrollView {
            if let e = game.engine {
                VStack(spacing: 12) {
                    SheetTitle(title: LS("情报"), subtitle: LS("正在发生的事和最近的新闻"))
                    if !e.state.effects.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(LS("正在发生")).font(.headline).glassText()
                            ForEach(e.state.effects) { ef in
                                HStack {
                                    GlassDot(color: GameColor.amber, size: 8)
                                    Text(LD(ef.title)).font(.subheadline).glassText()
                                    Spacer()
                                    Text(LS("还剩 {0} 天", max(0, Int(ef.endsDay - e.state.day)))).font(.caption).monospacedDigit().glassText(.white.opacity(0.7))
                                }
                            }
                        }
                        .sheetCard(tint: GameColor.amber)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(e.state.news.reversed()) { n in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(n.day)").font(.caption2.weight(.bold)).monospacedDigit().glassText(.white.opacity(0.5)).frame(width: 30, alignment: .trailing)
                                GlassDot(color: color(n.tone), size: 7).padding(.top, 4)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(LD(n.text)).font(.footnote).glassText()
                                    if let cid = n.concept, let c = Concept.with(id: cid) {
                                        Button { open(.concept(cid)) } label: {
                                            Text(LS("经济学小卡：{0}", c.term)).font(.caption2.weight(.semibold)).glassText(.cyan)
                                                .padding(.horizontal, 10).padding(.vertical, 4).contentShape(Capsule())
                                        }
                                        .buttonStyle(GlassPressStyle())
                                        .gameCapsule(tint: .cyan, interactive: true)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 7)
                            GlassDivider()
                        }
                    }
                    .sheetCard()
                    Button { open(.howTo) } label: {
                        Label(LS("怎么玩"), systemImage: "questionmark.circle").font(.subheadline.weight(.semibold)).glassText()
                            .frame(maxWidth: .infinity).padding(.vertical, 12).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(interactive: true)
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
    }

    private func color(_ t: NewsItem.Tone) -> Color {
        switch t { case .good: return GameColor.mint; case .bad: return GameColor.coral; case .warn: return GameColor.amber; case .info: return .white.opacity(0.7) }
    }
}

// MARK: 经济学小卡

struct ConceptSheet: View {
    let conceptID: String
    var body: some View {
        NavigationStack {
            if let c = Concept.with(id: conceptID) {
                ConceptDetailView(concept: c).economyScreen()
            } else {
                Text(LS("没有找到这张卡片"))
            }
        }
    }
}

// MARK: 怎么玩

struct HowToPlayView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                section(LS("目标"), LS("经营一家跨国贸易公司。让身家达到目标，同时在足够多的国家把渗透率做到 30% 以上。"), "flag.checkered", GameColor.mint)
                section(LS("开航线"), LS("从总部或分部出发，选目的地、运输方式、货物，以及合规还是走私。海运慢但量大；空运快但运费高，适合贵重的货；陆运沿陆地边境走，最便宜，但每过一个国家都有一道关卡。"), "point.topleft.down.to.point.bottomright.curvepath", GameColor.mint)
                section(LS("离线地图"), LS("苹果不让别的 app 下载它的离线地图，所以《暗流》有两招：联网时自动拍下你据点所在街区和常走航线的苹果地图；也可以在「离线地图」里按城市下载开源的 OpenStreetMap 街道图，每次一个城市、不超过 50 MB。断网时，追击画面会先用离线街道图，其次用街区快照，都没有就画示意图。"), "map.fill", GameColor.mint)
                section(LS("AI 旁观和干预"), LS("AI 旁观模式里，灯塔和对手集团都由 AI 经营，所有面板都能点开看，动手的按钮不起作用。开局可以选纯旁观、适度或较多：有干预点的话，就能举报某个集团、给它送钱或情报、让某国海关突袭，或者让某国临时加税、减税。干预点用完会慢慢恢复。"), "hand.point.up.left.fill", GameColor.amber)
                section(LS("时间和画面"), LS("顶部可以暂停，或者在 ×1、×2、×4、×8 之间切换速度。打开面板和菜单时时间会停。菜单里能切换「画面」：流畅、均衡、省电，手机变热时会自动省电；也能在苹果 3D 卫星图和离线地球之间切换。"), "timer", .cyan)
                section(LS("渗透和扩散"), LS("货送到一个国家，你在那里的渗透率就会上升，并且像传染一样自己慢慢长大，还会越过陆地边境、借航空枢纽跳到远方。渗透率到 30% 的国家成为分部，可以从那里开新航线。"), "circle.hexagongrid", .cyan)
                section(LS("走私和警觉"), LS("走私不交关税，赚得更多，但海关可能查扣你的货，目的国警觉会上升。太多国家警觉太高，全球联合执法进度就会上涨，到 100% 游戏失败。"), "eye", GameColor.purple)
                section(LS("当地监管"), LS("每个国家都有警察、海关、税务、情报四个部门，各分 5 级。你在一个国家走私越多、越显眼，那里的监管就越严：查扣更多、税更重、扩散更慢、追捕更紧。点国家面板里的部门胶囊，可以花影响力疏通，降一级。"), "shield.lefthalf.filled", GameColor.coral)
                section(LS("地方政府的要求"), LS("地方政府会突然加征关税、核查身份、查账、冻结账户、逐箱验货等等。每张要求卡都有好几种应对：照办、花钱摆平、换身份、躲进安全屋、找朋友疏通，或者干脆撤出，代价各不相同。"), "building.columns", GameColor.amber)
                section(LS("影响力和升级"), LS("渗透里程碑和地图上闪光的机会气泡会给你影响力，用来买物流、渠道、隐蔽与合规三类升级。「全面合规」和「影子船队」只能二选一。"), "sparkles", GameColor.amber)
                section(LS("主角灯塔"), LS("你扮演代号「灯塔」的神秘人，没人知道灯塔的真面目。点顶部的灯塔胶囊查看追捕、身份、安全屋和声望。"), "light.beacon.max.fill", GameColor.amber)
                section(LS("安全屋"), LS("每座城市都能开好几间安全屋，它们落在地图的真实街区上。附近的走私更难被查，还能在里面藏钱、换身份、躲藏。安全屋越多，网络越难被一锅端，但每一间都会慢慢引来当地注意。"), "house.fill", GameColor.purple)
                section(LS("城市设施"), LS("在国家面板里给城市建货仓、空壳公司、码头和转运站。货仓多赚一点，空壳公司帮你洗钱，码头和转运站让这座城市的航线更便宜、更不容易被查。"), "shippingbox.fill", GameColor.amber)
                section(LS("街头追击"), LS("安全屋被盯上时，镜头会拉到那座城市的苹果 3D 街道上。几条出城路线各有风险和路障，主路快但显眼，小路慢但安全。倒计时结束前选一条，灯塔就往那边跑。离线或省电模式下会换成示意图。"), "car.side.fill", GameColor.coral)
                section(LS("代理人"), LS("在「帝国」面板里招募代理人：金融、黑客、海关、外交各有专长。派他们去洗钱、偷情报、打点海关或开新分部。忠诚度太低的人可能出卖你，记得给他们加薪。"), "person.3.fill", .cyan)
                section(LS("股市"), LS("「帝国」面板里有几个按真实经济增长走的指数。可以买入，也可以做空对手集团所在的市场，还能把赃款绕道股市洗白，降低执法压力。"), "chart.line.uptrend.xyaxis", GameColor.mint)
                section(LS("商战"), LS("地图上有几个 AI 贸易集团在抢市场，旗子标出它们的总部。你可以打价格战、举报它们、结盟，或者在实力够强时直接收购。它们也会反击你，抢先达到目标的集团会赢。"), "flag.2.crossed.fill", GameColor.coral)
                section(LS("AI 旁观"), LS("新游戏里选「AI 旁观」，灯塔和四个对手集团全部交给 AI，你只看它们互相厮杀。顶部会显示实时排名，可以随时加速或暂停。"), "eye.circle.fill", GameColor.purple)
                section(LS("国税、省税、市税"), LS("每批货要交三层税：国家关税、省税和市税，还有过路费、运河费和机场费。自由港的国税减半。三层叠起来很重，这正是走私和自由贸易的价值所在。新航线的估算卡会把每一层列出来。"), "building.columns.fill", GameColor.amber)
                section(LS("腐败和打点"), LS("每个国家都有腐败程度。腐败越重，打点海关越便宜、疏通监管越省力，灰色规费也越多。打点有可能撞上钓鱼执法，派一名魅力特工驻在当地能降低风险。"), "banknote.fill", GameColor.purple)
                section(LS("护航"), LS("海盗盯着马六甲、亚丁湾和几内亚湾，战区里有炮火。开航线时可以请海军护航、武装车队或隐蔽小船队。护航按货值收费，能大幅降低被劫的机会，有的还能少被查扣。"), "shield.checkered", GameColor.sky)
                section(LS("战区"), LS("战争会在一些国家爆发一段时间。送到战区的货能卖高价，但每趟都可能被炮火吞掉。地图上的火焰标出战区，「帝国 · 江湖」里能看到它们什么时候结束。"), "flame.fill", GameColor.coral)
                section(LS("地方势力和政府合作"), LS("在国家面板里可以请地方势力保护：少被查扣、少被劫，追捕时有人帮你掩护，但他们也可能暴露。也可以和当地政府部门签合作，合规货物的关税减半；如果你在那里走私太多，对方会翻脸。"), "person.2.badge.key.fill", GameColor.mint)
                section(LS("魅力特工和间谍"), LS("魅力特工靠交际手段策反当地官员，压低监管和警觉；间谍能渗透对手集团、做反侦察，让灯塔更难被包围。"), "eye.trianglebadge.exclamationmark", .cyan)
                section(LS("违禁品和全球通缉"), LS("违禁品要在「帝国 · 江湖」或新航线里专门解锁，只能走私，利润极高。每送到一批，当地经济和你的声望都会受损；只要被查到一次，就会被全球通缉：执法压力每天上涨，追捕至少二级，包围圈收得更快，这局很可能就输了。停掉违禁品航线后伪造死亡，或者撑过一段时间把执法压下去，才能撤销通缉。"), "exclamationmark.octagon.fill", GameColor.coral)
                section(LS("外星贸易"), LS("生意做大以后，南太平洋深处可能传来奇怪的信号。收到信号后可以发船过去交易，带回这颗星球上没有的东西，或者三倍的钱。"), "sparkles", GameColor.mint)
                section(LS("勋章墙"), LS("帝国、暗影、经济、英雄、传说五类，共 27 枚铜、银、金和隐藏勋章。勋章只换外观、开局选项和难度，不影响平衡。开过作弊或旁观的局不算。拿到一枚传说勋章会解锁「噩梦」难度。"), "medal.fill", GameColor.amber)
                section(LS("追捕和包围圈"), LS("联合执法升高，追捕会从海关盯梢升级到情报机构追查，再到军队围捕。情报机构出手后，地球上会出现一个不断收紧的珊瑚色包围圈，收拢时灯塔就被捕了。灯塔不和任何人交手，只能转移到圈外的安全屋、换身份，或者伪造死亡。"), "scope", GameColor.coral)
                section(LS("伪造死亡"), LS("在被情报机构或军队追捕时，可以伪造一场沉船、爆炸或坠机。追捕立刻结束，执法压力大降，但这个地区的安全屋要全部放弃，还会损失一部分现金，而且很久不能再用。"), "theatermasks.fill", GameColor.coral)
                section(LS("多重身份"), LS("商人、船东、慈善家、收藏家、芯片工程师，每个身份都有自己的通关优势。被查扣和被追捕会让身份暴露度上升，到 100% 就必须到安全屋换一个。"), "person.text.rectangle", .cyan)
                section(LS("暗中行善"), LS("暗中资助一个国家，或者在地震、洪水、不公平的禁运发生时出手相救，能提升民间声望。声望越高，海关越手下留情；受助的国家会暗中给灯塔通风报信。"), "heart.circle.fill", GameColor.mint)
                section(LS("基地和头目"), LS("安全屋可以改建成基地，最高 5 级。每个基地要一个头目，从代理人里提拔或者在当地找人。头目用基地的金库在本国和邻国铺生意、结交人脉，按分成把钱交给你。做法分稳健、扩张、潜伏三种。拿得太多头目会不满，忠诚太低可能带着基地投奔对手；热度太高头目会被抓，人脉跟着暴露；扩张到对手旁边会抢地盘。AI 商会也有自己的基地。"), "house.lodge.fill", GameColor.amber)
                section(LS("事件"), LS("运河受阻、边境关闭、货币暴跌、贸易战、经济衰退……每个事件都附了一张经济学小卡，能直接跳到学堂里的概念解释。"), "newspaper", GameColor.amber)
                section(LS("无限模式"), LS("开局时选「无限模式」就没有终点，压力会越来越大，看你能撑多少天。赢下一局后也可以选择接着玩下去。"), "infinity", GameColor.purple)
                section(LS("说明"), LS("游戏里的走私主要是普通商品的关税和出口管制，用来体验贸易政策怎样影响商业决策。违禁品只是一个抽象的高风险选项，游戏不描述任何使用或制作细节，并且用最严厉的惩罚来体现它对社会的伤害。灯塔和所有角色都是原创虚构的。国家的经济数据来自世界银行，关税和海关数值是近似值。"), "info.circle", .white)
            }
            .padding(16)
        }
        .navigationTitle(LS("怎么玩"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ t: String, _ body: String, _ symbol: String, _ c: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).glassText(c).frame(width: 40, height: 40).gameGlass(Circle(), tint: c)
            VStack(alignment: .leading, spacing: 4) {
                Text(LD(t)).font(.headline).glassText()
                Text(LD(body)).font(.subheadline).lineSpacing(3).glassText(.white.opacity(0.85))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gamePanel(20)
    }
}


// MARK: - 作弊

struct CheatSheet: View {
    @ObservedObject var game: GameController

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        SheetTitle(title: LS("作弊"), subtitle: LS("随便试。用过作弊的这一局不进排行榜。"))
                        VStack(spacing: 0) {
                            ForEach(GameEngine.Cheat.allCases) { c in
                                Button {
                                    game.mutate { $0.applyCheat(c) }
                                    game.showToast(c == .invincible ? ((game.engine?.state.invincible ?? false) ? LS("灯塔无敌：开") : LS("灯塔无敌：关")) : c.title)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: c.symbol).font(.body.weight(.semibold)).glassText(GameColor.amber)
                                            .frame(width: 34, height: 34).gameGlass(Circle(), tint: GameColor.amber)
                                        Text(LD(c.title)).font(.subheadline.weight(.semibold)).glassText()
                                        Spacer()
                                        if c == .invincible {
                                            Text(LD(e.state.invincible == true ? LS("开") : LS("关"))).font(.caption.weight(.bold))
                                                .glassText(e.state.invincible == true ? GameColor.mint : .white.opacity(0.6))
                                                .padding(.horizontal, 10).padding(.vertical, 4)
                                                .gameCapsule(tint: e.state.invincible == true ? GameColor.mint : nil)
                                        } else {
                                            Image(systemName: "plus.circle").glassText(.white.opacity(0.6))
                                        }
                                    }
                                    .padding(.vertical, 8).contentShape(Rectangle())
                                }
                                .buttonStyle(GlassPressStyle())
                                if c != GameEngine.Cheat.allCases.last { GlassDivider() }
                            }
                        }
                        .padding(14).gamePanel(22)
                        if e.state.cheated == true {
                            Label(LS("这一局已经用过作弊"), systemImage: "wand.and.stars").font(.caption).glassText(GameColor.amber)
                                .padding(.horizontal, 12).padding(.vertical, 6).gameCapsule(tint: GameColor.amber)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
    }
}
