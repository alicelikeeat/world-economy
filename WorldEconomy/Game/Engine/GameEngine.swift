import Foundation

// MARK: - 《暗流》模拟引擎
// 纯逻辑：推进时间、送货结算、渗透扩散、警觉和联合执法、事件、胜负判定。
// 不碰界面，方便以后加关卡、做自动测试。

struct GameEngine {
    var state: GameState
    let world: WorldData
    let cfg: GameConfig

    var difficulty: DifficultyDef { cfg.difficulty(state.difficultyID) }
    var balance: BalanceDef { cfg.balance }

    // MARK: 开局

    static func newGame(world: WorldData, cfg: GameConfig, hq: String, difficultyID: String, seed: UInt64, weekly: String?, econ: [CountryEcon]? = nil, endless: Bool = false, spectator: Bool = false, startOptions: [String] = []) -> GameEngine {
        let diff = cfg.difficulty(difficultyID)
        let e = econ ?? world.countries.map { CountryEcon(population: $0.population, gdpPerCapita: $0.gdpPerCapita, tariff: $0.tariff, tradeShare: $0.tradeShare) }
        var countries = [CountryState](repeating: CountryState(), count: world.countries.count)
        if let i = world.byID[hq] {
            countries[i].penetration = cfg.balance.branchThreshold
            countries[i].milestones = 3
        }
        let goods = Set(cfg.goods.filter { $0.startUnlocked }.map(\.id))
        var st = GameState(seed: seed, rng: SeededRNG(seed: seed), difficultyID: difficultyID, weekly: weekly, hq: hq,
                           cash: diff.startCash, influence: cfg.balance.startInfluence, econ: e, countries: countries,
                           unlockedGoods: goods,
                           agent: AgentState(location: hq, identity: cfg.identities.first?.id ?? "merchant",
                                             huntRadius: cfg.hunt.startRadiusKm))
        if endless { st.endless = true }
        var eng = GameEngine(state: st, world: world, cfg: cfg)
        let first = eng.makeHouse(hq, city: eng.defaultSafehouseCity(hq))
        eng.state.safehouses = [first]
        eng.state.agent.houseID = first.id
        if spectator { eng.state.spectator = true; eng.setupMeddle(MeddleLevel.from(options: startOptions)) }
        eng.setupRivals(count: spectator ? 4 : cfg.business.rivals.count[difficultyID] ?? 3)
        eng.setupMarket()
        eng.refreshRecruits()
        eng.state.expansion = ExpansionState()
        if let id = eng.state.agent.identity { eng.state.ex.stats.identitiesUsed.insert(id) }
        let aiOpts = startOptions.filter { $0.hasPrefix("ai") || $0.hasPrefix("pilot") || $0 == "rubber" }
        let spaceOpts = startOptions.filter { $0 == "space" || $0 == "rift" || $0.hasPrefix("prestige") }
        let others = startOptions.filter { !aiOpts.contains($0) && !$0.hasPrefix("meddle") && !spaceOpts.contains($0) }
        eng.applyAIOptions(aiOpts)
        if !spectator && !others.isEmpty { eng.applyStartOptions(others) }
        let name = world.country(hq)?.name ?? hq
        eng.news(LS("你在{0}成立了贸易公司。先开一条航线，把货卖出去。", name), .info)
        // 1.14：太空篇
        if !spectator && spaceOpts.contains("space") {
            let p = spaceOpts.first { $0.hasPrefix("prestige") }.flatMap { Double($0.dropFirst("prestige".count)) } ?? 0
            eng.setupSpace(prestige: p)
        }
        // 1.15：多重宇宙篇
        if !spectator && spaceOpts.contains("rift") {
            let p = spaceOpts.first { $0.hasPrefix("prestige") }.flatMap { Double($0.dropFirst("prestige".count)) } ?? 0
            eng.setupRift(prestige: p)
        }
        return eng
    }

    // MARK: 便捷查询

    func idx(_ id: String) -> Int? { world.byID[id] }
    func def(_ id: String) -> CountryDef? { world.country(id) }
    func name(_ id: String) -> String { world.country(id)?.name ?? id }
    func cstate(_ id: String) -> CountryState? { idx(id).map { state.countries[$0] } }
    func has(_ upgrade: String) -> Bool { state.upgrades.contains(upgrade) }

    /// 所有已买升级里某项效果的总和
    func effect(_ key: String) -> Double {
        let ups = state.upgrades.reduce(0.0) { sum, id in
            guard let u = cfg.upgrade(id), let v = u.effects[key] else { return sum }
            return sum + v * upgradeScale(u, key)
        }
        let total = ups + identityEffect(key) + expansionEffect(key) + nationEffect(key) + pilotEffect(key)
        // 降成本、降查扣一类的效果叠到再高也留一点
        return GameEngine.cappedKeys.contains(key) ? max(-0.85, total) : total
    }

    var smugglingAllowed: Bool { effect("noSmuggling") == 0 }

    /// 可以开新航线的出发地：总部，以及渗透 ≥ 30% 的分部
    var origins: [String] {
        var out = [state.hq]
        for (i, c) in state.countries.enumerated() where c.penetration >= balance.branchThreshold {
            let id = world.countries[i].id
            if id != state.hq { out.append(id) }
        }
        return out
    }

    func isBranch(_ id: String) -> Bool {
        id == state.hq || (cstate(id)?.penetration ?? 0) >= balance.branchThreshold
    }

    var countriesAtTarget: Int {
        state.countries.filter { $0.penetration >= balance.branchThreshold }.count
    }

    var countriesEntered: Int { state.countries.filter { $0.penetration > 0.001 }.count }

    var globalDemand: Double {
        state.effects.filter { $0.kind == "demand" }.reduce(1) { $0 * $1.value }
    }

    func countryDemand(_ id: String) -> Double {
        state.effects.filter { $0.kind == "countryDemand" && $0.target == id }.reduce(1) { $0 * $1.value }
    }

    var dailyPassive: Double {
        var sum = 0.0
        for (i, c) in state.countries.enumerated() where c.penetration > 0 {
            let id = world.countries[i].id
            sum += c.penetration * state.econ[i].gdp / 1e12 * balance.passivePerTrillion * countryDemand(id) * taxMult(i) * competitionFactor(id)
        }
        return sum * globalDemand * (1 + effect("passive") + state.passiveAdjust)
    }

    var routeAssets: Double { state.routes.reduce(0) { $0 + $1.openCost * 0.5 } }
    var netWorth: Double { state.cash + routeAssets + dailyPassive * 60 + portfolioValue + max(0, state.nations?.mine?.treasury ?? 0) + estateAssets + stockValue() * 0.5 + basesValue + spaceAssets + riftAssets }

    /// 下一条航线的开通费（航线越多越贵）
    func openCost(_ mode: TransportMode) -> Double {
        cfg.vehicle(mode).openCost * (1 + 0.15 * Double(state.routes.count))
    }

