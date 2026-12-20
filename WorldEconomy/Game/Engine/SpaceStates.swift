import Foundation

// MARK: - 1.16 太空篇：星球上的国家和星城之间的贸易
// 在一颗星球上有满级前哨，就能在那里建国：那颗星球的星城不收你的税、轨道海关查得松、前哨多产，国库每天有收入。
// AI 商会也会在别的星球建国，那里的税和查缉会变严；和它们签贸易协定可以松一些。
// 前哨的太空资源除了运回地球，也可以直接运到别的星球上想要它的星城。

struct SpaceNation: Codable, Hashable, Identifiable {
    var body: String
    var name: String
    /// "me"：你的国家；否则是 AI 商会的 id
    var owner: String
    var ownerName: String
    var founded: Int
    /// 和你签了贸易协定（只对 AI 商会的国家有意义）
    var treaty: Bool = false
    /// 1.19：你的国家的账；AI 商会国家的账
    var econ: PlanetEcon? = nil
    var aiEcon: AIPlanetEcon? = nil
    var id: String { body }
    var mine: Bool { owner == "me" }
}

extension GameEngine {

    var statesDef: SpaceStatesDef? { spaceDef?.states }
    var spaceNations: [SpaceNation] { space?.nations ?? [] }
    func spaceNation(on body: String) -> SpaceNation? { spaceNations.first { $0.body == body } }
    var myPlanetStates: [SpaceNation] { spaceNations.filter(\.mine) }

    // MARK: 国家对税和查缉的影响

    func stateTaxMult(_ body: String) -> Double {
        guard let sd = statesDef, let n = spaceNation(on: body) else { return 1 }
        if n.mine { return max(0, 1 - sd.myTaxCut) }
        // 1.19：AI 商会的国家在重组期，税收不上来，比平时松
        if n.aiEcon?.distressUntil != nil { return min(1, n.treaty ? sd.treatyTax : sd.aiTax) }
        return n.treaty ? sd.treatyTax : sd.aiTax
    }

    func stateCustomsMult(_ body: String) -> Double {
        guard let sd = statesDef, let n = spaceNation(on: body) else { return 1 }
        if n.mine { return sd.myCustoms * securityCustomsMult(n) }
        if n.aiEcon?.distressUntil != nil { return 0.85 }
        return n.treaty ? sd.treatyCustoms : sd.aiCustoms
    }

    // MARK: 建国

    func stateName(_ body: String, ai: Bool) -> String {
        let list = statesDef?.names[body] ?? []
        if list.isEmpty { return LS("星球自由邦") }
        return list[min(list.count - 1, ai ? 1 : 0)]
    }

    func foundCost(_ body: String) -> Double { statesDef?.foundCost[body] ?? 300 }

    /// 这颗星球上最高的前哨等级
    func topOutpostLevel(_ body: String) -> Int {
        guard let d = spaceDef else { return 0 }
        return (space?.outposts ?? []).filter { d.colony($0.colony)?.body == body }.map(\.level).max() ?? 0
    }

    func canFoundState(_ body: String) -> String? {
        guard let sd = statesDef, let b = spaceDef?.body(body) else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if let n = spaceNation(on: body) {
            return n.mine ? LS("你已经在这里建国了") : LS("{0}已经被{1}占了", LD(b.name), n.ownerName)
        }
        if let until = space?.stateCooldown?[body], state.dayInt < until { return LS("{0}刚被清算过，第 {1} 天以后才能再建国", LD(b.name), until) }
        if topOutpostLevel(body) < sd.foundLevel { return LS("先在{0}有一座 {1} 级的前哨", LD(b.name), sd.foundLevel) }
        if state.cash < foundCost(body) { return LS("钱不够，要 {0}", Money.format(foundCost(body))) }
        if state.influence < sd.foundInfluence { return LS("影响力不够，要 {0}", Int(sd.foundInfluence)) }
        return nil
    }

    @discardableResult
    mutating func foundState(_ body: String) -> Bool {
        guard canFoundState(body) == nil, let sd = statesDef, let b = spaceDef?.body(body) else { return false }
        state.cash -= foundCost(body)
        state.influence -= sd.foundInfluence
        var n = SpaceNation(body: body, name: stateName(body, ai: false), owner: "me", ownerName: LS("你"), founded: state.dayInt)
        n.econ = freshPlanetEcon()
        withSpace { s in s.nations = (s.nations ?? []) + [n] }
        bumpPlanetStats { $0.founded += 1 }
        news(LS("你在{0}宣布建国：{1}。这颗星球的星城不再收你的税。", LD(b.name), LD(n.name)), .good)
        return true
    }

    // MARK: 贸易协定

    func canSignTreaty(_ body: String) -> String? {
        guard let sd = statesDef else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        guard let n = spaceNation(on: body), !n.mine else { return LS("这里没有别人的国家") }
        if n.treaty { return LS("已经签过了") }
        if state.cash < sd.treatyCost { return LS("钱不够，要 {0}", Money.format(sd.treatyCost)) }
        if state.influence < sd.treatyInfluence { return LS("影响力不够，要 {0}", Int(sd.treatyInfluence)) }
        return nil
    }

    @discardableResult
    mutating func signTreaty(_ body: String) -> Bool {
        guard canSignTreaty(body) == nil, let sd = statesDef, let n = spaceNation(on: body) else { return false }
        state.cash -= sd.treatyCost
        state.influence -= sd.treatyInfluence
        withSpace { s in
            if let i = s.nations?.firstIndex(where: { $0.body == body }) { s.nations?[i].treaty = true }
        }
        news(LS("你和{0}签了贸易协定，那里的税和查缉都松了一些", LD(n.name)), .good)
        return true
    }

    // MARK: 星城之间直达的航线

