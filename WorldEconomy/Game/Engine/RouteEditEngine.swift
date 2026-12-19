import Foundation

// MARK: - 1.9 调整航线
// 点一条航线就能改它：换出发地、目的地、运输方式、货物、报关方式和护航。
// 改货物和报关方式很便宜；改起点、终点或运输方式等于重新规划路线，要付一笔改线费，
// 但送达次数、累计利润这些记录都留着。

extension GameEngine {

    /// 改动会不会让路线重算
    func editNeedsReroute(_ r: RouteState, origin: String, dest: String, mode: TransportMode) -> Bool {
        r.origin != origin || r.dest != dest || r.mode != mode
    }

    /// 改这条航线要花多少钱
    func editCost(_ r: RouteState, origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool) -> Double {
        if editNeedsReroute(r, origin: origin, dest: dest, mode: mode) {
            return (cfg.vehicle(mode).openCost * (1 + 0.15 * Double(max(0, state.routes.count - 1))) * 0.5).rounded()
        }
        if r.goodID != goodID { return max(2, (cfg.vehicle(mode).openCost * 0.15).rounded()) }
        return 0
    }

    func canEditRoute(_ id: Int, origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool) -> String? {
        if state.outcome.isOver { return LS("这局已经结束了") }
        guard let r = state.routes.first(where: { $0.id == id }) else { return LS("这条航线已经不在了") }
        if r.origin == origin && r.dest == dest && r.mode == mode && r.goodID == goodID && r.smuggling == smuggling { return LS("没有改动") }
        if origin == dest { return LS("出发地和目的地不能是同一个国家") }
        if origin != r.origin && !isBranch(origin) { return LS("只能从总部或渗透率达到 30% 的分部出发") }
        if !state.unlockedGoods.contains(goodID) { return LS("这种货还没解锁") }
        if goodID == exDef.contraband.goodID && !smuggling { return LS("违禁品只能走私") }
        if smuggling && !smugglingAllowed { return LS("你选了全面合规，不能再走私") }
        if mode == .sea && (def(origin)?.port == nil || def(dest)?.port == nil) { return LS("内陆国家没有港口，只能空运或陆运") }
        if mode == .land && landPath(from: origin, to: dest) == nil { return LS("两国之间没有陆路相通（最多穿过 5 个国家）") }
        if state.routes.contains(where: { $0.id != id && $0.origin == origin && $0.dest == dest && $0.mode == mode && $0.goodID == goodID }) { return LS("已经有一条一样的航线了") }
        let cost = editCost(r, origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling)
        if state.cash < cost { return LS("资金不够，改这条航线要 {0}", Money.format(cost)) }
        return nil
    }

    /// 掉个头：目的地也是分部时才行
    func canReverseRoute(_ id: Int) -> String? {
        guard let r = state.routes.first(where: { $0.id == id }) else { return LS("这条航线已经不在了") }
        if !isBranch(r.dest) { return LS("{0}还不是分部，货不能从那里出发", name(r.dest)) }
        return canEditRoute(id, origin: r.dest, dest: r.origin, mode: r.mode, goodID: r.goodID, smuggling: r.smuggling)
    }

    /// 改航线。改了起点、终点或运输方式时，海运要传算好的航道
    @discardableResult
    mutating func editRoute(_ id: Int, origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool,
                            seaPath: [GeoPoint]?, closed: Set<String>, chokepoints: Set<String>) -> String? {
        if let err = canEditRoute(id, origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling) { return err }
        guard let i = state.routes.firstIndex(where: { $0.id == id }) else { return LS("这条航线已经不在了") }
        let old = state.routes[i]
        let cost = editCost(old, origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling)
        var r = old
        if editNeedsReroute(old, origin: origin, dest: dest, mode: mode) {
            guard let o = def(origin), let d = def(dest) else { return LS("找不到这个国家") }
            var path: [GeoPoint]
            var transit: [String]? = nil
            if mode == .sea {
                guard let sp = seaPath, let op = o.port, let dp = d.port else { return LS("找不到海上航线") }
                path = densify([op.point] + sp + [dp.point], maxStepDeg: 1.0)
            } else if mode == .land {
                guard let via = landPath(from: origin, to: dest) else { return LS("两国之间没有陆路相通") }
                transit = via
                path = densify(landPoints(origin: origin, dest: dest, transit: via), maxStepDeg: 0.8)
            } else {
                let km = Geo.distanceKm(o.airport, d.airport)
                path = Geo.greatCircle(o.airport, d.airport, steps: max(8, Int(km / 250)))
            }
            r.origin = origin
            r.dest = dest
            r.mode = mode
            r.path = path
            r.lengthKm = Geo.pathLengthKm(path)
            r.transit = transit
            r.chokepoints = Array(chokepoints)
            r.closedAtCompute = Array(closed)
            r.needsReroute = false
            r.progress = 0
            r.outbound = true
            r.openCost += cost
            if let x = r.escort, exDef.escort(x)?.modes.contains(mode) != true { r.escort = nil }
        }
        r.goodID = goodID
        r.smuggling = smuggling
        r.lastResult = LS("刚调整过")
        state.routes[i] = r
        state.cash -= cost
        if goodID == exDef.contraband.goodID { state.ex.touchedContraband = true }
        let g = cfg.good(goodID)?.name ?? goodID
        news(LS("调整航线：{0} → {1}，{2}{3}{4}{5}", name(origin), name(dest), mode.name, g, smuggling ? LS("（走私）") : "", cost > 0 ? LS("，花了 {0}", Money.format(cost)) : ""), .info)
        return nil
    }
}

