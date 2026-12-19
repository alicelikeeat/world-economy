import Foundation

// MARK: - 1.9 建国
// 渗透够深以后，暗流可以建立自己的国家：特区、代理政权或者公海城邦。
// 国家有国库、法律、护照、民心和外交承认；军队只用来威慑、护航和守边界，
// 小规模冲突由玩家拍板，结果多半是钱的问题。AI 商会也可能建国。

struct Nation: Codable, Hashable {
    var name: String
    var method: String            // zone / proxy / seastead
    var host: String              // 所在（或依附）的国家
    var capital: GeoPoint
    var capitalName: String
    var foundedDay: Int
    var radiusKm: Double
    var treasury: Double = 0
    var incomeToday: Double = 0
    var upkeepToday: Double = 0
    var tariff: Double = 0.05
    var laws: [String] = []
    var passports = 0
    var lastPassportDay = -999
    var support: Double
    var legitimacy: Double
    var leverage: Double
    var recognized: [String] = []
    var sanctions: [String] = []
    var stateFaith: String? = nil
    var units: [String: Int] = [:]
    var mercs: [String: Int] = [:]
    var minister: Int? = nil
    var lastLobbyDay = -999
    var lastSpecialDay = -999
    var conflicts = 0
    var conflictsWon = 0
    var nextConflictDay: Int
    var unpaidDays = 0
    /// 1.18 国家经营的账本（老存档里没有，第一次用到时补上）
    var econ: NationEcon? = nil
}

enum NationStance: String, Codable { case hostile, allied }

struct RivalNation: Codable, Hashable, Identifiable {
    var id: String                // 对手集团的 id
    var name: String
    var group: String             // 集团名
    var method: String
    var host: String
    var capital: GeoPoint
    var capitalName: String
    var foundedDay: Int
    var radiusKm: Double
    var power: Double
    var color: Int
    var stance: NationStance = .hostile
    /// 1.18 AI 国家的账
    var econ: RivalEcon? = nil
}

struct NationPlot: Codable, Hashable {
    var rival: String
    var host: String
    var day: Int                  // 哪天建成
    var spotted: Bool
}

struct NationWorld: Codable, Hashable {
    var mine: Nation? = nil
    var rivals: [RivalNation] = []
    var plots: [NationPlot] = []
    var fallen: [String] = []
    var lastDiplomacyDay = 0
    var warnedSupport = false
    /// 1.18：统计、拍来的资产、清算后多久能再建国、违约过几次
    var stats: NationStats? = nil
    var holdings: [NationHolding]? = nil
    var cooldownUntil: Int? = nil
    var defaultRecord: Int? = nil
}

/// 建国条件里的一项
struct NationCheck: Hashable {
    let text: String
    let ok: Bool
}

extension GameEngine {

    var nationDef: NationDef? { cfg.nation }
    var nationWorld: NationWorld { state.nations ?? NationWorld() }
    var myNation: Nation? { state.nations?.mine }
    var rivalNations: [RivalNation] { state.nations?.rivals ?? [] }

    private mutating func withNation(_ f: (inout Nation) -> Void) {
        guard var w = state.nations, var n = w.mine else { return }
        f(&n)
        w.mine = n
        state.nations = w
    }

    private mutating func withWorld(_ f: (inout NationWorld) -> Void) {
        var w = nationWorld
        f(&w)
        state.nations = w
    }

    // MARK: 条件

    /// 可以当国家所在地的国家：分部、渗透够深、安全屋够多
    var nationHosts: [String] {
        guard let d = nationDef else { return [] }
        return origins.filter { id in
            (cstate(id)?.penetration ?? 0) >= d.minPenetration && houses(in: id).count >= d.minSafehouses
        }.sorted { (cstate($0)?.penetration ?? 0) > (cstate($1)?.penetration ?? 0) }
    }

    /// 离满足条件最近的国家，用来显示还差什么
    var nationCandidate: String {
        if let h = nationHosts.first { return h }
        return origins.max { a, b in
            let pa = (cstate(a)?.penetration ?? 0) + 0.05 * Double(houses(in: a).count)
            let pb = (cstate(b)?.penetration ?? 0) + 0.05 * Double(houses(in: b).count)
            return pa < pb
        } ?? state.hq
    }

    var nationTargetWorth: Double { difficulty.targetNetWorth * (nationDef?.netWorthShare ?? 0.5) }

    func nationChecks(_ host: String) -> [NationCheck] {
        guard let d = nationDef else { return [] }
        let pen = cstate(host)?.penetration ?? 0
        let h = houses(in: host).count
        return [
            NationCheck(text: LS("{0}渗透 {1}%，要 {2}%", name(host), Int(pen * 100), Int(d.minPenetration * 100)), ok: pen >= d.minPenetration),
            NationCheck(text: LS("{0}有 {1} 间安全屋，要 {2} 间", name(host), h, d.minSafehouses), ok: h >= d.minSafehouses),
            NationCheck(text: LS("身家 {0}，要 {1}", Money.format(netWorth), Money.format(nationTargetWorth)), ok: netWorth >= nationTargetWorth),
            NationCheck(text: state.agent.huntLevel >= 3 ? LS("灯塔正被全力追捕，先躲过这一阵") : LS("灯塔没有被全力追捕"), ok: state.agent.huntLevel < 3),
        ]
    }

    func nationCost(_ method: NationMethodDef) -> Double {
        max(method.minCost, (netWorth * method.costShare).rounded())
    }

    /// 代理政权要靠的人：所在国家里级别最高的代理人
    func proxyFigure(_ host: String) -> Operative? {
        activeOperatives.filter { $0.country == host && tier($0) >= 3 }.max { tier($0) < tier($1) }
    }

    func proxyChance(_ host: String) -> Double {
        guard let d = nationDef, let o = proxyFigure(host) else { return 0 }
        let base = d.method("proxy").chance ?? 0.55
        return min(0.9, base + 0.08 * Double(tier(o) - 3) + state.agent.reputation / 400 + (o.loyalty - 60) / 400)
    }