    /// 这座前哨的资源能运去哪些星城（别的星球上、想要这种资源的）
    func interDestinations(from colony: String) -> [ColonyDef] {
        guard let d = spaceDef, let c = d.colony(colony) else { return [] }
        return d.colonies.filter { $0.body != c.body && ($0.wants?[c.resource] ?? 0) > 0 }
            .sorted { ($0.wants?[c.resource] ?? 0) > ($1.wants?[c.resource] ?? 0) }
    }

    struct InterQuote: Hashable {
        var pods: Int
        var fuel: Double
        var sale: Double
        var tax: Double
        var days: Int
        var net: Double { sale - tax - fuel }
    }

    func interQuote(from: String, to: String) -> InterQuote? {
        guard let d = spaceDef, let sd = statesDef, let a = d.colony(from), let c = d.colony(to),
              let ba = colonyBody(a), let bc = colonyBody(c), let r = d.resource(a.resource) else { return nil }
        let pods = homePods(from)
        let sale = r.price * Double(pods) * (c.wants?[a.resource] ?? 1)
        let tax = sale * effectiveTax(c)
        let fuel = fuelCost(bc, pods: pods, slingshot: false) * sd.interFuel
        let days = max(6, Int((Double(ba.travelDays + bc.travelDays) * sd.interDays).rounded()))
        return InterQuote(pods: pods, fuel: fuel, sale: sale, tax: tax, days: days)
    }

    func canShipInter(from: String, to: String) -> String? {
        guard let d = spaceDef, d.states != nil, let c = d.colony(to), let bc = colonyBody(c) else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        guard let o = outpost(from) else { return LS("这里还没有前哨") }
        if o.stock < 1 { return LS("前哨还没攒够一舱货") }
        if !interDestinations(from: from).contains(where: { $0.id == to }) { return LS("那座星城不要这种资源") }
        if !windowOpen(bc) { return LS("{0}的发射窗口还没开，还要 {1} 天", LD(bc.name), daysToWindow(bc)) }
        if flightsInAir >= flightSlots { return LS("发射场同时只能有 {0} 班在天上，先升级发射场", flightSlots) }
        guard let q = interQuote(from: from, to: to) else { return LS("算不出价钱") }
        if state.cash < q.fuel { return LS("钱不够付燃料") }
        return nil
    }

    @discardableResult
    mutating func shipInter(from: String, to: String) -> Bool {
        guard canShipInter(from: from, to: to) == nil, let d = spaceDef, let a = d.colony(from), let c = d.colony(to),
              let r = d.resource(a.resource), let q = interQuote(from: from, to: to) else { return false }
        state.cash -= q.fuel
        withSpace { s in
            if let i = s.outposts.firstIndex(where: { $0.colony == from }) { s.outposts[i].stock -= Double(q.pods) }
        }
        let f = SpaceFlight(id: state.nextID, colony: to, outbound: true, good: r.id, pods: q.pods, value: r.price * Double(q.pods),
                            departDay: state.day, arriveDay: state.day + Double(q.days), smuggle: false, escort: false, slingshot: false, from: from)
        state.nextID += 1
        withSpace { $0.flights.append(f) }
        news(LS("{0} 舱{1}从{2}直接飞往{3}，{4} 天后到", q.pods, LD(r.name), LD(a.name), LD(c.name), q.days), .info)
        return true
    }

    /// 星城之间的货船到了
    mutating func interLand(_ f: SpaceFlight) {
        guard let d = spaceDef, let c = d.colony(f.colony), let from = f.from, let a = d.colony(from) else { return }
        let sale = f.value * (c.wants?[a.resource] ?? 1)
        let tax = sale * effectiveTax(c)
        state.cash += sale - tax
        state.totalRevenue += sale - tax
        withSpace { s in
            s.revenue += sale - tax
            s.landed += 1
            s.delivered = (s.delivered ?? [:]).merging([c.id: 1], uniquingKeysWith: +)
        }
        let rname = LD(d.resource(f.good)?.name ?? f.good)
        news(LS("{0} 舱{1}运到{2}，卖了 {3}，税 {4}", f.pods, rname, LD(c.name), Money.format(sale), Money.format(tax)), .good)
    }

    // MARK: 每天

    mutating func spaceStatesDaily() {
        guard let d = spaceDef, let sd = d.states, state.space != nil else { return }
        let day = state.dayInt

        // 你的国家和 AI 商会国家的账（1.19）
        planetEconDaily()

        // AI 商会建国
        let next = space?.nextAIStateDay ?? (sd.aiFirstDay + state.rng.int(40))
        if space?.nextAIStateDay == nil { withSpace { $0.nextAIStateDay = next } }
        guard day >= next else { return }
        let later = day + sd.aiEvery + state.rng.int(40)
        withSpace { $0.nextAIStateDay = later }
        let aiCount = spaceNations.filter { !$0.mine }.count
        let alive = rivalsAlive
        guard aiCount < sd.aiMax, !alive.isEmpty, SpaceSimFlags.aiStates else { return }
        let r = alive[state.rng.int(alive.count)]
        // 只挑你还没有前哨的星球
        let free = d.bodies.filter { spaceNation(on: $0.id) == nil && topOutpostLevel($0.id) == 0 }
        guard !free.isEmpty else { return }
        let b = free[state.rng.int(free.count)]
        var n = SpaceNation(body: b.id, name: stateName(b.id, ai: true), owner: r.id, ownerName: LD(r.name), founded: day)
        n.aiEcon = freshAIPlanetEcon(r)
        withSpace { s in s.nations = (s.nations ?? []) + [n] }
        news(LS("{0}在{1}宣布建国：{2}。那里的税和查缉都会变严，可以和它签贸易协定。", LD(r.name), LD(b.name), LD(n.name)), .bad)
    }
}