// MARK: - 1.9 AI 代管
// 玩家模式里也能把集团交给 AI 打理一阵：选好它管哪些事，随时接回来。
// 代管期间新解锁的成就不记，结算时会写明代管了几天。

struct AutoManage: Codable, Hashable {
    var on = false
    var scope: [String] = AutoManage.defaultScope
    var days = 0
    var since: Int? = nil

    struct Area: Identifiable {
        let id: String
        let name: String
        let symbol: String
        let detail: String
    }

    static let areas: [Area] = [
        Area(id: "events", name: LS("事件抉择"), symbol: "exclamationmark.bubble.fill", detail: LS("政府要求、突发事件，挑一个能选的")),
        Area(id: "chase", name: LS("街头追击"), symbol: "figure.run", detail: LS("替灯塔挑风险最低的逃跑路线")),
        Area(id: "routes", name: LS("开航线和护航"), symbol: "point.topleft.down.to.point.bottomright.curvepath", detail: LS("每天最多开一条，危险的航线配护航")),
        Area(id: "growth", name: LS("升级和据点"), symbol: "sparkles", detail: LS("买升级、建安全屋、设施和基地，管头目，收影响力，打点监管")),
        Area(id: "agent", name: LS("灯塔脱身"), symbol: "figure.walk.motion", detail: LS("包围圈快收紧时转移或假死")),
        Area(id: "operatives", name: LS("代理人"), symbol: "person.3.fill", detail: LS("招人、派任务、给不满的人加薪")),
        Area(id: "market", name: LS("股市和商战"), symbol: "chart.line.uptrend.xyaxis", detail: LS("洗钱、买指数、还击和结盟")),
        Area(id: "nation", name: LS("建国和国家"), symbol: "flag.fill", detail: LS("条件够了就建国，之后管预算、国债、产业园和安保")),
        // 1.17：太空篇、多重宇宙篇也能交给 AI，一直玩到通关
        Area(id: "chapters", name: LS("太空篇和多重宇宙篇"), symbol: "airplane.departure", detail: LS("发货、建前哨和锚点、星球建国、签协定、和日冕族交换")),
    ]

    static let defaultScope = ["events", "chase", "routes", "growth", "agent", "operatives", "market", "chapters"]
}

extension GameEngine {
    var autoManage: AutoManage { state.autoManage ?? AutoManage() }
    var isAutoManaged: Bool { !state.isSpectator && (state.autoManage?.on ?? false) }

    /// AI 有没有在管这件事（旁观模式里什么都管）
    func autoHandles(_ area: String) -> Bool {
        if state.isSpectator { return true }
        guard let a = state.autoManage, a.on else { return false }
        return a.scope.contains(area)
    }

    mutating func setAutoManage(_ on: Bool) {
        guard !state.isSpectator else { return }
        var a = autoManage
        guard a.on != on else { return }
        a.on = on
        a.since = on ? state.dayInt : nil
        state.autoManage = a
        news(on ? LS("AI 开始代管你的集团") : LS("你接回了集团，AI 代管了 {0} 天", a.days), .info)
    }

    mutating func setAutoScope(_ area: String, _ on: Bool) {
        var a = autoManage
        a.scope.removeAll { $0 == area }
        if on { a.scope.append(area) }
        state.autoManage = a
    }
}