    func canFoundNation(_ method: String, host: String) -> String? {
        guard let d = nationDef else { return LS("这个版本没有建国") }
        if myNation != nil { return LS("你已经有一个国家了") }
        if let cd = nationWorld.cooldownUntil, cd > state.dayInt { return LS("上一个国家刚清算完，还要等 {0} 天才能再建", cd - state.dayInt) }
        if state.outcome.isOver { return LS("这一局已经结束") }
        if let bad = nationChecks(host).first(where: { !$0.ok }) { return bad.text }
        let m = d.method(method)
        if state.cash < nationCost(m) { return LS("现金不够，要 {0}", Money.format(nationCost(m))) }
        if method == "proxy" && proxyFigure(host) == nil { return LS("{0}要有一个三级以上的代理人（州长、部长、总统一类）", name(host)) }
        if method == "seastead" && world.country(host)?.port == nil { return LS("{0}没有港口，海上城邦建不起来", name(host)) }
        return nil
    }

    func nearestSeastead(_ host: String) -> SeasteadSpot? {
        guard let d = nationDef, let c = world.country(host) else { return nil }
        let p = GeoPoint(lat: c.label[0], lon: c.label[1])
        return d.seasteads.min { Geo.distanceKm($0.point, p) < Geo.distanceKm($1.point, p) }
    }

