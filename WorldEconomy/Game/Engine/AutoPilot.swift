import Foundation

// MARK: - 自动经营
// 旁观模式里替你的集团做决定，平衡测试也用它跑很多局。
// 海运要先算航道（比较慢），所以开海运航线时只返回一个请求，由调用方去算路再开。

struct SeaRequest {
    let origin: String
    let dest: String
    let goodID: String
    let smuggling: Bool
}

struct AutoPilot {
    var rng: SeededRNG
    /// 每天最多做几件事，旁观时看得清楚一些
    var lastDay = -1
    /// 平衡测试用：让 AI 也碰违禁品，看看全球通缉有多致命
    var contraband = false

    init(seed: UInt64) { rng = SeededRNG(seed: seed) }

    private mutating func pick<T>(_ a: [T]) -> T? { a.isEmpty ? nil : a[rng.int(a.count)] }

    /// 做一天的决定。返回一个要开的海运航线（可选）
    mutating func act(_ e: inout GameEngine) -> SeaRequest? {
        // 事件：随机挑一个能选的
        if e.autoHandles("events"), let p = e.state.pending {
            let ok = p.choices.indices.filter { e.choiceBlockReason(p.choices[$0], in: p) == nil }
            // 1.18：国家违约、投票、拍卖按稳妥的方式选
            e.resolvePending(choice: e.autoNationChoice(p) ?? (ok.isEmpty ? nil : ok[rng.int(ok.count)]))
            if e.state.pending != nil { e.state.pending = nil }
        }
        // 街头追击：挑风险最低的路线
        if e.state.chase != nil && e.autoHandles("chase") {
            if e.state.chase?.result == nil {
                let c = e.safestChaseChoice()
                e.resolveChase(exitID: c.exitID, detour: c.detour)
            }
            e.endChase()
        }
        guard e.state.dayInt != lastDay else { return nil }
        lastDay = e.state.dayInt
        // 1.9：玩家模式的 AI 代管，记下代管了几天
        if e.isAutoManaged, var a = e.state.autoManage { a.days += 1; e.state.autoManage = a }
        let routesOn = e.autoHandles("routes"), growth = e.autoHandles("growth"), agentOn = e.autoHandles("agent")
        let opsOn = e.autoHandles("operatives"), marketOn = e.autoHandles("market"), nationOn = e.autoHandles("nation")
        // 1.9：旁观时暗流 AI 的强度——档位低的常常发呆
        if e.state.isSpectator, let lv = e.pilotLevelDef, rng.double() < lv.pilotSkip { return nil }
        var sea: SeaRequest? = nil
        // 1.17：玩家交给 AI 代管时要能通关，全球执法压力高了就收手（旁观的 AI 照旧敢冒险）
        let careful = e.isAutoManaged && !e.state.isSpectator
        let heat = careful ? e.state.enforcement : 0
        if routesOn, heat > 72, lastDay % 2 == 0 {
            let hot = e.state.routes.filter { $0.smuggling && $0.goodID != e.exDef.contraband.goodID }
                .max { (e.cstate($0.dest)?.alert ?? 0) < (e.cstate($1.dest)?.alert ?? 0) }
            if let r = hot { e.setSmuggling(r.id, false) }
        }

        if growth { for b in e.state.bubbles { _ = e.collectBubble(b.id) } }
        // 1.11：库存放久了或快过期就处理掉，违禁品销毁
        if routesOn, lastDay % 3 == 0 { e.autoHandleStock() }
        // 1.12：基地和头目
        if growth, lastDay % 2 == 0 { e.autoManageBases() }
        // 1.9：条件够了就建国，之后隔一阵管一下
        if nationOn {
            if e.myNation == nil { if e.state.dayInt % 15 == 0 { e.autoFoundNation() } }
            else { e.autoManageNation(Int(rng.next() % 1000)) }
        }
        // 1.17：太空篇、多重宇宙篇的生意也交给 AI，一直做到通关
        if e.autoHandles("chapters") {
            if e.isSpaceGame { e.spaceAutoStep(smuggleEvery: heat > 55 ? 1_000_000 : 3) }
            if e.isRiftGame { e.riftAutoStep(chronoCap: heat > 75 ? 0 : (heat > 55 ? 40 : 72)) }
        }
        let ups = e.cfg.upgrades.filter { e.upgradeStatus($0).available && ($0.effects["noSmuggling"] ?? 0) == 0 }.sorted { $0.cost < $1.cost }
        if growth, let u = ups.first { _ = e.buy(u.id) }

        // 开航线：每天最多一条
        let origins = e.origins
        let served = Set(e.state.routes.map(\.dest))
        let targets = e.world.countries.filter { !served.contains($0.id) && !origins.contains($0.id) }.sorted { $0.gdp > $1.gdp }.prefix(25)
        if routesOn, e.state.routes.count < 40, e.state.cash > e.openCost(.sea) + 6, let d = pick(Array(targets)) {
            let o = pick(origins) ?? e.state.hq
            let goods = Array(e.state.unlockedGoods).sorted().filter { heat < 60 || $0 != e.exDef.contraband.goodID }
            let g = pick(goods) ?? "electronics"
            let smuggle = g == e.exDef.contraband.goodID || (heat < 60 && rng.next() % 2 == 0)
            let bothPorts = e.world.country(o)?.port != nil && d.port != nil
            if rng.next() % 3 == 0, e.landPath(from: o, to: d.id) != nil {
                _ = e.openRoute(origin: o, dest: d.id, mode: .land, goodID: g, smuggling: smuggle, seaPath: nil, closed: [], chokepoints: [])
            } else if bothPorts {
                sea = SeaRequest(origin: o, dest: d.id, goodID: g, smuggling: smuggle)
            } else if e.state.cash > e.openCost(.air) + 6 {
                _ = e.openRoute(origin: o, dest: d.id, mode: .air, goodID: g, smuggling: smuggle, seaPath: nil, closed: [], chokepoints: [])
            }
        }
        // 监管
        for (c, _) in e.oversightHotspots.prefix(3) where growth {
            for a in Agency.allCases where e.oversightLevel(c, a) >= 3 && e.canEase(c, a) == nil { _ = e.ease(c, a); break }
        }
        // 主角
        if agentOn, let d = e.daysUntilCaptured, d < (careful ? 45 : 25) {
            var spots = e.state.safehouses.filter { $0.country != e.state.agent.location }
            // 1.17：AI 代管时往离包围圈中心最远的安全屋跑，转移不了就假死
            if careful, let c = e.state.agent.huntCenter {
                spots.sort { Geo.distanceKm(c, e.housePoint($0)) > Geo.distanceKm(c, e.housePoint($1)) }
            }
            if let t = spots.first(where: { e.canMove(toHouse: $0.id) == nil }) { _ = e.moveAgent(toHouse: t.id) }
            else if e.canFakeDeath == nil && (!careful || d < 12) { _ = e.fakeDeath() }
        }
        if growth, e.state.cash > e.safehouseCost * 4, let c = origins.first(where: { e.canBuildSafehouse($0) == nil }) { e.buildSafehouse(c) }
        if growth, e.state.cash > 80, rng.next() % 20 == 0, let c = pick(e.world.countries), e.canHelp(c.id) == nil { _ = e.help(c.id) }

        // 城市设施：有钱时在分部开货仓或码头
        if growth, e.state.cash > 60, rng.next() % 6 == 0, let c = pick(origins), let city = e.safehouseCities(c).first?.name {
            let kind = pick(["warehouse", "front", "dock", "depot", "estate"]) ?? "warehouse"
            if e.canBuildFacility(kind, country: c, city: city) == nil { e.buildFacility(kind, country: c, city: city) }
        }
        // 代理人：雇人、派活
        if opsOn, e.state.cash > 40, e.activeOperatives.count < 4, let r = e.recruits.first, e.canHire(r) == nil { e.hire(r.id) }
        for o in e.operatives where opsOn && o.status == .idle {
            if o.loyalty < 35, e.state.cash > e.raiseCost(o) * 2 { e.raise(o.id); continue }
            guard rng.next() % 4 == 0 else { continue }
            let kind: String
            switch o.specialty {
            case "finance": kind = e.state.enforcement > 40 ? "launder" : "branch"
            case "hacker": kind = "intel"
            case "customs": kind = e.rivalsIn(o.country).isEmpty ? "branch" : "sabotage"
            case "charm": kind = "turn"
            case "spy": kind = e.state.agent.huntLevel >= 2 ? "counterintel" : (e.rivalsIn(o.country).isEmpty ? "counterintel" : "infiltrate")
            default: kind = "branch"
            }
            let nbs = [o.country] + (e.def(o.country)?.neighbors ?? [])
            let hot = e.origins.max { (e.cstate($0)?.alert ?? 0) < (e.cstate($1)?.alert ?? 0) } ?? o.country
            let target = kind == "branch" ? (nbs.first { (e.cstate($0)?.penetration ?? 1) < 0.5 } ?? o.country) : kind == "turn" ? hot : o.country
            if e.canSend(o.id, kind, target: target) == nil { e.send(o.id, kind, target: target) }
        }
        // 股市：执法压力高就洗钱，闲钱买增长快的指数，做空落后的对手
        if marketOn || heat > 55, e.state.enforcement > 55, e.canLaunder(min(40, e.state.cash * 0.3)) == nil { e.launder(min(40, e.state.cash * 0.3)) }
        if marketOn, e.state.cash > 120, rng.next() % 10 == 0 {
            if let s = e.market.stocks.filter({ !$0.rival && !$0.delisted }).max(by: { $0.drift < $1.drift }) {
                e.buyStock(s.id, amount: (e.state.cash * 0.1).rounded())
            }
        }
        // 商战：被打了就还手；富了就收购；被盯紧时结盟
        for r in e.rivalsAlive where marketOn && r.relation == .rival {
            if e.state.dayInt > 300, rng.next() % 40 == 0, e.canAcquire(r.id) == nil, e.state.cash > e.acquireCost(r) * 3 { e.acquire(r.id); break }
            if r.grudge > 30, e.canCounter(r.id) == nil, rng.next() % 3 == 0 { e.counter(r.id) }
            else if e.state.enforcement > 60, e.canAlly(r.id) == nil, rng.next() % 5 == 0 { e.ally(r.id) }
            else if r.grudge > 50, e.canReport(r.id) == nil, rng.next() % 4 == 0 {
                if let s = e.stock(r.id), e.canShort(r.id, amount: 10) == nil, !s.delisted { e.shortStock(r.id, amount: 10) }
                e.report(r.id)
            }
        }
        // 1.6：护航、打点、地方势力、政府合作、外星贸易
        for r in e.state.routes where routesOn && r.escort == nil {
            guard let est = e.estimate(for: r), est.loss > 0.03 else { continue }
            let opts = e.escortOptions(r.mode)
            if let best = opts.max(by: { $0.lossCut - $0.costShare * 4 < $1.lossCut - $1.costShare * 4 }) { e.setEscort(r.id, best.id) }
        }
        if growth, rng.next() % 5 == 0 {
            let smugDests = Set(e.state.routes.filter(\.smuggling).map(\.dest))
            if let c = smugDests.filter({ e.corruption($0) >= 0.5 && e.canBribe($0) == nil }).sorted().first, e.state.cash > e.bribeCost(c) * 4 { e.bribe(c) }
        }
        if growth, rng.next() % 9 == 0, e.state.cash > 50 {
            let dests = Set(e.state.routes.map(\.dest))
            if let c = dests.filter({ e.isWarZone($0) || (e.cstate($0)?.alert ?? 0) > 45 }).sorted().first, e.canHirePower(c) == nil { e.hirePower(c) }
        }
        if growth, rng.next() % 12 == 0, e.state.cash > 40 {
            let legal = Set(e.state.routes.filter { !$0.smuggling }.map(\.dest))
            if let c = legal.sorted().first(where: { e.canSignDeal($0) == nil }) { e.signDeal(c) }
        }
        if marketOn, e.state.cash > 60, e.canShipAlien() == nil { e.shipAlien() }
        if contraband, !e.contrabandUnlocked, e.state.dayInt > 120, e.canUnlockContraband() == nil { e.unlockContraband() }

        // 平掉赚够的空头
        for p in e.market.positions where marketOn && p.shares < 0 && e.positionProfit(p) > 4 { e.closePosition(p.id) }
        return sea
    }
}
