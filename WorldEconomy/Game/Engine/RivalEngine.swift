import Foundation

// MARK: - 商战：AI 对手集团
// 几个对手集团各自在世界上铺生意，和你抢同一个国家的市场、打价格战、向警方举报你，
// 彼此之间也会互相拆台。你可以反击压价、举报它们、结盟，或者直接收购。
// 旁观模式下，你的集团也交给 AI，看几家互相厮杀。

enum RivalRelation: String, Codable { case rival, allied, acquired, destroyed }

struct RivalGroup: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var short: String
    var personality: String
    var hq: String
    var color: Int
    var cash: Double
    var presence: [String: Double]    // 国家 → 份额 0…1
    var heat: Double = 0              // 被执法盯上的程度 0…100
    var relation: RivalRelation = .rival
    var allyUntil: Int? = nil
    var priceWar: [String: Int] = [:] // 国家 → 价格战结束的日子
    var grudge: Double = 0            // 对你的敌意
    var lastMove: String? = nil       // 最近一步，界面上显示
    var peak: Double = 0
    // 1.9：AI 强度（1…5，nil 跟着难度走）和最近十天的势头
    var level: Int? = nil
    var trendFrom: Double? = nil
    var trend: Double? = nil
}

extension GameEngine {

    var rivalDef: RivalsDef { cfg.business.rivals }
    var rivals: [RivalGroup] { state.rivals ?? [] }
    var rivalsAlive: [RivalGroup] { rivals.filter { $0.relation == .rival || $0.relation == .allied } }
    func rival(_ id: String) -> RivalGroup? { rivals.first { $0.id == id } }

    func rivalsIn(_ country: String) -> [RivalGroup] {
        rivalsAlive.filter { ($0.presence[country] ?? 0) > 0.02 }
    }

    func rivalShare(_ r: RivalGroup) -> Int { r.presence.values.filter { $0 >= balance.branchThreshold }.count }

    /// 对手的估值（百万美元）
    func rivalValuation(_ r: RivalGroup) -> Double {
        var v = max(0, r.cash)
        for (c, p) in r.presence { if let i = idx(c) { v += p * state.econ[i].gdp / 1e12 * rivalDef.incomePerTrillion * 60 } }
        return v
    }

    func rivalIncome(_ r: RivalGroup) -> Double {
        var inc = 0.0
        for (c, p) in r.presence {
            guard let i = idx(c) else { continue }
            var x = p * state.econ[i].gdp / 1e12 * rivalDef.incomePerTrillion
            let mine = state.countries[i].penetration
            if mine > 0.02 { x *= 1 - rivalDef.competition * mine / (mine + p) }
            if let w = r.priceWar[c], w > state.dayInt { x *= 1 - rivalDef.priceWarCut }
            inc += x
        }
        return inc
    }

    /// 对手在这个国家对你收入的压制（1 = 没影响）
    func competitionFactor(_ country: String) -> Double {
        guard let ci = idx(country) else { return 1 }
        let mine = max(0.01, state.countries[ci].penetration)
        var f = 1.0
        for r in rivalsAlive {
            guard let p = r.presence[country], p > 0.02 else { continue }
            var cut = rivalDef.competition * p / (mine + p)
            if r.relation == .allied { cut *= 0.4 }
            f *= 1 - cut
            if let w = r.priceWar[country], w > state.dayInt { f *= 1 - rivalDef.priceWarCut }
        }
        return max(0.35, f)
    }

    // MARK: 开局

    mutating func setupRivals(count: Int) {
        guard count > 0 else { state.rivals = []; return }
        var pool = rivalDef.groups
        let big = world.countries.indices.sorted { state.econ[$0].gdp > state.econ[$1].gdp }.prefix(30)
            .map { world.countries[$0].id }.filter { $0 != state.hq }
        var hqs = big
        var out: [RivalGroup] = []
        for k in 0..<count {
            guard !pool.isEmpty, !hqs.isEmpty else { break }
            let g = pool.remove(at: state.rng.int(pool.count))
            // 总部之间别挤在一起
            let pick = hqs[state.rng.int(min(hqs.count, 12))]
            hqs.removeAll { $0 == pick || (def(pick)?.neighbors.contains($0) ?? false) }
            var r = RivalGroup(id: "R\(k + 1)", name: g.name, short: g.short, personality: g.personality, hq: pick, color: k,
                               cash: rivalDef.startCash, presence: [pick: rivalDef.startPresence])
            r.peak = rivalValuation(r)
            out.append(r)
        }
        state.rivals = out
    }