    func capacity(_ mode: TransportMode) -> Double {
        let v = cfg.vehicle(mode)
        switch mode {
        case .sea: return v.capacity * (1 + effect("shipCapacity"))
        case .air: return v.capacity * (1 + effect("planeCapacity"))
        case .land: return v.capacity * (1 + effect("landCapacity"))
        }
    }

    func speed(_ mode: TransportMode) -> Double {
        let v = cfg.vehicle(mode)
        switch mode {
        case .sea: return v.speedKmPerDay * (1 + effect("seaSpeed") + effect("speedAll"))
        case .air: return v.speedKmPerDay * (1 + effect("planeSpeed") + effect("speedAll"))
        case .land: return v.speedKmPerDay * (1 + effect("landSpeed") + effect("speedAll"))
        }
    }

    func tripCost(_ mode: TransportMode, lengthKm: Double) -> Double {
        let v = cfg.vehicle(mode)
        return (v.tripCost + v.tripCostPer1000Km * lengthKm / 1000) * max(0.3, 1 + effect("tripCost"))
    }

    /// 码头仓位、车队站让运费变便宜
    func tripFactor(_ mode: TransportMode, _ o: String, _ d: String) -> Double {
        let key = mode == .sea ? "seaTrip" : mode == .land ? "landTrip" : ""
        guard !key.isEmpty else { return 1 }
        return max(0.5, 1 + facilityEffect(o, key) * 0.5 + facilityEffect(d, key) * 0.5)
    }

    /// 两国之间的实际关税（%），考虑贸易战和自贸协定
    func tariff(from o: String, to d: String) -> Double {
        guard let di = idx(d) else { return 0 }
        var t = state.econ[di].tariff
        for e in state.effects {
            if e.kind == "tariffWar", e.targets.contains(o), e.targets.contains(d) { t += e.value }
            if e.kind == "fta", let r = e.target, def(o)?.region == r, def(d)?.region == r { t = 0 }
        }
        for e in state.effects where e.kind == "tariffHike" && e.target == d { t += e.value }
        return max(0, t)
    }

    // MARK: 送货估算

    struct Estimate {
        var gross: Double
        var revenue: Double         // 一趟到手（走私按没被查扣算）
        var tripCost: Double
        var seizure: Double         // 走私被查扣概率
        var expected: Double        // 期望利润（扣掉被查扣的损失和运费）
        var roundTripDays: Double
        var perDay: Double
        var tariffRate: Double
        // 1.6
        var taxes: TaxBreakdown? = nil
        var loss: Double = 0          // 海盗、战火让整批货丢掉的概率
        var escortCost: Double = 0
        var warPremium = false
    }

    func demandFactor(_ dest: String, good: GoodDef) -> Double {
        guard let i = idx(dest) else { return 1 }
        let e = state.econ[i]
        let size = max(0.5, min(1.6, 0.75 + 0.22 * log10(max(1e9, e.gdp) / 1e11)))
        let rich = pow(max(0.2, e.gdpPerCapita / 15000), good.richBias * 0.5)
        let sat = 1 - 0.35 * state.countries[i].penetration
        let crowd = 1 / (1 + 0.18 * Double(max(0, state.routes.filter { $0.dest == dest }.count - 1)))
        return size * min(2.2, rich) * sat * crowd * globalDemand * countryDemand(dest)
    }

    func seizureChance(dest: String, good: GoodDef) -> Double {
        guard let i = idx(dest) else { return 0 }
        let a = state.countries[i].alert
        var p = 0.04 + world.countries[i].customs * 0.12 + a / 100 * 0.38 + (a >= 80 ? 0.2 : 0)
        p *= good.risk * difficulty.seizureScale * max(0.15, 1 + effect("seizure") + effect("\(good.id)Seizure"))
        p *= agentSeizureFactor(i)
        let region = world.countries[i].region
        if state.effects.contains(where: { $0.kind == "seizureBoost" && $0.target == region }) { p *= 1.6 }
        for e in state.effects where e.kind == "localSeizure" && e.target == dest { p *= e.value }
        p *= customsSeizureMult(i)
        p *= expansionSeizureFactor(dest)
        return min(0.92, max(0.01, p))
    }

    // MARK: 陆运

    /// 开通前估算的距离（海运按直线 × 1.3）。这种方式走不通时返回 nil
    func roughKm(origin: String, dest: String, mode: TransportMode) -> Double? {
        guard let o = def(origin), let d = def(dest) else { return nil }
        switch mode {
        case .sea:
            guard let op = o.port, let dp = d.port else { return nil }
            return Geo.distanceKm(op.point, dp.point) * 1.3
        case .air:
            return Geo.distanceKm(o.airport, d.airport)
        case .land:
            guard let via = landPath(from: origin, to: dest) else { return nil }
            return Geo.pathLengthKm(landPoints(origin: origin, dest: dest, transit: via)) * 1.15
        }
    }

    /// 两国之间的陆路：经过的国家（不含起点和终点），最多穿过 5 个国家。没有陆路时返回 nil
    func landPath(from o: String, to d: String) -> [String]? {
        guard o != d, idx(o) != nil, idx(d) != nil else { return nil }
        var prev: [String: String] = [o: o]
        var frontier = [o]
        var depth = 0
        while !frontier.isEmpty && depth <= 5 {
            var next: [String] = []
            for c in frontier {
                for nb in def(c)?.neighbors ?? [] where prev[nb] == nil && idx(nb) != nil {
                    prev[nb] = c
                    if nb == d {
                        var chain: [String] = []
                        var cur = c
                        while cur != o { chain.append(cur); cur = prev[cur]! }
                        return chain.reversed()
                    }
                    next.append(nb)
                }
            }
            frontier = next
            depth += 1
        }
        return nil
    }

    /// 陆运走私：每过一道边境都有被扣的可能。返回 [(国家, 被扣概率)]，按经过的顺序
    func landSeizureSteps(dest: String, transit: [String], good: GoodDef) -> [(String, Double)] {
        let cut = max(0.2, 1 + effect("landSeizure"))
        var steps: [(String, Double)] = transit.map { t in
            let police = Double(oversightLevel(t, .police))
            return (t, min(0.6, 0.3 * seizureChance(dest: t, good: good) * (1 + 0.1 * police) * cut))
        }
        steps.append((dest, seizureChance(dest: dest, good: good) * 0.8 * cut))
        return steps
    }

    func landSeizure(dest: String, transit: [String], good: GoodDef) -> Double {
        1 - landSeizureSteps(dest: dest, transit: transit, good: good).reduce(1) { $0 * (1 - $1.1) }
    }

    /// 陆路沿途的点：起点、每个过境国家的中心、终点
    func landPoints(origin: String, dest: String, transit: [String]) -> [GeoPoint] {
        ([origin] + transit + [dest]).compactMap { def($0)?.labelPoint }
    }