    /// 建国。返回 nil 表示成功，否则是失败的原因（代理政权可能失手）
    @discardableResult
    mutating func foundNation(_ method: String, host: String, name nationName: String) -> String? {
        if let r = canFoundNation(method, host: host) { return r }
        guard let d = nationDef else { return LS("这个版本没有建国") }
        let m = d.method(method)
        let cost = nationCost(m)
        let day = state.dayInt

        if method == "proxy" {
            let p = proxyChance(host)
            if !state.rng.chance(p), let o = proxyFigure(host) {
                state.cash -= (cost * 0.5).rounded()
                if var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == o.id }) {
                    ops[i].status = .arrested
                    ops[i].releaseDay = day + 120
                    state.operatives = ops
                }
                state.enforcement = min(100, state.enforcement + 6 * difficulty.enforcementScale)
                if let i = idx(host) { state.countries[i].alert = min(100, state.countries[i].alert + 35) }
                addExposure(15)
                news(LS("「{0}」在{1}夺权失败被捕，花掉的 {2} 打了水漂", o.codename, name(host), Money.format((cost * 0.5).rounded())), .bad)
                return LS("上台失败了：「{0}」被捕", o.codename)
            }
        }

        var capital: GeoPoint
        var capitalName: String
        switch method {
        case "seastead":
            let s = nearestSeastead(host)
            capital = s?.point ?? GeoPoint(lat: 0, lon: 0)
            capitalName = s?.name ?? LS("海上城邦")
        case "proxy":
            let c = world.country(host)
            capital = c.map { GeoPoint(lat: $0.label[0], lon: $0.label[1]) } ?? GeoPoint(lat: 0, lon: 0)
            capitalName = LS("{0}首都", name(host))
        default:
            let h = houses(in: host).first
            let c = world.country(host)
            capital = h?.point ?? c.map { GeoPoint(lat: $0.label[0], lon: $0.label[1]) } ?? GeoPoint(lat: 0, lon: 0)
            capitalName = LS("{0}特区", h?.city ?? name(host))
        }

        state.cash -= cost
        state.enforcement = min(100, state.enforcement + m.enforcement * difficulty.enforcementScale)
        var n = Nation(name: nationName, method: method, host: host, capital: capital, capitalName: capitalName,
                       foundedDay: day, radiusKm: m.radiusKm, support: m.support, legitimacy: m.legitimacy,
                       leverage: m.leverage, nextConflictDay: day + (d.conflictEvery.first ?? 45))
        // 盟友先承认
        n.recognized = state.agent.allies.filter { $0 != host }.prefix(4).map { $0 }
        n.econ = freshEcon(method: method)
        if method == "zone", let i = idx(host) { state.countries[i].alert = max(0, state.countries[i].alert - 20) }
        withWorld { w in
            w.mine = n
            w.warnedSupport = false
            var st = w.stats ?? NationStats()
            st.founded += 1
            w.stats = st
        }
        gainReputation(8)
        switch method {
        case "seastead": news(LS("{0}在公海的{1}升起了旗帜", nationName, capitalName), .good)
        case "proxy": news(LS("{0}换了主人：从今天起它叫{1}", name(host), nationName), .good)
        default: news(LS("{0}同意设立{1}，{2}成立了", name(host), capitalName, nationName), .good)
        }
        if !n.recognized.isEmpty { news(LS("{0}第一时间承认了{1}", n.recognized.map { name($0) }.joined(separator: LS("、")), nationName), .good) }
        return nil
    }

    // MARK: 国家的效果

    /// 国家的法律和军队对全局效果的加成（叠进 effect）
    func nationEffect(_ key: String) -> Double {
        guard let n = myNation, let d = nationDef else { return 0 }
        var v = 0.0
        for l in n.laws { v += d.law(l)?.effects[key] ?? 0 }
        for (u, c) in n.units { v += (d.unit(u)?.effects[key] ?? 0) * Double(c) }
        for (u, c) in n.mercs { v += (d.unit(u)?.effects[key] ?? 0) * Double(c) }
        return v
    }

    func lawSum(_ key: String) -> Double {
        guard let n = myNation, let d = nationDef else { return 0 }
        return n.laws.reduce(0) { $0 + (d.law($1)?.effects[key] ?? 0) }
    }

    func unitCount(_ id: String) -> Int { (myNation?.units[id] ?? 0) + (myNation?.mercs[id] ?? 0) }
    var totalUnits: Int { (myNation?.units.values.reduce(0, +) ?? 0) + (myNation?.mercs.values.reduce(0, +) ?? 0) }

    var defenseMinister: Operative? { myNation?.minister.flatMap { id in activeOperatives.first { $0.id == id } } }

    /// 军力：常备军、雇佣兵和国防部长的本事
    var nationPower: Double {
        guard let n = myNation, let d = nationDef else { return 0 }
        var p = 0.0
        for (u, c) in n.units { p += (d.unit(u)?.power ?? 0) * Double(c) }
        for (u, c) in n.mercs { p += (d.unit(u)?.power ?? 0) * Double(c) * 1.1 }
        if let m = defenseMinister { p *= 1 + 0.1 * Double(tier(m)) }
        p *= max(0.5, 1 + 0.5 * budgetEffect("security"))
        return p
    }

    /// 经过国家的航线
    var nationRoutes: Int {
        guard let n = myNation else { return 0 }
        return state.routes.filter { $0.origin == n.host || $0.dest == n.host || ($0.transit ?? []).contains(n.host) }.count
    }

    var nationIncome: Double {
        guard let n = myNation else { return 0 }
        var base: Double
        if n.method == "seastead" {
            base = 0.6 + 0.15 * Double(nationRoutes)
        } else {
            let gdp = idx(n.host).map { state.econ[$0].gdp } ?? 0
            base = 0.3 + gdp / 1e12 * 0.25 + 0.12 * Double(nationRoutes)
        }
        base *= pow(max(0.01, n.tariff) / 0.05, 0.8) * (1 + lawSum("income"))
        base += lawSum("flat")
        base += lawSum("deposit") * 0.4 * Double(rivalsIn(n.host).count + 1)
        base *= max(0.2, 1 - 0.08 * Double(n.sanctions.count))
        return max(0, base)
    }

    var nationUpkeep: Double {
        guard let n = myNation, let d = nationDef else { return 0 }
        var u = 0.0
        for (id, c) in n.units { u += (d.unit(id)?.upkeep ?? 0) * Double(c) }
        for (id, c) in n.mercs { u += (d.unit(id)?.upkeep ?? 0) * Double(c) * d.mercMult }
        return u
    }

    /// 民心会慢慢靠近的值
    var supportTarget: Double {
        guard let n = myNation, let d = nationDef else { return 50 }
        var t = d.method(n.method).support
        t += lawSum("support")
        t -= max(0, n.tariff - 0.05) * 120
        t += min(10, Double(n.recognized.count))
        t -= 3 * Double(n.sanctions.count)
        if n.stateFaith != nil { t += d.stateFaith.support }
        t -= d.conscriptSupport * Double(n.units.values.reduce(0, +))
        if n.unpaidDays > 0 { t -= 15 }
        // 1.18：公共服务预算、通胀、重组
        t += 12 * budgetEffect("services")
        t -= (n.econ?.inflation ?? 0)
        if n.econ?.distress != nil { t -= 10 }
        if state.agent.huntLevel >= 2 { t -= 5 }
        return min(100, max(0, t))
    }

    // MARK: 每天

    mutating func nationDaily() {
        guard let d = nationDef else { return }
        let day = state.dayInt
        rivalNationsDaily()
        // 1.18：拍来的海外资产每天给集团一点钱；AI 国家每 10 天算一次账
        state.cash += holdingsIncome
        if day % 10 == 5 { rivalEconRound() }
        guard myNation != nil else { return }

        // 1.18：国库、预算、国债、货币、居民都在国家经营里算
        nationEconDaily()
        guard let n = myNation else { return }

        // 民心和正统
        let target = supportTarget
        withNation {
            $0.support += (target - $0.support) * 0.03
            $0.legitimacy = min(100, max(0, $0.legitimacy + 0.04 + 0.01 * Double($0.recognized.count) - 0.03 * Double($0.sanctions.count)))
            $0.leverage = min(100, max(0, $0.leverage + ($0.leverage < 40 ? 0.05 : -0.02)))
        }

        // 国教
        if let f = n.stateFaith {
            var w = faithWorld
            w.favor[f] = min(100, (w.favor[f] ?? 50) + d.stateFaith.favor)
            if let o = faithDef(f)?.opposes { w.favor[o] = max(0, (w.favor[o] ?? 50) + d.stateFaith.opposeFavor) }
            state.faith = w
        }

        // 外交：每十天一轮
        if day - nationWorld.lastDiplomacyDay >= 10 {
            withWorld { $0.lastDiplomacyDay = day }
            diplomacyRound()
        }

        // 民心太低会政变
        let s = myNation?.support ?? 50
        if s < 30 && !nationWorld.warnedSupport {
            withWorld { $0.warnedSupport = true }
            news(LS("{0}民心只剩 {1}，街上开始有人喊口号了", n.name, Int(s)), .warn)
        } else if s > 40 && nationWorld.warnedSupport {
            withWorld { $0.warnedSupport = false }
        }
        // 1.18：民心太低时，居民要求投票（代替原来的政变，没有伤亡）
        if s < 20 {
            var p = 0.025
            if let m = defenseMinister { p *= max(0.3, 1 - 0.15 * Double(tier(m))) }
            if state.rng.chance(p) { offerVote(); if myNation == nil { return } }
        }

        // 小冲突
        if let mine = myNation, day >= mine.nextConflictDay, !state.blocked {
            spawnConflict()
        }

        // 赢：足够多的国家承认
        if let mine = myNation, mine.recognized.count >= d.recognizeWin, !state.isEndless, !state.isSpectator {
            news(LS("{0} 个国家承认了{1}，暗流从地下走到了台前", mine.recognized.count, mine.name), .good)
            finish(.won)
        }
    }

    /// 国家倒台：国库没了，执法压力上来
    mutating func nationFalls(_ why: String) {
        guard let n = myNation else { return }
        withWorld {
            $0.mine = nil
            $0.fallen.append(n.name)
        }
        state.enforcement = min(100, state.enforcement + 8 * difficulty.enforcementScale)
        if let i = idx(n.host) { state.countries[i].alert = min(100, state.countries[i].alert + 25) }
        addExposure(20)
        news(LS("{0}，国库里的 {1} 一分没剩", why, Money.format(max(0, n.treasury))), .bad)
    }

    private mutating func diplomacyRound() {
        guard let n = myNation, let d = nationDef else { return }
        let lawSanction = lawSum("sanction")
        var newRec: [String] = []
        var newSan: [String] = []
        var lifted: [String] = []
        for (i, c) in world.countries.enumerated() where c.id != n.host {
            let cs = state.countries[i]
            if n.recognized.contains(c.id) || n.sanctions.contains(c.id) {
                if n.sanctions.contains(c.id), cs.alert < 30, state.rng.chance(0.2) { lifted.append(c.id) }
                continue
            }
            let ally = state.agent.allies.contains(c.id)
            if cs.penetration >= balance.branchThreshold || ally {
                var p = 0.012 + n.legitimacy / 900 + (ally ? 0.05 : 0)
                if activeOperatives.contains(where: { $0.country == c.id && tier($0) >= 3 }) { p += 0.03 }
                if cs.alert > 60 { p *= 0.3 }
                p *= max(0.3, 1 + budgetEffect("lobby"))
                if state.rng.chance(p) { newRec.append(c.id); continue }
            }
            if cs.alert >= 60 && state.econ[i].gdp > 2e11 {
                var p = 0.02 + lawSanction * 0.08 + state.enforcement / 600
                p *= max(0.4, 1 - 0.3 * budgetEffect("lobby") - 0.3 * budgetEffect("customs"))
                if state.rng.chance(p) { newSan.append(c.id) }
            }
        }
        newRec = Array(newRec.prefix(1))
        newSan = Array(newSan.prefix(1))
        withNation {
            $0.recognized += newRec
            $0.sanctions += newSan
            $0.sanctions.removeAll { lifted.contains($0) }
        }
        for c in newRec { news(LS("{0}正式承认了{1}", name(c), n.name), .good) }
        for c in newSan { news(LS("{0}宣布制裁{1}，和它的贸易要多交钱", name(c), n.name), .bad) }
        for c in lifted { news(LS("{0}解除了对{1}的制裁", name(c), n.name), .good) }
        // 立法吸引来的钱也会引来注意
        if lawSanction > 0.5 { state.enforcement = min(100, state.enforcement + 0.2 * lawSanction) }
        _ = d
    }

    // MARK: 玩家操作：财政和法律

    func canSetTariff(_ v: Double) -> String? { myNation == nil ? LS("还没有国家") : (v < 0 || v > 0.3 ? LS("关税在 0 到 30% 之间") : nil) }

    mutating func setNationTariff(_ v: Double) {
        guard canSetTariff(v) == nil else { return }
        withNation { $0.tariff = (v * 100).rounded() / 100 }
    }

    func canWithdraw(_ amount: Double) -> String? {
        guard let n = myNation else { return LS("还没有国家") }
        return n.treasury < amount ? LS("国库没有这么多钱") : nil
    }

    /// 从国库往公司账上拿钱：钱干净了，但大国会注意
    mutating func withdrawTreasury(_ amount: Double) {
        guard canWithdraw(amount) == nil else { return }
        withNation { $0.treasury -= amount }
        state.cash += amount
        state.enforcement = min(100, state.enforcement + amount / 120)
        news(LS("从国库调了 {0} 到公司账上", Money.format(amount)), .info)
    }

    func canDeposit(_ amount: Double) -> String? {
        myNation == nil ? LS("还没有国家") : (state.cash < amount ? LS("现金不够") : nil)
    }

    mutating func depositTreasury(_ amount: Double) {
        guard canDeposit(amount) == nil else { return }
        state.cash -= amount
        withNation { $0.treasury += amount }
    }

    func canEnact(_ law: String) -> String? {
        guard let n = myNation, let d = nationDef, let l = d.law(law) else { return LS("还没有国家") }
        if n.laws.contains(law) { return nil }
        if n.treasury < l.cost { return LS("国库要 {0}", Money.format(l.cost)) }
        return nil
    }

    /// 颁布或者废除一条法律
    mutating func toggleLaw(_ law: String) {
        guard let n = myNation, let d = nationDef, let l = d.law(law) else { return }
        if n.laws.contains(law) {
            withNation { $0.laws.removeAll { $0 == law } }
            news(LS("{0}废除了「{1}」", n.name, l.name), .info)
            return
        }
        guard canEnact(law) == nil else { return }
        withNation { $0.treasury -= l.cost; $0.laws.append(law) }
        news(LS("{0}颁布了「{1}」", n.name, l.name), .good)
    }

    var passportCooldownLeft: Int {
        guard let n = myNation, let d = nationDef else { return 0 }
        return max(0, n.lastPassportDay + d.passportCooldown - state.dayInt)
    }

    func canIssuePassport() -> String? {
        guard myNation != nil else { return LS("还没有国家") }
        if passportCooldownLeft > 0 { return LS("还要等 {0} 天", passportCooldownLeft) }
        return nil
    }

    /// 给灯塔发一本真护照：身份暴露度大降，包围圈缩小
    mutating func issuePassport() {
        guard canIssuePassport() == nil, let d = nationDef, let n = myNation else { return }
        let day = state.dayInt
        withNation {
            $0.passports += 1
            $0.lastPassportDay = day
            $0.treasury += d.passportFee
        }
        state.agent.exposure = max(0, state.agent.exposure - 30)
        if state.agent.huntLevel >= 1 { state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius * 1.3) }
        if n.passports + 1 > d.passportBlacklist {
            state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
            news(LS("{0}的护照发得太多，几个大国把它列进了黑名单", n.name), .warn)
        } else {
            news(LS("灯塔拿到了一本{0}的外交护照，追捕的人又跟丢了", n.name), .good)
        }
    }

    var lobbyCooldownLeft: Int {
        guard let n = myNation, let d = nationDef else { return 0 }
        return max(0, n.lastLobbyDay + d.lobbyCooldown - state.dayInt)
    }

    /// 可以去游说的国家：还没承认的、或者在制裁你的
    var lobbyTargets: [String] {
        guard let n = myNation else { return [] }
        let cands = world.countries.map(\.id).filter { $0 != n.host && !n.recognized.contains($0) }
        return cands.sorted {
            let a = (cstate($0)?.penetration ?? 0) + (n.sanctions.contains($0) ? 1 : 0)
            let b = (cstate($1)?.penetration ?? 0) + (n.sanctions.contains($1) ? 1 : 0)
            return a > b
        }.prefix(10).map { $0 }
    }

    func lobbyChance(_ c: String) -> Double {
        guard let n = myNation else { return 0 }
        var p = 0.25 + n.legitimacy / 250 + (cstate(c)?.penetration ?? 0) * 0.3
        if state.agent.allies.contains(c) { p += 0.2 }
        if (cstate(c)?.alert ?? 0) > 60 { p -= 0.2 }
        return min(0.9, max(0.05, p))
    }

    func canLobby(_ c: String) -> String? {
        guard let n = myNation, let d = nationDef else { return LS("还没有国家") }
        if lobbyCooldownLeft > 0 { return LS("外交官还要 {0} 天才能再出发", lobbyCooldownLeft) }
        if n.treasury < d.lobbyCost { return LS("国库要 {0}", Money.format(d.lobbyCost)) }
        if n.recognized.contains(c) { return LS("{0}已经承认你了", name(c)) }
        return nil
    }

    /// 派外交官游说：争取承认，或者让对方解除制裁
    @discardableResult
    mutating func lobby(_ c: String) -> Bool {
        guard canLobby(c) == nil, let d = nationDef, let n = myNation else { return false }
        let p = lobbyChance(c)
        let day = state.dayInt
        withNation { $0.treasury -= d.lobbyCost; $0.lastLobbyDay = day }
        guard state.rng.chance(p) else {
            news(LS("去{0}游说的外交官空手而归", name(c)), .info)
            return false
        }
        if n.sanctions.contains(c) {
            withNation { $0.sanctions.removeAll { $0 == c } }
            news(LS("{0}被说动了，解除了对{1}的制裁", name(c), n.name), .good)
        } else {
            withNation { $0.recognized.append(c); $0.leverage = min(100, $0.leverage + 3) }
            news(LS("{0}承认了{1}", name(c), n.name), .good)
        }
        return true
    }

    // MARK: 国教

    func canSetStateFaith(_ f: String?) -> String? {
        guard let n = myNation else { return LS("还没有国家") }
        if n.stateFaith == f { return LS("已经是国教了") }
        return nil
    }

    mutating func setStateFaith(_ f: String?) {
        guard canSetStateFaith(f) == nil, let d = nationDef, let n = myNation else { return }
        var w = faithWorld
        if let old = n.stateFaith {
            w.favor[old] = max(0, (w.favor[old] ?? 50) + d.stateFaith.changeFavor)
            withNation { $0.support = max(0, $0.support + d.stateFaith.changeSupport) }
            news(LS("{0}不再是国教，信众很失望", faithDef(old)?.name ?? LS("原来的教团")), .warn)
        }
        if let f { w.favor[f] = min(100, (w.favor[f] ?? 50) + 10) }
        state.faith = w
        withNation { $0.stateFaith = f }
        if let f, let def = faithDef(f) { news(LS("{0}立{1}为国教", n.name, def.name), .good) }
    }

    /// 国教的信众更忠心，对立教团的信众会有点不舒服（叠进 loyaltyDrift）
    func stateFaithLoyalty(_ o: Operative) -> Double {
        guard let f = myNation?.stateFaith, let d = nationDef, let mine = o.faith else { return 0 }
        if mine == f { return d.stateFaith.loyalty }
        if faithDef(f)?.opposes == mine { return -d.stateFaith.loyalty / 2 }
        return 0
    }

    // MARK: 军队

    func recruitCost(_ u: NationUnitDef, merc: Bool) -> Double {
        guard let d = nationDef else { return u.cost }
        return (u.cost * (merc ? d.mercMult : d.conscriptMult)).rounded()
    }

    func canRecruit(_ unit: String, merc: Bool) -> String? {
        guard let n = myNation, let d = nationDef, let u = d.unit(unit) else { return LS("还没有国家") }
        if totalUnits >= d.maxUnits { return LS("最多 {0} 份安保合同", d.maxUnits) }
        let c = recruitCost(u, merc: merc)
        if n.treasury < c { return LS("国库要 {0}", Money.format(c)) }
        return nil
    }

    /// 招一支部队：征兵便宜但伤民心，雇佣兵贵但随时可以走
    mutating func recruit(_ unit: String, merc: Bool) {
        guard canRecruit(unit, merc: merc) == nil, let d = nationDef, let u = d.unit(unit), let n = myNation else { return }
        let c = recruitCost(u, merc: merc)
        withNation {
            $0.treasury -= c
            if merc { $0.mercs[unit, default: 0] += 1 } else { $0.units[unit, default: 0] += 1; $0.support = max(0, $0.support - d.conscriptSupport) }
        }
        news(LS("{0}{1}一支{2}", n.name, merc ? LS("雇了") : LS("组建了"), u.name), .info)
    }

    mutating func disband(_ unit: String) {
        guard let n = myNation, let d = nationDef else { return }
        let name = d.unit(unit)?.name ?? unit
        if (n.mercs[unit] ?? 0) > 0 {
            withNation { $0.mercs[unit, default: 1] -= 1; if $0.mercs[unit] == 0 { $0.mercs[unit] = nil } }
        } else if (n.units[unit] ?? 0) > 0 {
            withNation { $0.units[unit, default: 1] -= 1; if $0.units[unit] == 0 { $0.units[unit] = nil } }
        } else { return }
        news(LS("{0}解散了一支{1}", n.name, name), .info)
    }

    /// 可以当国防部长的人：二级以上、在职的代理人
    var ministerCandidates: [Operative] {
        activeOperatives.filter { tier($0) >= 2 }.sorted { tier($0) > tier($1) }
    }

    mutating func appointMinister(_ id: Int?) {
        guard let n = myNation else { return }
        withNation { $0.minister = id }
        if let id, let o = activeOperatives.first(where: { $0.id == id }) {
            news(LS("「{0}」出任{1}国防部长", o.codename, n.name), .info)
        }
    }

    var specialCooldownLeft: Int { max(0, (myNation?.lastSpecialDay ?? -999) + 20 - state.dayInt) }
    var specialOpCost: Double { 12 }

    func canSpecialOp() -> String? {
        guard let n = myNation else { return LS("还没有国家") }
        if unitCount("special") == 0 { return LS("要先有快速应对小组") }
        if specialCooldownLeft > 0 { return LS("快速应对小组还要休整 {0} 天", specialCooldownLeft) }
        if n.treasury < specialOpCost { return LS("国库要 {0}", Money.format(specialOpCost)) }
        return nil
    }

    var arrestedOperatives: [Operative] { operatives.filter { $0.status == .arrested } }

    /// 特种部队营救被捕的代理人
    @discardableResult
    mutating func specialRescue(_ id: Int) -> Bool {
        guard canSpecialOp() == nil, var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == id && $0.status == .arrested }) else { return false }
        let cost = specialOpCost, day = state.dayInt
        withNation { $0.treasury -= cost; $0.lastSpecialDay = day }
        let p = min(0.85, 0.45 + 0.12 * Double(unitCount("special")) + (defenseMinister.map { 0.05 * Double(tier($0)) } ?? 0))
        if state.rng.chance(p) {
            ops[i].status = .idle
            ops[i].releaseDay = nil
            ops[i].loyalty = min(100, ops[i].loyalty + 20)
            state.operatives = ops
            news(LS("快速应对小组把「{0}」接了回来，他对你死心塌地", ops[i].codename), .good)
            return true
        }
        if let ci = idx(ops[i].country) { state.countries[ci].alert = min(100, state.countries[ci].alert + 20) }
        state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
        news(LS("接回「{0}」失手，{1}加强了戒备", ops[i].codename, name(ops[i].country)), .bad)
        return false
    }

    /// 特种部队端掉对手在某个国家的据点（不伤人，只砸生意）
    @discardableResult
    mutating func specialRaid(_ rivalID: String) -> Bool {
        guard canSpecialOp() == nil, let r = rival(rivalID) else { return false }
        guard let target = r.presence.max(by: { $0.value < $1.value })?.key else { return false }
        let cost = specialOpCost, day = state.dayInt
        withNation { $0.treasury -= cost; $0.lastSpecialDay = day }
        let p = min(0.85, 0.5 + 0.1 * Double(unitCount("special")))
        if state.rng.chance(p) {
            hitRival(rivalID, in: target, by: 0.15, gain: 0.05)
            rivalUpdate(rivalID) { $0.grudge += 15; $0.cash = max(0, $0.cash - 20) }
            news(LS("快速应对小组查封了{0}在{1}的仓库", r.name, name(target)), .good)
            return true
        }
        rivalUpdate(rivalID) { $0.grudge += 25 }
        state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
        news(LS("对{0}的突袭被发现了，没得手", r.name), .bad)
        return false
    }

    // MARK: 小冲突

    private func conflictFoe() -> (id: String, name: String) {
        if let rn = rivalNations.first(where: { $0.stance == .hostile }) { return ("nation:\(rn.id)", rn.name) }
        if let n = myNation, let r = rivalsIn(n.host).first(where: { $0.relation == .rival }) { return ("rival:\(r.id)", r.name) }
        // 周边警觉最高的大国
        let hot = state.countries.indices.filter { state.countries[$0].alert > 40 && world.countries[$0].id != myNation?.host }
            .max { state.econ[$0].gdp < state.econ[$1].gdp }
        if let i = hot { return ("country:\(world.countries[i].id)", LS("{0}海警", world.countries[i].name)) }
        return ("pirates", LS("一伙海盗"))
    }

    var conflictFoeScale: Double { 1 + Double(state.dayInt) / 2000 }

    func escalateChance(_ foePower: Double) -> Double {
        let p = nationPower
        return p <= 0 ? 0.05 : min(0.9, p / (p + foePower * conflictFoeScale))
    }

    /// 1.18 国际仲裁（虚构）：看正统性和承认你的国家
    func arbitrationChance() -> Double {
        guard let n = myNation else { return 0 }
        return min(0.85, 0.3 + n.legitimacy / 200 + 0.03 * Double(n.recognized.count))
    }

    func negotiateChance() -> Double {
        guard let n = myNation else { return 0 }
        return min(0.9, 0.4 + n.leverage / 200 + n.legitimacy / 400)
    }

    mutating func spawnConflict() {
        guard let d = nationDef, let n = myNation, !d.conflicts.isEmpty else { return }
        let gap = (d.conflictEvery.first ?? 45) + state.rng.int(max(1, (d.conflictEvery.last ?? 80) - (d.conflictEvery.first ?? 45)))
        let next = state.dayInt + gap
        withNation { $0.nextConflictDay = next }
        // 海上城邦没有陆地边界
        let pool = d.conflicts.filter { !(n.method == "seastead" && $0.id == "border") }
        guard let k = pool.isEmpty ? nil : pool[state.rng.int(pool.count)] else { return }
        let foe = conflictFoe()
        let stake = (k.stake * (1 + Double(state.dayInt) / 1500)).rounded()
        let text = L10n.shared.t(k.text).replacingOccurrences(of: "{foe}", with: LD(foe.name)).replacingOccurrences(of: "{capital}", with: LD(n.capitalName))
        let esc = escalateChance(k.foePower)
        var choices = [
            ChoiceDef(label: LS("安保顶住"), effects: [EffectDef(type: "conflict", value: 0)],
                      hint: nationPower <= 0 ? LS("你还没有安保合同，几乎没有胜算") : LS("安保实力 {0} 对 {1}，大约 {2}% 能赢", Int(nationPower), Int(k.foePower * conflictFoeScale), Int(esc * 100)), symbol: "shield.lefthalf.filled"),
            ChoiceDef(label: LS("坐下来谈"), effects: [EffectDef(type: "conflict", value: 1)],
                      hint: LS("先花 {0}，大约 {1}% 谈成", Money.format((stake * 0.4).rounded()), Int(negotiateChance() * 100)), symbol: "bubble.left.and.bubble.right.fill"),
            ChoiceDef(label: LS("赔钱和解"), effects: [EffectDef(type: "conflict", value: 2)],
                      hint: LS("国库付 {0}，民心小降", Money.format(stake)), symbol: "banknote.fill"),
            ChoiceDef(label: LS("退一步"), effects: [EffectDef(type: "conflict", value: 3)],
                      hint: LS("不花钱，民心和正统都会掉"), symbol: "arrow.uturn.backward"),
        ]
        choices.append(ChoiceDef(label: LS("申请国际仲裁"), effects: [EffectDef(type: "conflict", value: 5)],
                                 hint: LS("先付 {0} 仲裁费，正统性越高越容易赢（大约 {1}%）", Money.format((stake * 0.2).rounded()), Int(arbitrationChance() * 100)), symbol: "building.columns.fill"))
        if n.recognized.count >= 3 {
            choices.append(ChoiceDef(label: LS("请盟国出面"), effects: [EffectDef(type: "conflict", value: 4)],
                                     hint: LS("承认你的国家替你说话，大约 75% 能压下去"), symbol: "person.3.fill"))
        }
        state.pending = PendingEvent(eventID: "conflict:\(k.id):\(foe.id)", title: "\(LD(k.name)) · \(LD(n.name))", text: text,
                                     concept: nil, choices: choices, country: n.host, region: nil, cost: stake, symbol: k.symbol)
    }

    /// 处理小冲突卡片上的选择；不是冲突卡片返回 false
    mutating func resolveConflictIfNeeded(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("conflict:") else { return false }
        state.pending = nil
        guard let d = nationDef, let n = myNation else { return true }
        let parts = p.eventID.split(separator: ":").map(String.init)
        let kind = d.conflict(parts.count > 1 ? parts[1] : "")
        let foeKey = parts.count > 2 ? parts[2...].joined(separator: ":") : ""
        let action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 2) : nil } ?? 2
        let stake = p.cost
        withNation { $0.conflicts += 1 }

        switch action {
        case 0:
            if state.rng.chance(escalateChance(kind.foePower)) { conflictWon(kind, foeKey, stake, LS("安保顶住了，对方撤了回去")) }
            else { conflictLost(kind, LS("硬碰没碰过，赔了 {0}", Money.format(stake)), money: stake) }
        case 1:
            let fee = (stake * 0.4).rounded()
            withNation { $0.treasury -= fee }
            if state.rng.chance(negotiateChance()) { conflictWon(kind, foeKey, stake, LS("谈成了，花了 {0}", Money.format(fee))) }
            else { conflictLost(kind, LS("谈崩了，又多赔了 {0}", Money.format((stake * 0.6).rounded())), money: (stake * 0.6).rounded()) }
        case 3:
            withNation {
                $0.support = max(0, $0.support - 10)
                $0.legitimacy = max(0, $0.legitimacy - 5)
                $0.leverage = max(0, $0.leverage - 8)
            }
            if let i = idx(n.host) { state.countries[i].alert = min(100, state.countries[i].alert + 8) }
            news(LS("{0}：{1}让了一步，国内有人骂软弱", kind.name, n.name), .warn)
        case 5:
            let fee = (stake * 0.2).rounded()
            withNation { $0.treasury -= fee }
            if state.rng.chance(arbitrationChance()) { conflictWon(kind, foeKey, stake, LS("国际仲裁判你赢了，对方撤了，仲裁费 {0}", Money.format(fee))) }
            else { conflictLost(kind, LS("仲裁输了，赔了 {0}", Money.format((stake * 0.8).rounded())), money: (stake * 0.8).rounded()) }
        case 4:
            if state.rng.chance(0.75) { conflictWon(kind, foeKey, stake, LS("几个承认你的国家一起出面，对方收手了")) }
            else { conflictLost(kind, LS("盟国只是嘴上说说，最后还是赔了 {0}", Money.format(stake)), money: stake) }
        default:
            withNation { $0.treasury -= stake; $0.support = max(0, $0.support - 2) }
            news(LS("{0}：赔了 {1}，事情压下去了", kind.name, Money.format(stake)), .info)
        }
        return true
    }

    private mutating func conflictWon(_ kind: NationConflictDef, _ foeKey: String, _ stake: Double, _ how: String) {
        withNation {
            $0.conflictsWon += 1
            $0.support = min(100, $0.support + 6)
            $0.legitimacy = min(100, $0.legitimacy + 4)
            $0.leverage = min(100, $0.leverage + 6)
        }
        if foeKey.hasPrefix("rival:") { rivalUpdate(String(foeKey.dropFirst(6))) { $0.grudge += 10; $0.cash = max(0, $0.cash - stake * 0.3) } }
        if foeKey.hasPrefix("nation:") {
            let rid = String(foeKey.dropFirst(7))
            withWorld { w in if let i = w.rivals.firstIndex(where: { $0.id == rid }) { w.rivals[i].power = max(1, w.rivals[i].power - 1) } }
        }
        news(LS("{0}：{1}", kind.name, how), .good)
    }

    private mutating func conflictLost(_ kind: NationConflictDef, _ how: String, money: Double) {
        let cut = max(0.5, 1 - 0.3 * budgetEffect("security"))
        withNation {
            $0.treasury -= money * cut
            $0.support = max(0, $0.support - 8)
            $0.leverage = max(0, $0.leverage - 5)
        }
        state.enforcement = min(100, state.enforcement + 1.5 * difficulty.enforcementScale)
        news(LS("{0}：{1}", kind.name, how), .bad)
    }

    // MARK: AI 商会建国

    func rivalNation(_ id: String) -> RivalNation? { rivalNations.first { $0.id == id } }

    private mutating func rivalNationsDaily() {
        guard let d = nationDef else { return }
        let day = state.dayInt
        // 倒了的集团，国家也跟着没了
        for rn in rivalNations {
            if let r = rival(rn.id), r.relation == .rival || r.relation == .allied { continue }
            withWorld { $0.rivals.removeAll { $0.id == rn.id }; $0.fallen.append(rn.name) }
            news(LS("{0}倒了，{1}也跟着散了", rn.group, rn.name), .good)
        }
        // 筹备到期的建国
        for plot in nationWorld.plots where plot.day <= day {
            withWorld { $0.plots.removeAll { $0.rival == plot.rival } }
            guard let r = rival(plot.rival), r.relation == .rival, r.cash >= d.rival.minCash * 0.5 else { continue }
            foundRivalNation(r, host: plot.host)
        }
        // 新的筹备
        guard day >= 250 else { return }
        for r in rivalsAlive where r.relation == .rival {
            if rivalNation(r.id) != nil || nationWorld.plots.contains(where: { $0.rival == r.id }) { continue }
            guard r.cash >= d.rival.minCash, r.heat <= d.rival.maxHeat,
                  let top = r.presence.filter({ $0.value >= d.rival.minShare }).max(by: { $0.value < $1.value }),
                  top.key != myNation?.host,
                  state.rng.chance(d.rival.chance * (rivalLevelDef(r)?.nation ?? 1)) else { continue }
            let spotted = activeOperatives.contains { $0.country == top.key } || unitCount("intel") > 0
            withWorld { $0.plots.append(NationPlot(rival: r.id, host: top.key, day: day + d.rival.plotDays, spotted: spotted)) }
            if spotted { news(LS("情报：{0}正在{1}筹备建国，大约 {2} 天后动手", r.name, name(top.key), d.rival.plotDays), .warn) }
        }
        // 已经建国的对手：慢慢变强，主场的生意更稳
        if day % 10 == 0 {
            for rn in rivalNations {
                withWorld { w in if let i = w.rivals.firstIndex(where: { $0.id == rn.id }) { w.rivals[i].power = min(12, w.rivals[i].power + 0.3) } }
                boostRival(rn.id, in: rn.host, by: 0.01)
                rivalUpdate(rn.id) { $0.heat = max(0, $0.heat - 2) }
            }
        }
    }

    private mutating func foundRivalNation(_ r: RivalGroup, host: String) {
        guard let d = nationDef else { return }
        let method: String
        switch r.personality {
        case "aggressive": method = "proxy"
        case "expansion": method = world.country(host)?.port != nil ? "seastead" : "zone"
        default: method = "zone"
        }
        let m = d.method(method)
        var capital: GeoPoint
        var capitalName: String
        if method == "seastead", let s = nearestSeastead(host), !rivalNations.contains(where: { $0.capitalName == s.name }) && myNation?.capitalName != s.name {
            capital = s.point
            capitalName = s.name
        } else {
            let c = world.country(host)
            capital = c.map { GeoPoint(lat: $0.label[0] + 0.6, lon: $0.label[1] + 0.6) } ?? GeoPoint(lat: 0, lon: 0)
            capitalName = method == "proxy" ? LS("{0}首都", name(host)) : LS("{0}特区", name(host))
        }
        let used = Set(rivalNations.map(\.name) + [myNation?.name ?? ""])
        let nationName = d.names.first { !used.contains($0) && !$0.isEmpty }.map { "\(r.short)·\($0)" } ?? LS("{0}自由邦", r.short)
        let rn = RivalNation(id: r.id, name: nationName, group: r.name, method: method, host: host, capital: capital,
                             capitalName: capitalName, foundedDay: state.dayInt, radiusKm: m.radiusKm, power: 3, color: r.color)
        withWorld { $0.rivals.append(rn) }
        rivalUpdate(r.id) { $0.cash -= d.rival.minCash * 0.6; $0.lastMove = LS("建立了{0}", nationName) }
        news(LS("{0}在{1}建立了{2}", r.name, name(host), nationName), .warn)
    }

    func plotFor(_ rival: String) -> NationPlot? { nationWorld.plots.first { $0.rival == rival } }

    var visiblePlots: [NationPlot] { nationWorld.plots.filter(\.spotted) }

    func canBlockPlot(_ rival: String) -> String? {
        guard let d = nationDef, plotFor(rival) != nil else { return LS("没有这件事") }
        return state.cash < d.rival.blockCost ? LS("现金要 {0}", Money.format(d.rival.blockCost)) : nil
    }

    /// 搅黄对手的建国：买通当地人，或者把材料递给执法机构
    @discardableResult
    mutating func blockPlot(_ rival: String) -> Bool {
        guard canBlockPlot(rival) == nil, let d = nationDef, let plot = plotFor(rival), let r = self.rival(rival) else { return false }
        state.cash -= d.rival.blockCost
        let p = min(0.85, 0.55 + (unitCount("intel") > 0 ? 0.1 : 0) + (cstate(plot.host)?.penetration ?? 0) * 0.15)
        if state.rng.chance(p) {
            withWorld { $0.plots.removeAll { $0.rival == rival } }
            rivalUpdate(rival) { $0.grudge += 20; $0.heat = min(100, $0.heat + 15) }
            news(LS("{0}在{1}的建国计划被你搅黄了", r.name, name(plot.host)), .good)
            return true
        }
        rivalUpdate(rival) { $0.grudge += 10 }
        news(LS("想搅黄{0}的建国计划，没成", r.name), .warn)
        return false
    }

    var allyNationCost: Double { (nationDef?.rival.blockCost ?? 40) * 1.5 }

    func canAllyNation(_ id: String) -> String? {
        guard let rn = rivalNation(id) else { return LS("没有这个国家") }
        if rn.stance == .allied { return LS("已经结盟了") }
        if state.cash < allyNationCost { return LS("现金要 {0}", Money.format(allyNationCost)) }
        return nil
    }

    /// 和对手的国家结盟：它承认你，也不再找你麻烦
    mutating func allyNation(_ id: String) {
        guard canAllyNation(id) == nil, let rn = rivalNation(id) else { return }
        state.cash -= allyNationCost
        withWorld { w in if let i = w.rivals.firstIndex(where: { $0.id == id }) { w.rivals[i].stance = .allied } }
        rivalUpdate(id) { $0.grudge = max(0, $0.grudge - 30) }
        if myNation != nil, !(myNation?.recognized.contains(rn.host) ?? true) {
            withNation { $0.recognized.append(rn.host) }
        }
        news(LS("你和{0}结了盟", rn.name), .good)
    }

    var subvertCost: Double { 60 }

    func subvertChance(_ id: String) -> Double {
        guard let rn = rivalNation(id) else { return 0 }
        let best = activeOperatives.filter { $0.country == rn.host }.map { tier($0) }.max() ?? 0
        return min(0.8, 0.2 + 0.1 * Double(best) + (unitCount("intel") > 0 ? 0.1 : 0) - rn.power / 60)
    }

    func canSubvert(_ id: String) -> String? {
        guard let rn = rivalNation(id) else { return LS("没有这个国家") }
        if !activeOperatives.contains(where: { $0.country == rn.host }) { return LS("{0}要有你的代理人", name(rn.host)) }
        if state.cash < subvertCost { return LS("现金要 {0}", Money.format(subvertCost)) }
        return nil
    }

    /// 从里面瓦解对手的国家
    @discardableResult
    mutating func subvertNation(_ id: String) -> Bool {
        guard canSubvert(id) == nil, let rn = rivalNation(id) else { return false }
        state.cash -= subvertCost
        if state.rng.chance(subvertChance(id)) {
            withWorld { $0.rivals.removeAll { $0.id == id }; $0.fallen.append(rn.name) }
            hitRival(id, in: rn.host, by: 0.25, gain: 0.08)
            rivalUpdate(id) { $0.grudge += 40; $0.heat = min(100, $0.heat + 20); $0.lastMove = LS("国家垮了") }
            gainReputation(5)
            news(LS("{0}从内部垮掉了，{1}元气大伤", rn.name, rn.group), .good)
            return true
        }
        addExposure(10)
        rivalUpdate(id) { $0.grudge += 25 }
        state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
        news(LS("瓦解{0}的行动败露了", rn.name), .bad)
        return false
    }

    // MARK: 旁观模式里 AI 替暗流建国

    mutating func autoFoundNation() {
        guard myNation == nil, let host = nationHosts.first else { return }
        let method = canFoundNation("zone", host: host) == nil ? "zone" : (canFoundNation("seastead", host: host) == nil ? "seastead" : nil)
        guard let method, let d = nationDef else { return }
        let used = Set(rivalNations.map(\.name))
        let n = d.names.first { !used.contains($0) } ?? LS("暗流自由邦")
        foundNation(method, host: host, name: n)
        if myNation != nil {
            setNationTariff(0.08)
            if canRecruit("coastGuard", merc: false) == nil { recruit("coastGuard", merc: false) }
        }
    }

    /// 旁观模式里 AI 每隔一阵管一下国家
    mutating func autoManageNation(_ roll: Int) {
        guard let n = myNation, let d = nationDef else { return }
        if roll % 7 == 0, let l = d.laws.first(where: { canEnact($0.id) == nil && !n.laws.contains($0.id) && $0.id != "secrecy" }) { toggleLaw(l.id) }
        if roll % 5 == 0, totalUnits < 4, nationGross > nationUpkeep + budgetSpend + 1, let u = d.units.first(where: { canRecruit($0.id, merc: false) == nil }) { recruit(u.id, merc: false) }
        if roll % 30 == 0, let c = lobbyTargets.first, canLobby(c) == nil { lobby(c) }
        if n.treasury > 160 { withdrawTreasury(60) }
        autoManageEcon()
    }
}