    // MARK: 你的应对

    var reportCost: Double { rivalDef.reportInfluence }

    func canCounter(_ id: String) -> String? {
        guard let r = rival(id), r.relation == .rival else { return LS("它已经不是对手了") }
        if sharedCountries(r).isEmpty { return LS("你们还没有在同一个国家碰面") }
        if state.cash < rivalDef.counterCost { return LS("资金不够") }
        return nil
    }

    func sharedCountries(_ r: RivalGroup) -> [String] {
        r.presence.filter { $0.value > 0.02 && (cstate($0.key)?.penetration ?? 0) > 0.02 }.map(\.key).sorted()
    }

    /// 压价反击：在所有碰面的国家打价格战，对手份额下降
    @discardableResult
    mutating func counter(_ id: String) -> Bool {
        guard canCounter(id) == nil, var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return false }
        state.cash -= rivalDef.counterCost
        for c in sharedCountries(rs[i]) {
            rs[i].presence[c] = max(0, (rs[i].presence[c] ?? 0) - 0.05)
            rs[i].priceWar[c] = state.dayInt + rivalDef.priceWarDays / 2
        }
        rs[i].grudge += 15
        state.rivals = rs
        shockStock(id, -0.05)
        news(LS("你在和{0}碰面的市场全线压价", rs[i].name), .info)
        return true
    }

    func canReport(_ id: String) -> String? {
        guard let r = rival(id), r.relation != .destroyed, r.relation != .acquired else { return LS("它已经不在了") }
        if r.relation == .allied { return LS("盟友不能举报") }
        if state.influence < reportCost { return LS("影响力不够，要 {0}", Int(reportCost)) }
        return nil
    }

    /// 举报对手：它被查得更紧、股价暴跌，但你也会被注意到
    @discardableResult
    mutating func report(_ id: String) -> Bool {
        guard canReport(id) == nil, var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return false }
        state.influence -= reportCost
        rs[i].heat = min(100, rs[i].heat + 25)
        for (c, p) in rs[i].presence { rs[i].presence[c] = max(0, p - 0.04) }
        rs[i].grudge += 25
        state.rivals = rs
        shockStock(id, -0.12 - state.rng.double() * 0.08)
        if let ci = idx(rs[i].hq) { state.countries[ci].alert = min(100, state.countries[ci].alert + 4) }
        news(LS("你匿名举报了{0}，它的仓库被查了好几处", rs[i].name), .info)
        checkRivalCollapse(id)
        return true
    }

    func allyCost(_ r: RivalGroup) -> Double { max(8, (rivalValuation(r) * rivalDef.allyShare).rounded()) }
    func acquireCost(_ r: RivalGroup) -> Double { max(rivalDef.acquireFloor ?? 40, (rivalValuation(r) * rivalDef.acquirePremium).rounded()) }

    func canAlly(_ id: String) -> String? {
        guard let r = rival(id), r.relation == .rival else { return LS("现在不能结盟") }
        if r.grudge > 60 { return LS("{0}还记着你的仇", r.short) }
        if state.cash < allyCost(r) { return LS("资金不够") }
        return nil
    }

    @discardableResult
    mutating func ally(_ id: String) -> Bool {
        guard canAlly(id) == nil, var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return false }
        state.cash -= allyCost(rs[i])
        rs[i].relation = .allied
        rs[i].allyUntil = state.dayInt + rivalDef.allyDays
        rs[i].priceWar = [:]
        state.rivals = rs
        news(LS("你和{0}握手言和，半年内互不拆台", rs[i].name), .good)
        return true
    }

    func canAcquire(_ id: String) -> String? {
        guard let r = rival(id), r.relation == .rival || r.relation == .allied else { return LS("现在不能收购") }
        if state.cash < acquireCost(r) { return LS("资金不够，要 {0}", Money.format(acquireCost(r))) }
        return nil
    }

    /// 收购：对手的市场变成你的渗透，股票退市
    @discardableResult
    mutating func acquire(_ id: String) -> Bool {
        guard canAcquire(id) == nil, var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return false }
        state.cash -= acquireCost(rs[i])
        for (c, p) in rs[i].presence {
            guard let ci = idx(c) else { continue }
            let before = state.countries[ci].penetration
            state.countries[ci].penetration = min(1, before + p * rivalDef.acquireKeep * (1 - before))
        }
        rs[i].relation = .acquired
        rs[i].presence = [:]
        state.ex.stats.takeovers += 1
        state.rivals = rs
        if var m = state.market, let k = m.stocks.firstIndex(where: { $0.id == id }) {
            m.stocks[k].price *= 1.25
            m.stocks[k].delisted = true
            state.market = m
        }
        state.influence += 2
        news(LS("你收购了{0}，它的网络并进了你的生意", rs[i].name), .good)
        return true
    }

    // MARK: 对手之间的数值

    mutating func boostRival(_ id: String, in country: String, by v: Double) {
        guard var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return }
        rs[i].presence[country] = min(1, (rs[i].presence[country] ?? 0) + v)
        state.rivals = rs
    }

    /// 截胡：对手在当地的份额被你抢走一部分
    mutating func hitRival(_ id: String, in country: String, by v: Double, gain: Double) {
        guard var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return }
        rs[i].presence[country] = max(0, (rs[i].presence[country] ?? 0) - v)
        rs[i].grudge += 10
        state.rivals = rs
        if let ci = idx(country) { state.countries[ci].penetration = min(1, state.countries[ci].penetration + gain) }
        shockStock(id, -0.04)
    }

    /// 打探到对手的底细：它在当地被查
    mutating func exposeRival(_ id: String, in country: String) {
        guard var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return }
        rs[i].heat = min(100, rs[i].heat + 8)
        state.rivals = rs
    }

    private mutating func checkRivalCollapse(_ id: String) {
        guard var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }), rs[i].relation != .destroyed else { return }
        let total = rs[i].presence.values.reduce(0, +)
        if rs[i].heat >= 100 || total < 0.02 || rs[i].cash < -40 {
            rs[i].relation = .destroyed
            rs[i].presence = [:]
            state.rivals = rs
            news(LS("{0}被各国联手查封，彻底倒了", rs[i].name), .warn)
        }
    }

    // MARK: 每日

    mutating func rivalsDaily() {
        updateRubber()
        guard var rs = state.rivals, !rs.isEmpty else { return }
        let day = state.dayInt
        let d = rivalDef
        let boost = state.isSpectator ? (d.spectatorBoost ?? 1) : 1
        for i in rs.indices where rs[i].relation == .rival || rs[i].relation == .allied {
            var r = rs[i]
            // 1.9：强度档位和动态平衡
            let lv = rivalLevelDef(r)
            let rb = rubberFactor(r.id)
            // 收入和开销
            let inc = rivalIncome(r) * (lv?.income ?? 1) * rb
            r.cash += inc - d.costPerCountry * Double(r.presence.count)
            // 份额自然增长
            for (c, p) in r.presence {
                guard let ci = idx(c) else { continue }
                let crowd = state.countries[ci].penetration + rs.filter { $0.id != r.id }.reduce(0) { $0 + ($1.presence[c] ?? 0) }
                let g = (d.growth ?? 0.004) * boost * (lv?.growth ?? 1) * rb * p * (1 - p) * max(0.1, 1 - crowd)
                r.presence[c] = min(1, p + g)
            }
            // 执法热度
            let size = r.presence.values.reduce(0, +)
            r.heat = max(0, r.heat + d.heatPerPresence * size * difficulty.enforcementScale * (lv?.heat ?? 1) - d.heatDecay)
            // 聪明的对手风头紧时会收手
            if r.heat > 60, state.rng.chance(lv?.smart ?? 0) { r.heat = max(0, r.heat - 0.4) }
            // 结盟到期
            if r.relation == .allied, let u = r.allyUntil, day >= u {
                r.relation = .rival
                r.allyUntil = nil
                news(LS("你和{0}的盟约到期了", r.name), .info)
            }
            // 扩张：份额高的国家往邻国铺，有钱就跳去大经济体
            let expand = boost * d.expandChance * (lv?.expand ?? 1) * (r.personality == "expansion" ? 1.6 : r.personality == "cautious" ? 0.7 : 1)
            if r.cash > 12 && state.rng.chance(expand) {
                var target: String?
                let strong = r.presence.filter { $0.value > 0.2 }.map(\.key).sorted()
                if !strong.isEmpty && state.rng.chance(0.6) {
                    let from = strong[state.rng.int(strong.count)]
                    let nbs = (def(from)?.neighbors ?? []).filter { r.presence[$0] == nil }
                    if !nbs.isEmpty { target = nbs[state.rng.int(nbs.count)] }
                }
                if target == nil, state.rng.chance((lv?.smart ?? 0) * 0.7) {
                    // 挑没人抢的大市场
                    target = world.countries.indices.filter { r.presence[world.countries[$0].id] == nil }.max { a, b in
                        let ca = state.countries[a].penetration + rs.reduce(0) { $0 + ($1.presence[world.countries[a].id] ?? 0) }
                        let cb = state.countries[b].penetration + rs.reduce(0) { $0 + ($1.presence[world.countries[b].id] ?? 0) }
                        return state.econ[a].gdp / (1 + 3 * ca) < state.econ[b].gdp / (1 + 3 * cb)
                    }.map { world.countries[$0].id }
                }
                if target == nil {
                    let cands: [(String, Double)] = world.countries.indices.compactMap { k in
                        let id = world.countries[k].id
                        return r.presence[id] == nil ? (id, sqrt(max(1, state.econ[k].gdp / 1e9))) : nil
                    }
                    target = state.rng.weighted(cands)
                }
                if let t = target {
                    r.presence[t] = d.entryPresence ?? 0.03
                    r.cash -= d.entryCost ?? 8
                    r.lastMove = LS("进入{0}", name(t))
                }
            }
            r.peak = max(r.peak, rivalValuation(r))
            rs[i] = r
        }
        state.rivals = rs

        // 对手出手
        for i in rs.indices {
            let r = rival(rs[i].id) ?? rs[i]
            guard r.relation == .rival || r.relation == .allied else { continue }
            let lv = rivalLevelDef(r)
            let mult = (r.personality == "aggressive" ? 1.6 : r.personality == "cautious" ? 0.6 : 1) * (lv?.action ?? 1)
            // 风头紧的时候，聪明的对手先不出手
            if r.heat > 70, state.rng.chance(lv?.smart ?? 0) { continue }
            guard state.rng.chance(d.actionChance * mult * (1 + r.grudge / 100)) else { continue }
            let shared = sharedCountries(r)
            // 对其他对手
            var others = rivalsAlive.filter { $0.id != r.id }
            let smart = state.rng.chance(lv?.smart ?? 0)
            var hitPlayer = r.relation == .rival && !shared.isEmpty && (others.isEmpty || state.rng.chance(0.55 + r.grudge / 200))
            if smart {
                // 专打领头的那个
                let top = others.max { rivalValuation($0) < rivalValuation($1) }
                let meAhead = netWorth >= (top.map { rivalValuation($0) } ?? 0)
                hitPlayer = r.relation == .rival && !shared.isEmpty && (meAhead || top == nil)
                if let top, !hitPlayer { others = [top] }
            }
            if hitPlayer {
                let c = shared[state.rng.int(shared.count)]
                if state.rng.chance(0.55) {
                    // 价格战
                    let mv = LS("在{0}压价", name(c))
                    rivalUpdate(r.id) { $0.priceWar[c] = day + d.priceWarDays; $0.lastMove = mv }
                    news(LS("{0}在{1}大幅压价，抢你的客户", r.name, name(c)), .warn)
                } else {
                    // 举报你
                    if let ci = idx(c) {
                        state.countries[ci].alert = min(100, state.countries[ci].alert + d.reportAlert)
                        bumpOversight(ci, .police, 0.3)
                    }
                    state.enforcement = min(100, state.enforcement + d.reportEnforcement * difficulty.enforcementScale)
                    let mv = LS("向{0}警方举报你", name(c))
                    rivalUpdate(r.id) { $0.lastMove = mv }
                    news(LS("{0}向{1}警方匿名举报了你的货", r.name, name(c)), .bad)
                    // 偶尔挖你的代理人
                    if var ops = state.operatives, let k = ops.indices.filter({ ops[$0].status == .idle }).first {
                        ops[k].loyalty = max(0, ops[k].loyalty - 12)
                        state.operatives = ops
                    }
                }
            } else if !others.isEmpty {
                let o = others[state.rng.int(others.count)]
                let common = r.presence.keys.filter { (o.presence[$0] ?? 0) > 0.02 }.sorted()
                if let c = common.first {
                    if state.rng.chance(0.5) {
                        rivalUpdate(o.id) { $0.presence[c] = max(0, ($0.presence[c] ?? 0) - 0.06) }
                        let mv = LS("在{0}和{1}打价格战", name(c), o.short)
                        rivalUpdate(r.id) { $0.priceWar[c] = day + d.priceWarDays; $0.lastMove = mv }
                        news(LS("{0}和{1}在{2}打起了价格战", r.name, o.name, name(c)), .info)
                    } else {
                        rivalUpdate(o.id) { $0.heat = min(100, $0.heat + 18) }
                        rivalUpdate(r.id) { $0.lastMove = LS("举报了{0}", o.short) }
                        shockStock(o.id, -0.08)
                        news(LS("{0}举报了{1}", r.name, o.name), .info)
                        checkRivalCollapse(o.id)
                    }
                } else if r.cash > rivalValuation(o) * 1.4 && state.rng.chance(0.25) {
                    // 大鱼吃小鱼
                    let price = rivalValuation(o)
                    rivalUpdate(r.id) { me in
                        for (c, p) in o.presence { me.presence[c] = min(1, (me.presence[c] ?? 0) + p * 0.6) }
                        me.cash -= price
                        me.lastMove = LS("收购了{0}", o.short)
                    }
                    rivalUpdate(o.id) { $0.relation = .destroyed; $0.presence = [:] }
                    news(LS("{0}吞并了{1}", r.name, o.name), .warn)
                }
            }
        }
        for r in rivals { checkRivalCollapse(r.id) }
        // 敌意慢慢淡去
        if var rs2 = state.rivals {
            for i in rs2.indices { rs2[i].grudge = max(0, rs2[i].grudge - 0.15) }
            state.rivals = rs2
        }
    }

    mutating func rivalUpdate(_ id: String, _ f: (inout RivalGroup) -> Void) {
        guard var rs = state.rivals, let i = rs.firstIndex(where: { $0.id == id }) else { return }
        f(&rs[i])
        state.rivals = rs
    }

    /// 旁观和普通模式都用：现在谁领先（你的集团 + 各对手）
    var standings: [(name: String, value: Double, countries: Int, alive: Bool, me: Bool)] {
        var out = [(name: LS("暗流（灯塔）"), value: netWorth, countries: countriesAtTarget, alive: !state.outcome.isOver || state.outcome == .won, me: true)]
        for r in rivals where r.relation != .acquired {
            out.append((r.name, rivalValuation(r), rivalShare(r), r.relation != .destroyed, false))
        }
        return out.sorted { $0.value > $1.value }
    }
}