    func estimate(origin: String, dest: String, mode: TransportMode, good: GoodDef, smuggling: Bool, lengthKm: Double, transit: [String]? = nil, chokepoints: [String] = [], escort: String? = nil) -> Estimate {
        let via: [String] = mode == .land ? (transit ?? landPath(from: origin, to: dest) ?? []) : []
        let cap = capacity(mode)
        let war = isWarZone(dest)
        let gross = cap * good.value * demandFactor(dest, good: good) * (war ? exDef.warZone.priceMult : 1)
        let tax = taxBreakdown(origin: origin, dest: dest, mode: mode, good: good, lengthKm: lengthKm, transit: via, chokepoints: chokepoints)
        let rate = tax.national
        let esc = exDef.escort(escort).flatMap { $0.modes.contains(mode) ? $0 : nil }
        let trip = tripCost(mode, lengthKm: lengthKm) * tripFactor(mode, origin, dest)
        let days = 2 * lengthKm / max(1, speed(mode))
        var revenue: Double
        var seizure = 0.0
        if smuggling {
            revenue = gross * (0.95 - tax.feesTotal)
            seizure = mode == .land ? landSeizure(dest: dest, transit: via, good: good) : seizureChance(dest: dest, good: good)
            if mode == .sea { seizure *= max(0.5, 1 + facilityEffect(dest, "seaSeizure")) }
            if mode == .land { seizure *= max(0.5, 1 + facilityEffect(dest, "landSeizure")) }
            if let esc { seizure *= 1 - esc.seizureCut }
        } else {
            var cost = gross * tax.tariffTotal * max(0.2, 1 + effect("legalTariff"))
            if good.isControlled { cost += gross * balance.licenseCost * max(0.2, 1 + effect("license")) }
            cost += gross * 0.05                                 // 报关和合规的杂费
            if let i = idx(dest), state.countries[i].alert >= 60 { cost += gross * 0.08 }   // 严查期间的查验费
            cost += gross * (tax.feesTotal + tax.informal)          // 过路费、运河费、机场费、灰色规费
            revenue = (gross - cost) * (1 + effect("legalMargin"))
            if let i = idx(dest) { revenue *= taxMult(i) }
        }
        // 对手抢市场、城里的货仓
        revenue *= competitionFactor(dest) * (1 + facilityEffect(dest, "revenue"))
        // 1.10：你落脚的城市正好想要这种货
        revenue *= cityDemandBonus(dest, good.id)
        let escortCost = (esc?.costShare ?? 0) * gross
        revenue -= escortCost
        let loss = lossChance(mode: mode, origin: origin, dest: dest, transit: via, chokepoints: chokepoints, escort: esc?.id)
        let expected = revenue * (1 - seizure) * (1 - loss) - trip
        return Estimate(gross: gross, revenue: revenue, tripCost: trip, seizure: seizure, expected: expected,
                        roundTripDays: days, perDay: expected / max(0.5, days), tariffRate: rate,
                        taxes: tax, loss: loss, escortCost: escortCost, warPremium: war)
    }

    func estimate(for r: RouteState) -> Estimate? {
        guard let g = cfg.good(r.goodID) else { return nil }
        return estimate(origin: r.origin, dest: r.dest, mode: r.mode, good: g, smuggling: r.smuggling, lengthKm: r.lengthKm, transit: r.transit, chokepoints: r.chokepoints, escort: r.escort)
    }

    // MARK: 玩家操作

    enum ActionError: Error, LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
    }

    func canOpen(origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool) -> String? {
        if state.outcome.isOver { return LS("这局已经结束了") }
        if origin == dest { return LS("出发地和目的地不能是同一个国家") }
        if !isBranch(origin) { return LS("只能从总部或渗透率达到 30% 的分部出发") }
        if !state.unlockedGoods.contains(goodID) { return LS("这种货还没解锁") }
        if goodID == exDef.contraband.goodID && !smuggling { return LS("违禁品只能走私") }
        if smuggling && !smugglingAllowed { return LS("你选了全面合规，不能再走私") }
        if mode == .sea && (def(origin)?.port == nil || def(dest)?.port == nil) { return LS("内陆国家没有港口，只能空运或陆运") }
        if mode == .land && landPath(from: origin, to: dest) == nil { return LS("两国之间没有陆路相通（最多穿过 5 个国家）") }
        if state.routes.contains(where: { $0.origin == origin && $0.dest == dest && $0.mode == mode && $0.goodID == goodID }) { return LS("已经有一条一样的航线了") }
        if state.cash < openCost(mode) { return LS("资金不够，开这条航线要 {0}", Money.format(openCost(mode))) }
        return nil
    }

    /// 开通航线。path 是海运路径（空运传 nil，会自动生成大圆航线）
    @discardableResult
    mutating func openRoute(origin: String, dest: String, mode: TransportMode, goodID: String, smuggling: Bool, seaPath: [GeoPoint]?, closed: Set<String>, chokepoints: Set<String>) -> Result<Int, ActionError> {
        if let err = canOpen(origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling) { return .failure(.message(err)) }
        guard let o = def(origin), let d = def(dest) else { return .failure(.message(LS("找不到这个国家"))) }
        var path: [GeoPoint]
        var transit: [String]? = nil
        if mode == .sea {
            guard let sp = seaPath, let op = o.port, let dp = d.port else { return .failure(.message(LS("找不到海上航线"))) }
            path = densify([op.point] + sp + [dp.point], maxStepDeg: 1.0)
        } else if mode == .land {
            guard let via = landPath(from: origin, to: dest) else { return .failure(.message(LS("两国之间没有陆路相通"))) }
            transit = via
            path = densify(landPoints(origin: origin, dest: dest, transit: via), maxStepDeg: 0.8)
        } else {
            let km = Geo.distanceKm(o.airport, d.airport)
            path = Geo.greatCircle(o.airport, d.airport, steps: max(8, Int(km / 250)))
        }
        let cost = openCost(mode)
        let length = Geo.pathLengthKm(path)
        state.cash -= cost
        let id = state.nextID; state.nextID += 1
        var r = RouteState(id: id, origin: origin, dest: dest, mode: mode, goodID: goodID, smuggling: smuggling, path: path, lengthKm: length)
        r.openCost = cost
        r.openedDay = state.dayInt
        r.chokepoints = Array(chokepoints)
        r.closedAtCompute = Array(closed)
        r.transit = transit
        state.cash -= tripCost(mode, lengthKm: length)
        state.routes.append(r)
        if goodID == exDef.contraband.goodID { state.ex.touchedContraband = true }
        let g = cfg.good(goodID)?.name ?? goodID
        let via = (transit ?? []).isEmpty ? "" : LS("，途经{0}", (transit ?? []).map(name).joined(separator: LS("、")))
        news(LS("新航线：{0} → {1}，{2}{3}{4}{5}", o.name, d.name, mode.name, g, smuggling ? LS("（走私）") : "", via), .info)
        return .success(id)
    }

    mutating func setSmuggling(_ routeID: Int, _ on: Bool) {
        guard let i = state.routes.firstIndex(where: { $0.id == routeID }) else { return }
        if on && !smugglingAllowed { return }
        if !on && state.routes[i].goodID == exDef.contraband.goodID { return }
        state.routes[i].smuggling = on
    }

    mutating func closeRoute(_ routeID: Int) {
        guard let i = state.routes.firstIndex(where: { $0.id == routeID }) else { return }
        let r = state.routes.remove(at: i)
        state.cash += r.openCost * 0.3
        news(LS("关闭航线：{0} → {1}，收回 {2}", name(r.origin), name(r.dest), Money.format(r.openCost * 0.3)), .info)
    }

    func upgradeStatus(_ u: UpgradeDef) -> (owned: Bool, available: Bool, reason: String?) {
        if has(u.id) { return (true, false, nil) }
        if let ex = u.excludes.first(where: { has($0) }) { return (false, false, LS("和「{0}」只能二选一", cfg.upgrade(ex)?.name ?? ex)) }
        if let req = u.requires.first(where: { !has($0) }) { return (false, false, LS("需要先买「{0}」", cfg.upgrade(req)?.name ?? req)) }
        if state.influence < Double(u.cost) { return (false, false, LS("影响力不够")) }
        return (false, true, nil)
    }

    @discardableResult
    mutating func buy(_ upgradeID: String) -> Bool {
        guard let u = cfg.upgrade(upgradeID), upgradeStatus(u).available else { return false }
        state.influence -= Double(u.cost)
        state.upgrades.insert(u.id)
        if let g = u.unlocks { state.unlockedGoods.insert(g) }
        if (u.effects["noSmuggling"] ?? 0) > 0 {
            for i in state.routes.indices { state.routes[i].smuggling = false }
        }
        news(LS("升级：{0}", u.name), .good)
        return true
    }

    mutating func collectBubble(_ id: Int) -> Int? {
        guard let i = state.bubbles.firstIndex(where: { $0.id == id }) else { return nil }
        let b = state.bubbles.remove(at: i)
        state.influence += Double(b.reward)
        return b.reward
    }

    mutating func applyPath(_ routeID: Int, path seaPath: [GeoPoint]?, closed: Set<String>, chokepoints: Set<String>) {
        guard let i = state.routes.firstIndex(where: { $0.id == routeID }) else { return }
        guard let sp = seaPath, let op = def(state.routes[i].origin)?.port, let dp = def(state.routes[i].dest)?.port else {
            state.routes[i].needsReroute = false
            state.routes[i].lastResult = LS("找不到可走的航道，暂时停航")
            state.routes[i].closedAtCompute = Array(closed)
            return
        }
        let path = densify([op.point] + sp + [dp.point], maxStepDeg: 1.0)
        let oldLen = state.routes[i].lengthKm
        state.routes[i].path = path
        state.routes[i].lengthKm = Geo.pathLengthKm(path)
        state.routes[i].chokepoints = Array(chokepoints)
        state.routes[i].closedAtCompute = Array(closed)
        state.routes[i].needsReroute = false
        state.routes[i].progress = min(state.routes[i].progress, 0.999) * min(1, oldLen / max(1, state.routes[i].lengthKm))
    }

    var closedChokepoints: Set<String> {
        Set(state.effects.filter { $0.kind == "chokepoint" }.compactMap(\.target))
    }

    // MARK: 推进时间

    /// 推进 dt 天（可以是小数）
    mutating func advance(_ dt: Double) {
        guard !state.outcome.isOver, !state.blocked, dt > 0 else { return }
        let target = state.day + dt
        // 按天切片，保证每天结算一次
        while state.day < target && !state.outcome.isOver && !state.blocked {
            let nextDay = Double(state.lastSettledDay + 1)
            let stepEnd = min(target, nextDay)
            moveVehicles(stepEnd - state.day)
            state.day = stepEnd
            if state.day >= nextDay {
                state.lastSettledDay += 1
                settleDay()
            }
        }
    }

    private func isPaused(_ r: RouteState) -> Bool {
        if r.needsReroute { return true }
        if r.mode == .sea && !r.chokepoints.isEmpty && !closedChokepoints.isDisjoint(with: r.chokepoints) && r.lastResult == LS("找不到可走的航道，暂时停航") { return true }
        if r.smuggling, let region = def(r.dest)?.region,
           state.effects.contains(where: { $0.kind == "smugglePause" && $0.target == region }) { return true }
        if r.mode == .land {
            let regions = Set(([r.origin, r.dest] + (r.transit ?? [])).compactMap { def($0)?.region })
            if state.effects.contains(where: { $0.kind == "borderClose" && regions.contains($0.target ?? "") }) { return true }
        }
        for e in state.effects where e.target == r.dest {
            if e.kind == "localPause" { return true }
            if e.kind == "localSmugglePause" && r.smuggling { return true }
        }
        return false
    }

    private func speedFactor(_ r: RouteState) -> Double {
        // 1.11：目的地海关堵了，去的路上就慢
        let q = r.outbound ? queueSpeed(r.dest) : 1
        guard r.mode == .sea else { return q }
        var f = q
        let ro = def(r.origin)?.region, rd = def(r.dest)?.region
        for e in state.effects where e.kind == "storm" && (e.target == ro || e.target == rd) { f *= e.value }
        return f
    }

    private mutating func moveVehicles(_ dt: Double) {
        guard dt > 0 else { return }
        for i in state.routes.indices {
            let r = state.routes[i]
            if isPaused(r) { continue }
            let v = speed(r.mode) * speedFactor(r)
            state.routes[i].progress += v * dt / max(50, r.lengthKm)
            if state.routes[i].progress >= 1 {
                state.routes[i].progress = 0
                if r.outbound {
                    state.routes[i].outbound = false
                    deliver(i)
                } else {
                    state.routes[i].outbound = true
                    let c = tripCost(r.mode, lengthKm: r.lengthKm) * tripFactor(r.mode, r.origin, r.dest)
                    state.cash -= c
                    state.routes[i].profit -= c
                }
            }
        }
    }

    private mutating func deliver(_ ri: Int) {
        let r = state.routes[ri]
        guard let g = cfg.good(r.goodID), let di = idx(r.dest) else { return }
        let est = estimate(origin: r.origin, dest: r.dest, mode: r.mode, good: g, smuggling: r.smuggling, lengthKm: r.lengthKm, transit: r.transit, chokepoints: r.chokepoints, escort: r.escort)
        // 海盗和战火：整批货没了（不算查扣，不惊动执法）
        if est.loss > 0 && state.rng.chance(est.loss) {
            let pirates = r.mode == .sea && piracyChance(mode: r.mode, origin: r.origin, dest: r.dest, chokepoints: r.chokepoints) > 0 && !(isWarZone(r.dest) && state.rng.chance(0.5))
            state.routes[ri].trips += 1
            state.routes[ri].lastResult = pirates ? LS("被海盗劫走") : LS("毁于战火")
            flowLost(route: r, value: est.revenue, status: "lost", note: pirates ? LS("{0}从{1}出发，在海上被海盗劫走", r.mode.name, name(r.origin)) : LS("{0}从{1}出发，在{2}附近毁于战火", r.mode.name, name(r.origin), name(r.dest)))
            state.ex.stats.piracyLosses += 1
            news(pirates ? LS("你去{0}的货船在海上被海盗劫持，一批{1}没了", name(r.dest), g.name) : LS("一批运往{0}的{1}毁于战火", name(r.dest), g.name), .bad)
            return
        }
        if let e = exDef.escort(r.escort), e.alert > 0 { state.countries[di].alert = min(100, state.countries[di].alert + e.alert) }
        if r.mode != .land { flowArrive(r.dest) }
        let alertMult = max(0.2, 1 + effect("alertGain"))
        var seized = false
        var seizer: String? = nil
        if r.smuggling {
            if r.mode == .land {
                let cut = max(0.5, 1 + facilityEffect(r.dest, "landSeizure"))
                for (c, p) in landSeizureSteps(dest: r.dest, transit: r.transit ?? [], good: g) where state.rng.chance(p * cut) { seizer = c; break }
            } else if state.rng.chance(est.seizure * queueInspect(r.dest)) {
                seizer = r.dest
            }
        }
        if let sz = seizer, let si = idx(sz) {
            seized = true
            let sw = state.econ[si].gdp / max(1, world.totalGDP)
            state.routes[ri].seized += 1
            let atBorder = sz != r.dest
            state.routes[ri].lastResult = atBorder ? LS("货在{0}边境被扣", name(sz)) : LS("货被{0}海关查扣", name(r.dest))
            state.countries[si].alert += 9 * g.risk * alertMult
            state.countries[si].seizures += 1
            state.totalSeizures += 1
            state.enforcement += balance.seizureEnforcement * difficulty.enforcementScale * (1 + 8 * sw)
            bumpOversight(si, .customs, 0.06)
            if atBorder { bumpOversight(si, .police, 0.04) }
            addExposure(cfg.identityRules.exposurePerSeizure * g.risk)
            if g.isContraband { contrabandSeized(si) }
            news(atBorder ? LS("你的卡车车队在{0}边境被拦下，一批{1}被扣", name(sz), g.name) : LS("{0}海关查扣了你的一批{1}", name(r.dest), g.name), .bad)
            flowLost(route: r, value: est.revenue, status: "seized", note: atBorder ? LS("{0}从{1}出发，在{2}边境被扣", r.mode.name, name(r.origin), name(sz)) : LS("{0}从{1}出发，被{2}海关查扣", r.mode.name, name(r.origin), name(r.dest)))
        } else {
            var rev = est.revenue
            for e in state.effects where e.kind == "profitShare" && e.target == r.dest { rev *= max(0, 1 - e.value) }
            let full = rev
            // 1.11：市场饱和时只能当场卖掉一部分，剩下的进库存
            rev = flowDeliver(route: r, revenue: rev)
            state.cash += rev
            state.totalRevenue += rev
            state.routes[ri].profit += rev
            state.countries[di].revenue += rev
            state.routes[ri].lastResult = rev < full - 0.0001 ? LS("送达，卖掉 {0}，其余进库存", Money.format(rev)) : LS("送达，收入 {0}", Money.format(rev))
            if est.warPremium { state.ex.stats.warDeliveries += 1 }
            if r.smuggling {
                state.ex.stats.everSmuggled = true
                if let t = est.taxes { state.ex.stats.taxSaved += est.gross * (t.tariffTotal + t.informal) }
            }
            if g.isContraband { contrabandDelivered(di) }
            if r.smuggling {
                state.countries[di].alert += 3.2 * g.risk * world.countries[di].customs * alertMult * max(0.5, 1 + facilityEffect(r.dest, "alert"))
            } else if g.isControlled {
                state.countries[di].alert += 0.4 * alertMult
            }
        }
        state.routes[ri].trips += 1
        state.countries[di].deliveries += 1
        let s = state.countries[di].smuggleShare
        state.countries[di].smuggleShare = s * 0.85 + (r.smuggling ? 0.15 : 0)
        let seedGain = balance.deliverySeed * g.spread * (r.smuggling ? 1.3 : 1.0) * (seized ? 0.25 : 1.0)
        let before = state.countries[di].penetration
        state.countries[di].penetration = min(1, before + seedGain * (1 - before))
        if before <= 0.001 {
            news(LS("你的货第一次进入{0}", name(r.dest)), .good)
        }
        // 陆运沿途：走私会惊动过境国家，也会顺路带去一点生意
        if r.mode == .land {
            for t in r.transit ?? [] {
                guard let ti = idx(t) else { continue }
                if r.smuggling {
                    state.countries[ti].alert = min(100, state.countries[ti].alert + 1.2 * g.risk * world.countries[ti].customs * alertMult)
                    bumpOversight(ti, .customs, 0.01)
                }
                let tb = state.countries[ti].penetration
                if tb <= 0.001 {
                    if state.rng.chance(0.08) {
                        state.countries[ti].penetration = 0.006
                        news(LS("路过的卡车车队把你的生意带进了{0}", name(t)), .good)
                    }
                } else {
                    state.countries[ti].penetration = min(1, tb + seedGain * 0.3 * (1 - tb))
                }
            }
        }
        state.influence += 0.06
    }

    // MARK: 每日结算

    private mutating func settleDay() {
        let day = state.lastSettledDay
        let n = world.countries.count

        // 被动收入
        let passive = dailyPassive
        state.cash += passive
        state.totalRevenue += passive

        // 渗透扩散（逻辑斯蒂增长）
        let spreadMult = 1 + effect("spread")
        let gd = sqrt(globalDemand)
        for i in 0..<n {
            let p = state.countries[i].penetration
            guard p > 0 else { continue }
            let trade = min(120, state.econ[i].tradeShare)
            let r = balance.baseSpread * (0.6 + trade / 150) * spreadMult * max(0.15, 1 - state.countries[i].alert / 160) * gd * policeSpreadMult(i)
            state.countries[i].penetration = min(1, p + r * p * (1 - p))
        }

        // 沿陆地边境外溢
        let landMult = 1 + effect("landSpill")
        for i in 0..<n where state.countries[i].penetration > 0.15 {
            let p = state.countries[i].penetration
            for nb in world.countries[i].neighbors {
                guard let j = idx(nb), state.countries[j].penetration == 0 else { continue }
                if state.rng.chance(balance.landSpill * p * landMult) {
                    state.countries[j].penetration = 0.01
                    news(LS("你的生意越过边境，进入了{0}", name(nb)), .good)
                }
            }
        }

        // 经航空枢纽跳到远方
        let airMult = 1 + effect("airSeed")
        for i in 0..<n where world.countries[i].airHub >= 2 && state.countries[i].penetration > 0.25 {
            if state.rng.chance(balance.airSeed * Double(world.countries[i].airHub) * airMult) {
                let candidates: [(Int, Double)] = (0..<n).compactMap { j in
                    state.countries[j].penetration == 0 && world.countries[j].airHub >= 1 ? (j, sqrt(max(1, state.econ[j].gdp / 1e9))) : nil
                }
                if let j = state.rng.weighted(candidates) {
                    state.countries[j].penetration = 0.008
                    news(LS("借着{0}的航空枢纽，你的货出现在了{1}", world.countries[i].name, world.countries[j].name), .good)
                }
            }
        }

        // 渗透里程碑 → 影响力
        for i in 0..<n {
            let p = state.countries[i].penetration
            var m = state.countries[i].milestones
            if p >= 0.1 && m & 1 == 0 { m |= 1; state.influence += 1 }
            if p >= balance.branchThreshold && m & 2 == 0 {
                m |= 2; state.influence += 2
                news(LS("{0}的渗透率达到 30%，成了你的分部，可以从这里开新航线", world.countries[i].name), .good)
            }
            if p >= 0.6 && m & 4 == 0 { m |= 4; state.influence += 3 }
            state.countries[i].milestones = m
        }

        // 警觉
        let alertMult = max(0.2, 1 + effect("alertGain"))
        let decay = balance.alertDecay * (1 + effect("alertDecay"))
        let pressure = pressureScale
        var enforcementGain = 0.0
        var crackdowns: [String] = []
        for i in 0..<n {
            var c = state.countries[i]
            let customs = world.countries[i].customs
            let front = max(0.5, (1 + facilityEffect(world.countries[i].id, "alert")) * baseCover(world.countries[i].id))
            c.alert += (balance.smuggleAlert ?? 0.4) * c.penetration * c.smuggleShare * customs * alertMult * pressure * front
            c.alert += (balance.legalAlert ?? 0) * c.penetration * customs * alertMult * pressure
            c.alert = min(100, max(0, c.alert - decay))
            let level = c.alert >= 100 ? 4 : c.alert >= 80 ? 3 : c.alert >= 60 ? 2 : c.alert >= 40 ? 1 : 0
            if level > c.alertLevel {
                switch level {
                case 1: news(LS("{0}开始调查来路不明的货物", world.countries[i].name), .warn)
                case 2: news(LS("{0}海关进入严查状态，合规货物也要多交查验费", world.countries[i].name), .warn)
                case 3: news(LS("{0}全面封锁走私，走私货被查扣的概率大增", world.countries[i].name), .bad)
                default: break
                }
            }
            if level >= 2 && level > c.alertLevel { crackdowns.append(world.countries[i].id) }
            c.alertLevel = level
            if c.alert >= 100 && !c.joinedEnforcement {
                c.joinedEnforcement = true
                state.enforcement += (3 + 10 * state.econ[i].gdp / max(1, world.totalGDP)) * difficulty.enforcementScale
                news(LS("{0}加入了全球联合执法", world.countries[i].name), .bad)
            }
            if c.alert < 60 && c.joinedEnforcement { c.joinedEnforcement = false }
            let w = state.econ[i].gdp / max(1, world.totalGDP)
            enforcementGain += pow(c.alert / 100, 2) * w + (c.alert >= 60 ? 0.012 : 0)
            state.countries[i] = c
        }

        for c in crackdowns { crackdownShock(c) }

        // 各地警察、海关、税务、情报
        oversightDaily()

        // 1.5：城市设施、代理人、股市、对手集团
        facilitiesDaily()
        flowDaily()
        basesDaily()
        operativesDaily()
        faithDaily()
        marketDaily()
        rivalsDaily()
        nationDaily()
        aiCommentaryDaily()
        meddleDaily()
        spaceDaily()
        riftDaily()
        markWorth()
        if state.outcome.isOver { return }

        // 1.6：战区、地方势力、政府合作、通缉、外星信号、成就
        expansionDaily()

        // 全球联合执法
        state.enforcement += enforcementGain * balance.enforcementGain * difficulty.enforcementScale * pressure
        state.enforcement -= balance.enforcementDecay + effect("enforcementDecay")
        state.enforcement = min(100, max(0, state.enforcement))
        state.maxEnforcement = max(state.maxEnforcement, state.enforcement)

        // 事件到期
        let expired = state.effects.filter { $0.endsDay <= Double(day) }
        state.effects.removeAll { $0.endsDay <= Double(day) }
        for e in expired {
            switch e.kind {
            case "chokepoint":
                news(LS("{0}的影响结束，航道恢复通行", e.title), .info)
                for i in state.routes.indices where state.routes[i].mode == .sea && state.routes[i].closedAtCompute.contains(e.target ?? "") {
                    state.routes[i].needsReroute = true
                }
            case "frozen":
                state.cash += e.value
                news(LS("{0}解冻了你的账户，{1} 回到了账上", name(e.target ?? ""), Money.format(e.value)), .good)
            default:
                news(LS("「{0}」的影响结束了", e.title), .info)
            }
        }

        // 新事件
        if !state.blocked && day > 15 && state.rng.chance(balance.eventChancePerDay * difficulty.eventScale) {
            triggerRandomEvent()
        }
        if !state.blocked && day > (balance.governmentMinDay ?? 40) {
            maybeTriggerGovernment()
        }

        // 机会气泡
        state.bubbles.removeAll { $0.expires <= Double(day) }
        if state.bubbles.count < 3 && state.rng.chance(balance.bubbleChancePerDay) {
            let cands: [(Int, Double)] = (0..<n).compactMap { i in state.countries[i].penetration > 0.03 ? (i, state.countries[i].penetration) : nil }
            if let i = state.rng.weighted(cands) {
                let c = world.countries[i]
                let jitter = GeoPoint(lat: c.label[0] + (state.rng.double() - 0.5) * 3, lon: c.label[1] + (state.rng.double() - 0.5) * 3)
                state.bubbles.append(Bubble(id: state.nextID, country: c.id, point: jitter, expires: Double(day + 12), reward: state.rng.chance(0.3) ? 2 : 1))
                state.nextID += 1
            }
        }

        // 主角：安全屋、追捕、身份、声望
        agentDaily()
        if state.outcome.isOver { return }

        // 胜负
        state.negativeCashDays = state.cash < 0 ? state.negativeCashDays + 1 : 0
        if state.negativeCashDays == 10 { news(LS("资金是负数，再这样 20 天就撑不下去了"), .bad) }
        checkHQ()
        if state.enforcement >= 100 { finish(.lostEnforcement) }
        else if state.negativeCashDays >= 30 { finish(.lostBankrupt) }
        else if !state.isEndless && state.space == nil && state.rift == nil && netWorth >= difficulty.targetNetWorth && countriesAtTarget >= difficulty.targetCountries { finish(.won) }
        else if !state.isEndless && spaceWon { finish(.won) }
        else if !state.isEndless && riftWon { finish(.won) }
        else if state.isSpectator, let r = rivalsAlive.first(where: { rivalValuation($0) >= difficulty.targetNetWorth * (rivalDef.winNetWorthShare ?? 1) && Double(rivalShare($0)) >= Double(difficulty.targetCountries) * (rivalDef.winCountryShare ?? 1) }) {
            state.winnerName = r.name
            finish(.rivalWon)
        }

        if state.news.count > 80 { state.news.removeFirst(state.news.count - 80) }
    }

    private mutating func checkHQ() {
        guard let hi = idx(state.hq), state.countries[hi].alert >= 100 else { return }
        if has("offshoreHQ") && !state.backupUsed {
            let branches = origins.filter { $0 != state.hq }
            if let best = branches.max(by: { (cstate($0)?.alert ?? 100) > (cstate($1)?.alert ?? 100) }) {
                let old = name(state.hq)
                state.hq = best
                state.backupUsed = true
                state.countries[hi].alert = 70
                news(LS("{0}总部被查封，公司连夜搬到了{1}", old, name(best)), .bad)
                return
            }
        }
        finish(.lostHQ)
    }

    mutating func finish(_ o: GameOutcome) {
        guard !state.outcome.isOver else { return }
        var o = o
        // 旁观模式：暗流倒了，就看对手里谁最大
        if state.isSpectator, o != .won, o != .rivalWon, let top = rivalsAlive.max(by: { rivalValuation($0) < rivalValuation($1) }) {
            state.winnerName = top.name
            news(LS("暗流倒下了，{0}成了最大的赢家", top.name), .warn)
            o = .rivalWon
        }
        state.outcome = o
        state.endDay = state.dayInt
        if o == .won { checkAchievements(won: true) }
        if o == .won {
            var s = 1
            if state.dayInt <= 900 { s += 1 }
            if state.maxEnforcement < 50 { s += 1 }
            state.stars = s
        }
    }

    /// 普通模式赢了以后接着玩：从现在起没有胜利目标，压力越来越大
    mutating func continueAfterWin() {
        guard state.outcome == .won else { return }
        state.wonDay = state.endDay
        state.continuedAfterWin = true
        state.outcome = .playing
        state.endDay = nil
        news(LS("灯塔没有收手。各国政府也没有。"), .warn)
    }

    /// 无限模式（以及赢了接着玩）里，压力随时间越来越大
    var pressureScale: Double {
        guard state.isEndless else { return 1 }
        let start = Double(state.wonDay ?? 0)
        return 1 + max(0, state.day - start) / 600
    }

    var score: Int {
        let base = max(0, netWorth)
        if state.isEndless {
            let survived = Double(state.endDay ?? state.dayInt)
            return Int(base * 0.5 + survived * 4) + state.agent.heroActs * 40 + state.stars * 150
        }
        if state.outcome == .won {
            let speedBonus = max(0, 1500 - Double(state.endDay ?? state.dayInt)) / 1500
            return Int(base * (1 + speedBonus)) + state.stars * 150
        }
        return Int(base * 0.5)
    }

    // MARK: 事件

    private mutating func triggerRandomEvent() {
        let day = state.lastSettledDay
        let active = Set(state.effects.map(\.title))
        let eligible: [(EventDef, Double)] = cfg.events.compactMap { e in
            guard day >= e.minDay else { return nil }
            if e.kind == "chokepoint", let t = e.target, closedChokepoints.contains(t) { return nil }
            if let need = e.needsAlert, !state.countries.contains(where: { $0.alert >= need }) { return nil }
            if let need = e.needsHunt, state.agent.huntLevel < need { return nil }
            if active.contains(e.title) { return nil }
            return (e, e.weight)
        }
        guard let e = state.rng.weighted(eligible) else { return }
        startEvent(e)
    }

    /// 触发一个事件（自动测试和调试也会直接调用）
    mutating func startEvent(_ e: EventDef) {
        let day = Double(state.lastSettledDay)
        let n = world.countries.count
        var country: String? = nil, region: String? = nil
        var a: String? = nil, b: String? = nil
        var cost = 0.0

        func entered() -> [(Int, Double)] {
            (0..<n).compactMap { i in state.countries[i].penetration > 0.02 ? (i, state.countries[i].penetration) : nil }
        }

        switch e.kind {
        case "chokepoint":
            guard let t = e.target else { return }
            addEffect(kind: "chokepoint", days: e.days, target: t, value: 0, title: e.title)
            for i in state.routes.indices where state.routes[i].mode == .sea && state.routes[i].chokepoints.contains(t) {
                state.routes[i].needsReroute = true
            }
        case "fxCrash":
            let pick = state.rng.weighted(entered()) ?? state.rng.int(min(40, n))
            country = world.countries[pick].id
            addEffect(kind: "countryDemand", days: e.days, target: country, value: e.value ?? 0.6, title: fill(e.title, country: country))
        case "tradeWar":
            let top = (0..<n).sorted { state.econ[$0].gdp > state.econ[$1].gdp }.prefix(12).map { world.countries[$0].id }
            guard top.count >= 2 else { return }
            let i1 = state.rng.int(top.count)
            var i2 = state.rng.int(top.count - 1)
            if i2 >= i1 { i2 += 1 }
            a = top[i1]; b = top[i2]
            var eff = ActiveEffect(id: state.nextID, kind: "tariffWar", endsDay: day + Double(e.days), target: nil, value: e.value ?? 20, title: "")
            eff.targets = [a!, b!]
            eff.title = fill(e.title, a: a, b: b)
            state.nextID += 1
            state.effects.append(eff)
        case "demand":
            addEffect(kind: "demand", days: e.days, target: nil, value: e.value ?? 1, title: e.title)
        case "fta":
            let pick = state.rng.weighted(entered()) ?? state.rng.int(n)
            region = world.countries[pick].region
            addEffect(kind: "fta", days: e.days, target: region, value: 0, title: fill(e.title, region: region))
        case "borderClose":
            let land = state.routes.filter { $0.mode == .land }
            let regions = Array(Set(land.flatMap { ([$0.dest] + ($0.transit ?? [])).compactMap { def($0)?.region } }))
            guard !regions.isEmpty else { return }
            region = regions[state.rng.int(regions.count)]
            addEffect(kind: "borderClose", days: e.days, target: region, value: 0, title: fill(e.title, region: region))
        case "storm":
            let regions = Array(Set(state.routes.filter { $0.mode == .sea }.compactMap { def($0.dest)?.region }))
            region = regions.isEmpty ? world.countries[state.rng.int(n)].region : regions[state.rng.int(regions.count)]
            addEffect(kind: "storm", days: e.days, target: region, value: e.value ?? 0.6, title: fill(e.title, region: region))
        case "choice":
            if let need = e.needsAlert {
                guard let i = (0..<n).filter({ state.countries[$0].alert >= need }).max(by: { state.countries[$0].alert < state.countries[$1].alert }) else { return }
                country = world.countries[i].id
                region = world.countries[i].region
            }
            cost = max(2, (netWorth * 0.03).rounded())
        case "disaster":
            guard let pick = disasterCountry() else { return }
            country = world.countries[pick].id
            region = world.countries[pick].region
            cost = heroCost
        default:
            return
        }

        let title = fill(e.title, country: country, a: a, b: b, region: region, cost: cost)
        let text = fill(e.text, country: country, a: a, b: b, region: region, cost: cost)
        let choices = (e.choices ?? []).map { c -> ChoiceDef in
            var c = c
            c = ChoiceDef(label: fill(c.label, country: country, a: a, b: b, region: region, cost: cost), effects: c.effects,
                          requires: c.requires, hint: c.hint.map { fill($0, country: country, a: a, b: b, region: region, cost: cost) }, symbol: c.symbol)
            return c
        }
        let tone: NewsItem.Tone = e.kind == "demand" && (e.value ?? 1) > 1 ? .good : (e.kind == "fta" ? .good : (e.kind == "disaster" ? .info : .warn))
        news(title, tone, concept: e.concept)
        state.pending = PendingEvent(eventID: e.id, title: title, text: text, concept: e.concept, choices: choices,
                                     country: country, region: region, cost: cost, symbol: e.symbol)
    }

    private mutating func addEffect(kind: String, days: Int, target: String?, value: Double, title: String) {
        state.effects.append(ActiveEffect(id: state.nextID, kind: kind, endsDay: Double(state.lastSettledDay + days), target: target, value: value, title: title))
        state.nextID += 1
    }

    func regionName(_ r: String?) -> String {
        guard let r else { return "" }
        return world.countries.first { $0.region == r }?.regionName ?? r
    }

    func fill(_ s: String, country: String? = nil, a: String? = nil, b: String? = nil, region: String? = nil, cost: Double = 0) -> String {
        var t = L10n.shared.t(s)
        if let country { t = t.replacingOccurrences(of: "{country}", with: LD(name(country))) }
        if let a { t = t.replacingOccurrences(of: "{a}", with: LD(name(a))) }
        if let b { t = t.replacingOccurrences(of: "{b}", with: LD(name(b))) }
        if let region { t = t.replacingOccurrences(of: "{region}", with: regionName(region)) }
        t = t.replacingOccurrences(of: "{cost}", with: Money.format(cost))
        t = t.replacingOccurrences(of: "{cash}", with: Money.format(max(1, netWorth * 0.15)))
        return t
    }

    /// 处理事件卡上的选择（没有选项的事件传 nil）
    mutating func resolvePending(choice: Int?) {
        guard let p = state.pending else { return }
        if resolveConflictIfNeeded(p, choice: choice) { return }
        if resolveSpaceIfNeeded(p, choice: choice) { return }
        if resolveRiftIfNeeded(p, choice: choice) { return }
        // 1.18 国家经营
        if resolveNationDebt(p, choice: choice) || resolveVote(p, choice: choice) || resolveReport(p, choice: choice) || resolveAuction(p, choice: choice)
            || resolvePlanetDebt(p, choice: choice) || resolvePlanetAuction(p, choice: choice) { return }
        state.pending = nil
        guard let choice, choice >= 0, choice < p.choices.count else { return }
        // 条件不够的选项不能选；万一传进来了，就当没选
        if choiceBlockReason(p.choices[choice], in: p) != nil {
            state.pending = p
            return
        }
        let ci = p.country.flatMap { idx($0) }
        for ef in p.choices[choice].effects {
            if let ch = ef.chance, !state.rng.chance(ch) { continue }
            switch ef.type {
            case "cash":
                var v = ef.amount
                if ef.scaleCost == true { v *= p.cost }
                if let s = ef.scaleNetWorth { v *= max(1, netWorth * s) }
                state.cash += v
            case "influence":
                state.influence += ef.amount
            case "alert":
                if let ci { state.countries[ci].alert = min(100, max(0, state.countries[ci].alert + ef.amount)) }
            case "exposure":
                state.enforcement = min(100, state.enforcement + ef.amount * difficulty.enforcementScale)
                if let ci { state.countries[ci].alert = min(100, state.countries[ci].alert + 30) }
                news(LS("行贿的事被媒体曝光了，各国执法机构都盯上了你"), .bad)
            case "regionAlert":
                for i in state.countries.indices where world.countries[i].region == p.region && state.countries[i].penetration > 0 {
                    state.countries[i].alert = min(100, state.countries[i].alert + ef.amount)
                }
            case "pauseSmuggling":
                addEffect(kind: "smugglePause", days: Int(ef.amount), target: p.region, value: 0, title: LS("暂停{0}走私", regionName(p.region)))
            case "seizureBoost":
                addEffect(kind: "seizureBoost", days: Int(ef.amount), target: p.region, value: 1.6, title: LS("{0}联合严查", regionName(p.region)))
            case "passive":
                state.passiveAdjust += ef.amount
            case "reputation":
                gainReputation(ef.amount)
            case "ally":
                if let c = p.country { makeAlly(c) }
            case "enforcement":
                state.enforcement = min(100, max(0, state.enforcement + ef.amount * difficulty.enforcementScale))
            case "huntRadius":
                if state.agent.huntLevel >= 2 {
                    state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + ef.amount)
                }
            case "identityExposure":
                addExposure(ef.amount)
            default:
                applyGovernmentEffect(ef, pending: p)
            }
        }
    }

    // MARK: 新闻

    /// 1.4 及更早的存档：给安全屋补上城市，开市，放进对手集团
    mutating func upgradeToV4() {
        for i in state.safehouses.indices where state.safehouses[i].city == nil {
            let h = state.safehouses[i]
            let made = makeHouse(h.country, city: defaultSafehouseCity(h.country))
            state.safehouses[i].city = made.city
            state.safehouses[i].point = made.point
            state.safehouses[i].label = made.label
        }
        if state.agent.houseID == nil { state.agent.houseID = state.safehouses.first { $0.country == state.agent.location }?.id }
        if state.rivals == nil { setupRivals(count: cfg.business.rivals.count[state.difficultyID] ?? 3) }
        if state.market == nil { setupMarket() }
        if state.recruits == nil { refreshRecruits() }
        if state.expansion == nil {
            state.expansion = ExpansionState()
            if let id = state.agent.identity { state.ex.stats.identitiesUsed.insert(id) }
        }
    }

    mutating func news(_ text: String, _ tone: NewsItem.Tone, concept: String? = nil) {
        state.news.append(NewsItem(id: state.nextID, day: state.dayInt, text: text, tone: tone, concept: concept))
        state.nextID += 1
    }
}

// MARK: - 金额格式（单位：百万美元）

enum Money {
    static func format(_ m: Double) -> String {
        let a = abs(m)
        let sign = m < 0 ? "−" : ""
        if a >= 1000 { return sign + "$" + String(format: "%.2f", a / 1000) + "B" }
        if a >= 100 { return sign + "$" + String(format: "%.0f", a) + "M" }
        if a >= 10 { return sign + "$" + String(format: "%.1f", a) + "M" }
        return sign + "$" + String(format: "%.2f", a) + "M"
    }
}
