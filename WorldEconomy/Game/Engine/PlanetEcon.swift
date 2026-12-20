import Foundation

// MARK: - 1.19 星球上的国家也按公司经营
// 和地球国家同一套思路，但简化：
// 收入：星城关税、前哨分成、地球补给船到港的补给合同、太空港。
// 支出：一条预算（轨道站维护、星际补给、太空安保三项按比例分），太空港维护，星际债券利息。
// 每 30 天：记账、重评评级、分红回集团、可能出一次意外。
// 国库见底先借短期债，借不到就欠着，欠满 30 天或者债券到期还不上就违约；
// 30 天重组期，补不上就破产清算：太空港和轨道站公开拍卖，前哨降一级、关停 20 天，星球回到原来的管理处手里。没有伤亡。
// AI 商会的国家也有自己的账，会违约、被母集团救或者被清算；清算时你可以买下它太空港的股份。

struct PlanetEcon: Codable, Hashable {
    var treasury = 20.0
    /// 预算档位 0 紧 / 1 正常 / 2 宽
    var level = 1
    /// 太空港等级 0…3，和一共投进去多少
    var port = 0
    var portInvested = 0.0
    var bonds: [NationBond] = []
    /// 0=D … 9=AAA
    var rating = 6
    /// 分红：0 不分红 / 1 留储备其余转回集团 / 2 全部转回
    var dividend = 1
    var history: [NationMonth] = []
    var monthIncome = 0.0
    var monthSpend = 0.0
    var monthInterest = 0.0
    var lastMonthDay: Int
    /// 国库是负的、又借不到钱，已经欠了几天
    var unpaidDays = 0
    var distress: NationDistress? = nil
    var distressOffered = false
    var lastDefault = -999
    var ratingFloorUntil = 0
    var nextID = 1
    /// 昨天的账（界面上显示）
    var today: [String: Double] = [:]
    /// 补给合同今天进了多少（第二天记进账里）
    var pendingSupply = 0.0
    /// 集团往国库里放过、还没拿回去的钱（拿回去的这部分不算太空营收）
    var injected = 0.0
    /// 一共分了多少红回集团
    var paidOut = 0.0
}

/// AI 商会国家的账，粗一点：每 10 天结一次
struct AIPlanetEcon: Codable, Hashable {
    var style: String
    var treasury: Double
    var debt: Double
    var rating: Int
    var port = 1
    var distressUntil: Int? = nil
}

struct PlanetStats: Codable, Hashable {
    var founded = 0
    var defaults = 0
    var liquidations = 0
    var aiDefaults = 0
    var aiLiquidations = 0
    var bought = 0
    var dividends = 0.0
}

extension GameEngine {

    var planetDef: PlanetEconDef? { statesDef?.econ }
    var planetStats: PlanetStats { space?.planetStats ?? PlanetStats() }

    func planetEcon(_ body: String) -> PlanetEcon? { spaceNation(on: body).flatMap { $0.mine ? $0.econ : nil } }

    fileprivate mutating func withPlanet(_ body: String, _ f: (inout SpaceNation) -> Void) {
        withSpace { s in
            guard let i = s.nations?.firstIndex(where: { $0.body == body }) else { return }
            f(&s.nations![i])
        }
    }

    fileprivate mutating func withPEcon(_ body: String, _ f: (inout PlanetEcon) -> Void) {
        withPlanet(body) { n in
            guard n.mine, var e = n.econ else { return }
            f(&e)
            n.econ = e
        }
    }

    mutating func bumpPlanetStats(_ f: (inout PlanetStats) -> Void) {
        withSpace { s in
            var st = s.planetStats ?? PlanetStats()
            f(&st)
            s.planetStats = st
        }
    }

    func freshPlanetEcon() -> PlanetEcon { PlanetEcon(lastMonthDay: state.dayInt) }

    func freshAIPlanetEcon(_ r: RivalGroup) -> AIPlanetEcon {
        AIPlanetEcon(style: rivalStyle(r.personality), treasury: 40, debt: 0, rating: 6)
    }

    /// 1.16 的老存档：国家还没有账
    mutating func ensurePlanetEcons() {
        let day = state.dayInt
        let rivals = self.rivals
        withSpace { s in
            guard var ns = s.nations else { return }
            for i in ns.indices {
                if ns[i].mine && ns[i].econ == nil { ns[i].econ = PlanetEcon(lastMonthDay: day) }
                if !ns[i].mine && ns[i].aiEcon == nil {
                    let p = rivals.first { $0.id == ns[i].owner }?.personality ?? ""
                    let style = p == "aggressive" ? "gamble" : (p == "expansion" ? "expand" : "steady")
                    ns[i].aiEcon = AIPlanetEcon(style: style, treasury: 40, debt: 0, rating: 6)
                }
            }
            s.nations = ns
        }
    }

    // MARK: 预算

    func planetLevelNames() -> [String] { [LS("紧"), LS("正常"), LS("宽")] }

    /// 预算够不够：档位倍数，重组期紧缩时减半
    func planetAdequacy(_ e: PlanetEcon) -> Double {
        let lv = planetDef?.levels ?? [0.6, 1, 1.4]
        let a = lv[min(lv.count - 1, max(0, e.level))]
        return e.distress?.path == "austerity" ? a * 0.5 : a
    }

    func planetFactor(_ e: PlanetEcon) -> Double { min(1.5, planetAdequacy(e)) }

    /// 太空安保：查缉变松多少（正常档 1，宽 0.88，紧 1.12）
    func securityCustomsMult(_ n: SpaceNation) -> Double {
        guard let e = n.econ else { return 1 }
        return 1.3 - 0.3 * planetFactor(e)
    }

    /// 轨道站维护：前哨多产的那 25% 乘几
    func stationFactors() -> [String: Double] {
        var out: [String: Double] = [:]
        for n in myPlanetStates { out[n.body] = n.econ.map { planetFactor($0) } ?? 1 }
        return out
    }

    func outpostsOn(_ body: String) -> [Outpost] {
        guard let d = spaceDef else { return [] }
        return (space?.outposts ?? []).filter { d.colony($0.colony)?.body == body }
    }

    func coloniesOn(_ body: String) -> [ColonyDef] { spaceDef?.colonies.filter { $0.body == body } ?? [] }

    func planetBudgetSpend(_ body: String, _ e: PlanetEcon) -> Double {
        guard let pd = planetDef else { return 0 }
        return pd.budgetBase * (1 + pd.budgetPerOutpost * Double(outpostsOn(body).count)) * planetAdequacy(e)
    }

    // MARK: 收入

    func planetTariff(_ body: String, _ e: PlanetEcon) -> Double {
        guard let pd = planetDef else { return 0 }
        return pd.tariffPerColony * Double(coloniesOn(body).count) * (1 + pd.portTariff * Double(e.port)) * (0.6 + 0.4 * planetFactor(e))
    }

    func planetShare(_ body: String) -> Double {
        let lv = outpostsOn(body).filter { $0.closedUntil == nil }.reduce(0) { $0 + $1.level }
        return (statesDef?.myIncome ?? 0) * Double(lv)
    }

    func planetPortIncome(_ e: PlanetEcon) -> Double { (planetDef?.portIncome ?? 0) * Double(e.port) }
    func planetPortUpkeep(_ e: PlanetEcon) -> Double { (planetDef?.portUpkeep ?? 0) * Double(e.port) }
    func planetInterest(_ e: PlanetEcon) -> Double { e.bonds.reduce(0) { $0 + $1.amount * $1.rate / 365 } }
    func planetDebt(_ e: PlanetEcon) -> Double { e.bonds.reduce(0) { $0 + $1.amount } }

    func planetGross(_ body: String, _ e: PlanetEcon) -> Double { planetTariff(body, e) + planetShare(body) + planetPortIncome(e) }
    func planetCosts(_ body: String, _ e: PlanetEcon) -> Double { planetBudgetSpend(body, e) + planetPortUpkeep(e) + planetInterest(e) }
    func planetNet(_ body: String, _ e: PlanetEcon) -> Double { planetGross(body, e) - planetCosts(body, e) }
    func planetAnnual(_ body: String, _ e: PlanetEcon) -> Double { max(1, planetGross(body, e) * 365) }

    // MARK: 星际债券和评级

    func planetRate(_ e: PlanetEcon) -> Double? {
        guard let rates = econDef?.rates, e.rating > 0 else { return nil }
        let base = rates[min(rates.count - 1, e.rating)]
        return base + (state.dayInt - e.lastDefault < 360 ? 0.03 : 0)
    }

    func planetDebtCap(_ body: String, _ e: PlanetEcon) -> Double {
        guard let caps = econDef?.debtCap else { return 0 }
        // 星球国家小，能借的按地球国家的三成算
        return planetAnnual(body, e) * caps[min(caps.count - 1, max(0, e.rating))] * 0.3
    }

    func planetRating(_ body: String, _ e: PlanetEcon) -> Int {
        if e.distress != nil { return 0 }
        let ratio = planetDebt(e) / planetAnnual(body, e)
        let deficits = e.history.suffix(3).filter { $0.income < $0.spend + $0.interest }.count
        var s = 70.0
        s -= 30 * min(2, ratio)
        s -= 8 * Double(deficits)
        if e.treasury > 30 { s += 5 }
        if e.treasury < 0 { s -= 10 }
        if state.dayInt - e.lastDefault < 360 { s -= 15 }
        s += 2 * Double(e.port)
        let cuts = [5.0, 15, 25, 35, 45, 55, 65, 75, 85]
        var r = cuts.filter { s >= $0 }.count
        if state.dayInt < e.ratingFloorUntil { r = min(r, 2) }
        return r
    }

    var planetBondAmounts: [Double] { planetDef?.bondAmounts ?? [20, 50, 100] }
    var planetBondTerms: [Int] { planetDef?.bondTerms ?? [180, 360, 720] }

    func canIssuePlanetBond(_ body: String, _ amount: Double) -> String? {
        guard let e = planetEcon(body) else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if e.distress != nil { return LS("违约了，没人肯借") }
        guard planetRate(e) != nil else { return LS("评级太低，借不到钱") }
        let cap = planetDebtCap(body, e)
        if planetDebt(e) + amount > cap { return LS("按 {0} 评级最多借 {1}，已经借了 {2}", ratingName(e.rating), Money.format(cap.rounded()), Money.format(planetDebt(e).rounded())) }
        return nil
    }

    @discardableResult
    mutating func issuePlanetBond(_ body: String, _ amount: Double, days: Int, quiet: Bool = false) -> Bool {
        guard canIssuePlanetBond(body, amount) == nil, let e = planetEcon(body), let rate = planetRate(e), let n = spaceNation(on: body) else { return false }
        let day = state.dayInt
        withPEcon(body) { e in
            e.bonds.append(NationBond(id: e.nextID, amount: amount, rate: rate, issued: day, due: day + days))
            e.nextID += 1
            e.treasury += amount
        }
        if !quiet { news(LS("{0}发了 {1} 星际债券，年利率 {2}%，{3} 天后到期", LD(n.name), Money.format(amount), String(format: "%.1f", rate * 100), days), .info) }
        return true
    }

    func canRepayPlanet(_ body: String, _ id: Int) -> String? {
        guard let e = planetEcon(body), let b = e.bonds.first(where: { $0.id == id }) else { return LS("没有这笔债") }
        return e.treasury < b.amount ? LS("国库要 {0}", Money.format(b.amount)) : nil
    }

    mutating func repayPlanetBond(_ body: String, _ id: Int) {
        guard canRepayPlanet(body, id) == nil, let b = planetEcon(body)?.bonds.first(where: { $0.id == id }) else { return }
        withPEcon(body) { e in
            e.treasury -= b.amount
            e.bonds.removeAll { $0.id == id }
        }
        news(LS("提前还清了一笔 {0} 的星际债券", Money.format(b.amount)), .good)
    }

    // MARK: 你能做的事

    func canSetPlanet(_ body: String) -> String? {
        guard planetEcon(body) != nil else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        return nil
    }

    mutating func setPlanetLevel(_ body: String, _ lv: Int) {
        guard canSetPlanet(body) == nil else { return }
        withPEcon(body) { $0.level = min(2, max(0, lv)) }
    }

    mutating func setPlanetDividend(_ body: String, _ mode: Int) {
        guard canSetPlanet(body) == nil else { return }
        withPEcon(body) { $0.dividend = min(2, max(0, mode)) }
    }

    var planetMoveAmount: Double { 20 }

    func canInjectPlanet(_ body: String) -> String? {
        if let r = canSetPlanet(body) { return r }
        return state.cash < planetMoveAmount ? LS("集团现金不够 {0}", Money.format(planetMoveAmount)) : nil
    }

    /// 从集团账上往国库放钱
    mutating func injectPlanet(_ body: String) {
        guard canInjectPlanet(body) == nil else { return }
        let amt = planetMoveAmount
        state.cash -= amt
        withPEcon(body) { $0.treasury += amt; $0.injected += amt; $0.unpaidDays = 0 }
    }

    func canWithdrawPlanet(_ body: String) -> String? {
        if let r = canSetPlanet(body) { return r }
        guard let e = planetEcon(body) else { return LS("还没有国家") }
        if e.distress != nil { return LS("重组期里不能从国库拿钱") }
        if planetFree(e) < planetMoveAmount { return planetDebt(e) > 0 ? LS("借来的钱不能拿回集团，国库扣掉负债后不到 {0}", Money.format(planetMoveAmount)) : LS("国库不到 {0}", Money.format(planetMoveAmount)) }
        return nil
    }

    /// 从国库拿钱回集团
    mutating func withdrawPlanet(_ body: String) {
        guard canWithdrawPlanet(body) == nil else { return }
        payToGroup(body, planetMoveAmount)
    }

    /// 国库的钱转回集团：先抵掉集团放进去的，剩下的算太空营收
    private mutating func payToGroup(_ body: String, _ amt: Double) {
        guard amt > 0, let e = planetEcon(body) else { return }
        let back = min(e.injected, amt)
        let rev = amt - back
        withPEcon(body) { e in
            e.treasury -= amt
            e.injected -= back
            e.paidOut += amt
        }
        state.cash += amt
        if rev > 0 {
            state.totalRevenue += rev
            withSpace { $0.revenue += rev }
        }
        bumpPlanetStats { $0.dividends += amt }
    }

    /// 国库里扣掉负债以后、可以拿回集团的钱（借来的钱只能留在国库里用）
    func planetFree(_ e: PlanetEcon) -> Double { e.treasury - planetDebt(e) }

    func planetPortCost(_ e: PlanetEcon) -> Double? {
        guard let costs = planetDef?.portCosts, e.port < costs.count else { return nil }
        return costs[e.port]
    }

    func canBuildPlanetPort(_ body: String) -> String? {
        if let r = canSetPlanet(body) { return r }
        guard let e = planetEcon(body) else { return LS("还没有国家") }
        guard let cost = planetPortCost(e) else { return LS("太空港已经是最高级了") }
        if e.distress != nil { return LS("重组期里不能投资") }
        return e.treasury < cost ? LS("国库要 {0}", Money.format(cost)) : nil
    }

    mutating func buildPlanetPort(_ body: String) {
        guard canBuildPlanetPort(body) == nil, let e = planetEcon(body), let cost = planetPortCost(e), let n = spaceNation(on: body) else { return }
        withPEcon(body) { e in
            e.treasury -= cost
            e.portInvested += cost
            e.port += 1
        }
        news(e.port == 0 ? LS("{0}建起了太空港", LD(n.name)) : LS("{0}的太空港升到 {1} 级", LD(n.name), e.port + 1), .good)
    }

    // MARK: 补给合同

    /// 地球货船合法送到你国家的星城，国库抽一点
    mutating func planetSupplyLanded(body: String, sale: Double) {
        guard let pd = planetDef, planetEcon(body) != nil else { return }
        let cut = sale * pd.supplyCut
        withPEcon(body) { e in
            e.treasury += cut
            e.pendingSupply += cut
            e.monthIncome += cut
        }
    }

    // MARK: 每天

    mutating func planetEconDaily() {
        guard planetDef != nil else {
            // 没有新配置时按 1.16 的老办法：国库收入直接进集团
            legacyPlanetIncome()
            return
        }
        ensurePlanetEcons()
        let day = state.dayInt
        for n in myPlanetStates { myPlanetDay(n.body) }
        if day % 10 == 7 {
            for n in spaceNations where !n.mine { aiPlanetRound(n.body) }
        }
        // 拍来的太空港股份
        let h = (space?.holdings ?? []).reduce(0) { $0 + $1.income }
        if h > 0 {
            state.cash += h
            state.totalRevenue += h
            withSpace { $0.revenue += h }
        }
    }

    private mutating func legacyPlanetIncome() {
        guard let d = spaceDef, let sd = d.states else { return }
        var income = 0.0
        for n in myPlanetStates {
            let lv = outpostsOn(n.body).filter { $0.closedUntil == nil }.reduce(0) { $0 + $1.level }
            income += sd.myIncome * Double(lv)
        }
        if income > 0 {
            state.cash += income
            state.totalRevenue += income
            withSpace { $0.revenue += income }
        }
    }

    private mutating func myPlanetDay(_ body: String) {
        guard let pd = planetDef, let e = planetEcon(body), let n = spaceNation(on: body) else { return }
        let day = state.dayInt
        let tariff = planetTariff(body, e), share = planetShare(body), port = planetPortIncome(e)
        let budget = planetBudgetSpend(body, e), upkeep = planetPortUpkeep(e), interest = planetInterest(e)
        let split = pd.split
        withPEcon(body) { e in
            e.treasury += tariff + share + port - budget - upkeep - interest
            e.monthIncome += tariff + share + port
            e.monthSpend += budget + upkeep
            e.monthInterest += interest
            e.today = ["tariff": tariff, "share": share, "port": port, "supply": e.pendingSupply,
                       "station": budget * (split["station"] ?? 0.4), "supplyBudget": budget * (split["supply"] ?? 0.35),
                       "security": budget * (split["security"] ?? 0.25), "upkeep": upkeep, "interest": interest]
            e.pendingSupply = 0
        }

        // 国库见底：先借短期债，借不到就欠着
        if let e2 = planetEcon(body), e2.treasury < 0, e2.distress == nil {
            let need = -e2.treasury
            let amt = planetBondAmounts.first { $0 >= need } ?? planetBondAmounts.last ?? 20
            if canIssuePlanetBond(body, amt) == nil {
                issuePlanetBond(body, amt, days: 90, quiet: true)
                news(LS("{0}的国库见底，发了一笔 {1} 的短期星际债券", LD(n.name), Money.format(amt)), .warn)
                withPEcon(body) { $0.unpaidDays = 0 }
            } else {
                withPEcon(body) { $0.unpaidDays += 1 }
                if let e3 = planetEcon(body) {
                    if e3.unpaidDays == 10 {
                        news(LS("{0}的国库是负的，又借不到钱。欠满 30 天就会违约，可以从集团放点钱进去，或者把预算调紧", LD(n.name)), .warn)
                    }
                    if e3.unpaidDays > 30 {
                        let owed = -e3.treasury
                        withPEcon(body) { $0.treasury = 0 }
                        startPlanetDistress(body, owed: owed, why: LS("{0}欠了一个月的账还不上，宣布暂停偿还", LD(n.name)))
                    }
                }
            }
        } else if planetEcon(body)?.treasury ?? 0 >= 0 {
            withPEcon(body) { $0.unpaidDays = 0 }
        }

        // 债券到期
        for b in planetEcon(body)?.bonds ?? [] where b.due <= day { payPlanetBond(body, b) }

        // 重组期
        if let ds = planetEcon(body)?.distress {
            if day >= ds.until { finishPlanetDistress(body) }
            else if !(planetEcon(body)?.distressOffered ?? true), !state.blocked { offerPlanetDistress(body) }
        }

        // 每 30 天
        if let e4 = planetEcon(body), day - e4.lastMonthDay >= 30 { closePlanetMonth(body) }
    }

    private mutating func payPlanetBond(_ body: String, _ b: NationBond) {
        guard let e = planetEcon(body), let n = spaceNation(on: body) else { return }
        if e.treasury >= b.amount {
            withPEcon(body) { e in e.treasury -= b.amount; e.bonds.removeAll { $0.id == b.id } }
            return
        }
        if e.distress == nil, e.rating >= 4, let rate = planetRate(e) {
            let day = state.dayInt
            withPEcon(body) { e in
                e.bonds.removeAll { $0.id == b.id }
                e.bonds.append(NationBond(id: e.nextID, amount: b.amount, rate: rate, issued: day, due: day + 360))
                e.nextID += 1
            }
            news(LS("{0}的一笔 {1} 星际债券到期，借新还旧，新利率 {2}%", LD(n.name), Money.format(b.amount), String(format: "%.1f", rate * 100)), .info)
            return
        }
        if e.distress != nil {
            withPEcon(body) { e in e.bonds.removeAll { $0.id == b.id }; e.distress?.owed += b.amount }
            return
        }
        withPEcon(body) { e in e.bonds.removeAll { $0.id == b.id } }
        startPlanetDistress(body, owed: b.amount, why: LS("{0}有一笔 {1} 的星际债券到期还不上，宣布暂停偿还", LD(n.name), Money.format(b.amount)))
    }

    private mutating func closePlanetMonth(_ body: String) {
        guard let pd = planetDef, let e = planetEcon(body), let n = spaceNation(on: body) else { return }
        let day = state.dayInt
        let m = NationMonth(day: day, income: e.monthIncome, spend: e.monthSpend, interest: e.monthInterest)
        withPEcon(body) { e in
            e.history.append(m)
            if e.history.count > 12 { e.history.removeFirst(e.history.count - 12) }
            e.monthIncome = 0; e.monthSpend = 0; e.monthInterest = 0
            e.lastMonthDay = day
        }
        // 意外
        if state.rng.chance(pd.shockChance) {
            let amt = (pd.shockMin + state.rng.double() * (pd.shockMax - pd.shockMin)).rounded()
            withPEcon(body) { e in e.treasury -= amt; e.monthSpend += amt }
            let storm = state.rng.chance(0.5)
            news(storm ? LS("太阳风暴打坏了{0}的轨道站，维修花了 {1}", LD(n.name), Money.format(amt))
                       : LS("一艘补给船在{0}的轨道上出了事故，国库赔了 {1}", LD(n.name), Money.format(amt)), .warn)
        }
        // 评级
        if let e2 = planetEcon(body) {
            let r = planetRating(body, e2)
            if r != e2.rating {
                withPEcon(body) { $0.rating = r }
                news(r > e2.rating ? LS("评级机构把{0}的评级上调到 {1}", LD(n.name), ratingName(r)) : LS("评级机构把{0}的评级下调到 {1}", LD(n.name), ratingName(r)),
                     r > e2.rating ? .good : .warn)
            }
        }
        // 分红
        if let e3 = planetEcon(body), e3.distress == nil, e3.unpaidDays == 0, e3.dividend > 0 {
            let keep = e3.dividend == 1 ? pd.dividendReserve : 0
            let amt = (min(e3.treasury - keep, planetFree(e3))).rounded(.down)
            if amt >= 1 {
                payToGroup(body, amt)
                news(LS("{0}这个月给集团分红 {1}", LD(n.name), Money.format(amt)), .good)
            }
        }
    }

    // MARK: 违约、重组、清算

    func planetOwed(_ e: PlanetEcon) -> Double { (e.distress?.owed ?? 0) + max(0, -e.treasury) }

    private mutating func startPlanetDistress(_ body: String, owed: Double, why: String) {
        guard let pd = planetDef, planetEcon(body)?.distress == nil else { return }
        let day = state.dayInt
        withPEcon(body) { e in
            e.distress = NationDistress(since: day, until: day + pd.distressDays, owed: owed)
            e.distressOffered = false
            e.rating = 0
            e.lastDefault = day
            e.unpaidDays = 0
        }
        bumpPlanetStats { $0.defaults += 1 }
        news(why, .bad)
        if !state.blocked { offerPlanetDistress(body) }
    }

    private mutating func offerPlanetDistress(_ body: String) {
        guard let e = planetEcon(body), let ds = e.distress, let n = spaceNation(on: body) else { return }
        withPEcon(body) { $0.distressOffered = true }
        let owed = planetOwed(e)
        let left = max(0, ds.until - state.dayInt)
        let tag = "\(body)"
        var choices = [
            ChoiceDef(label: LS("紧缩"), effects: [EffectDef(type: "planetdebt", value: 0)],
                      hint: LS("预算砍一半，前哨的加成和查缉的照顾都打折；{0} 天后看国库够不够还", left), symbol: "scissors"),
        ]
        if e.port > 0 {
            choices.append(ChoiceDef(label: LS("卖太空港"), effects: [EffectDef(type: "planetdebt", value: 1)],
                                     hint: LS("卖给 AI 商会，大约收回 {0}", Money.format((e.portInvested * 0.7).rounded())), symbol: "building.2.crop.circle"))
        }
        choices.append(ChoiceDef(label: LS("集团注资"), effects: [EffectDef(type: "planetdebt", value: 2)],
                                 hint: LS("从集团账上拿 {0} 补上，重组马上结束", Money.format(owed.rounded(.up))), symbol: "banknote.fill"))
        choices.append(ChoiceDef(label: LS("和债权人谈"), effects: [EffectDef(type: "planetdebt", value: 3)],
                                 hint: LS("欠的钱打六折，半年里评级最高只能到 CC"), symbol: "person.2.fill"))
        state.pending = PendingEvent(eventID: "planetdebt:\(tag):\(state.dayInt)", title: LS("{0}违约了", LD(n.name)),
                                     text: LS("{0}有 {1} 的债还不上。接下来 {2} 天是重组期：想办法把钱补上，否则这个国家会被破产清算。清算不会有任何伤亡：太空港和轨道站公开拍卖，前哨降一级、关停 20 天，星球回到原来的管理处手里。", LD(n.name), Money.format(owed.rounded(.up)), left),
                                     concept: nil, choices: choices, country: nil, region: nil, cost: owed, symbol: "exclamationmark.triangle.fill")
    }

    func planetChoiceBlock(_ p: PendingEvent, _ c: ChoiceDef) -> String? {
        if c.effects.first?.type == "planetdebt" {
            let parts = p.eventID.split(separator: ":").map(String.init)
            guard parts.count >= 2, let e = planetEcon(parts[1]) else { return nil }
            let action = Int(c.effects.first?.amount ?? 0)
            if action == 1 && e.port == 0 { return LS("没有太空港可以卖") }
            if action == 2 && state.cash < planetOwed(e) { return LS("集团现金不够 {0}", Money.format(planetOwed(e).rounded(.up))) }
        }
        if c.effects.first?.type == "planetauction", c.effects.first?.amount == 0 {
            return state.cash < p.cost ? LS("集团现金不够 {0}", Money.format(p.cost)) : nil
        }
        return nil
    }

    mutating func resolvePlanetDebt(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("planetdebt:") else { return false }
        state.pending = nil
        let parts = p.eventID.split(separator: ":").map(String.init)
        guard parts.count >= 2, let e = planetEcon(parts[1]), let ds = e.distress, let n = spaceNation(on: parts[1]), let rates = econDef?.rates else { return true }
        let body = parts[1]
        var action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 0) : nil } ?? 0
        if let c = choice, c < p.choices.count, planetChoiceBlock(p, p.choices[c]) != nil { action = 0 }
        let owed = planetOwed(e)
        let day = state.dayInt
        switch action {
        case 1:
            let price = (e.portInvested * 0.7).rounded()
            withPEcon(body) { e in e.port = 0; e.portInvested = 0; e.treasury += price; e.distress?.path = "sell" }
            news(LS("{0}把太空港卖给了 AI 商会，收回 {1}", LD(n.name), Money.format(price)), .warn)
            // 卖完够还就马上结束
            if let e2 = planetEcon(body), e2.treasury >= ds.owed {
                withPEcon(body) { e in e.treasury -= ds.owed; e.distress = nil; e.rating = 2 }
                news(LS("{0}还上了欠的 {1}，重组结束，评级从 D 回到 CC", LD(n.name), Money.format(ds.owed.rounded())), .good)
            }
        case 2:
            state.cash -= owed
            withPEcon(body) { e in e.treasury = max(0, e.treasury); e.distress = nil; e.rating = 3 }
            state.enforcement = min(100, state.enforcement + 1 * difficulty.enforcementScale)
            news(LS("集团拿出 {0} 替{1}还了债，重组结束", Money.format(owed.rounded()), LD(n.name)), .warn)
        case 3:
            let keep = (owed * 0.6).rounded()
            let rate = rates[min(rates.count - 1, 3)]
            withPEcon(body) { e in
                e.treasury = max(0, e.treasury)
                e.distress = nil
                e.bonds = e.bonds.map { var b = $0; b.amount = (b.amount * 0.6).rounded(); return b }
                e.bonds.append(NationBond(id: e.nextID, amount: keep, rate: rate, issued: day, due: day + 720))
                e.nextID += 1
                e.rating = 1
                e.ratingFloorUntil = day + 180
            }
            news(LS("{0}和债权人谈妥：欠的钱打六折，两年内还清", LD(n.name)), .warn)
        default:
            withPEcon(body) { $0.distress?.path = "austerity" }
            news(LS("{0}宣布紧缩，预算砍一半", LD(n.name)), .warn)
        }
        return true
    }

    private mutating func finishPlanetDistress(_ body: String) {
        guard let e = planetEcon(body), let ds = e.distress, let n = spaceNation(on: body) else { return }
        if e.treasury >= ds.owed {
            withPEcon(body) { e in e.treasury -= ds.owed; e.distress = nil; e.rating = 2 }
            news(LS("{0}还上了欠的 {1}，重组结束，评级从 D 回到 CC", LD(n.name), Money.format(ds.owed.rounded())), .good)
        } else {
            liquidatePlanet(body, LS("{0}重组期满还是还不上钱", LD(n.name)))
        }
    }

    /// 破产清算：太空港和轨道站拍卖，前哨降一级、关停 20 天，星球回到原来的管理处手里
    mutating func liquidatePlanet(_ body: String, _ why: String) {
        guard let pd = planetDef, let n = spaceNation(on: body), let e = n.econ, let d = spaceDef else { return }
        let assets = e.portInvested * 0.6 + max(0, e.treasury)
        let debt = planetDebt(e) + (e.distress?.owed ?? 0)
        let left = max(0, assets - debt).rounded()
        let day = state.dayInt
        let authority = LD(coloniesOn(body).first?.authority ?? "")
        let bodyName = LD(d.body(body)?.name ?? body)
        let corona = space?.corona?.station != nil
        withSpace { s in
            s.nations?.removeAll { $0.body == body }
            var cd = s.stateCooldown ?? [:]
            cd[body] = day + pd.refoundCooldown
            s.stateCooldown = cd
            for i in s.outposts.indices where d.colony(s.outposts[i].colony)?.body == body {
                s.outposts[i].level = max(1, s.outposts[i].level - 1)
                s.outposts[i].closedUntil = day + 20
            }
        }
        bumpPlanetStats { $0.liquidations += 1 }
        state.cash += left
        state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
        news(LS("{0}。清算管理人接管了{1}，太空港和轨道站公开拍卖，前哨降一级、关停 20 天，还完债剩下 {2} 退回集团", why, LD(n.name), Money.format(left)), .bad)
        news(LS("{0}的星城回到了{1}手里，{2} 天以后才能在这里再建国", bodyName, authority, pd.refoundCooldown), .info)
        if corona { news(LS("日冕族发来一段很乱的信号，像是在问：那里的秩序去哪了？"), .info) }
        if e.port > 0, !state.blocked {
            let price = (e.portInvested * 0.5).rounded()
            let income = ((planetDef?.portIncome ?? 0) * Double(e.port) * 0.5 * 100).rounded() / 100
            state.pending = PendingEvent(eventID: "planetauction:mine:\(body):\(e.port)", title: LS("{0}的清算拍卖", LD(n.name)),
                                         text: LS("清算管理人正在拍卖{0}的太空港（{1} 级），起拍价 {2}。买下后归集团所有，每天大约带来 {3}。", LD(n.name), e.port, Money.format(price), Money.format(income)),
                                         concept: nil,
                                         choices: [ChoiceDef(label: LS("买下太空港"), effects: [EffectDef(type: "planetauction", value: 0)], hint: LS("花 {0}", Money.format(price)), symbol: "hammer.fill"),
                                                   ChoiceDef(label: LS("不参与"), effects: [EffectDef(type: "planetauction", value: 1)], hint: LS("让 AI 商会买走"), symbol: "xmark")],
                                         country: nil, region: nil, cost: price, symbol: "hammer.fill")
        }
    }

    mutating func resolvePlanetAuction(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("planetauction:") else { return false }
        state.pending = nil
        let buy = choice.flatMap { $0 < p.choices.count ? p.choices[$0] : nil }.map { $0.effects.first?.amount == 0 && planetChoiceBlock(p, $0) == nil } ?? false
        let parts = p.eventID.split(separator: ":").map(String.init)
        guard buy, parts.count >= 3, let d = spaceDef else {
            news(LS("拍卖结束，太空港被 AI 商会买走了"), .info)
            return true
        }
        state.cash -= p.cost
        let bodyName = LD(d.body(parts[2])?.name ?? parts[2])
        let income: Double
        if parts[1] == "mine", parts.count >= 4 {
            income = ((planetDef?.portIncome ?? 0) * Double(Int(parts[3]) ?? 1) * 0.5 * 100).rounded() / 100
        } else {
            income = (p.cost / 110 * 100).rounded() / 100
        }
        let name = LS("{0}太空港的股份", bodyName)
        let day = state.dayInt
        withSpace { s in
            var h = s.holdings ?? []
            h.append(NationHolding(id: (h.map(\.id).max() ?? 0) + 1, name: name, income: income, day: day))
            s.holdings = h
        }
        bumpPlanetStats { $0.bought += 1 }
        news(LS("你在拍卖会上买下了{0}，每天给集团带来 {1}", name, Money.format(income)), .good)
        return true
    }

    // MARK: AI 商会的国家

    private mutating func aiPlanetRound(_ body: String) {
        guard let pd = planetDef, let n = spaceNation(on: body), var a = n.aiEcon, let d = spaceDef else { return }
        let day = state.dayInt
        let bodyName = LD(d.body(body)?.name ?? body)
        // 重组期结束：母集团救，或者清算
        if let until = a.distressUntil {
            guard day >= until else { return }
            if state.rng.chance(0.5) {
                a.debt = 0; a.treasury = 10; a.rating = 2; a.distressUntil = nil
                withPlanet(body) { $0.aiEcon = a }
                news(LS("{0}给{1}注资，{2}的重组结束", n.ownerName, LD(n.name), bodyName), .info)
            } else {
                liquidateAIPlanet(body)
            }
            return
        }
        let colonies = Double(max(1, coloniesOn(body).count))
        let income = pd.aiIncomePerColony * colonies * 10 * (1 + 0.25 * Double(a.port))
        var mult: Double
        switch a.style {
        case "expand": mult = 1.12
        case "gamble": mult = 0.9 + 0.45 * state.rng.double()
        default: mult = 0.85
        }
        mult += (state.rng.double() - 0.5) * 0.1
        var spend = income * mult + a.debt * 0.06 * 10 / 365
        if state.rng.chance(0.04) { spend += income * (1 + state.rng.double()) }
        a.treasury += income - spend
        let cap = income * 3 * Double(max(1, a.rating)) / 6
        if a.treasury < 0 {
            if a.debt - a.treasury <= cap {
                a.debt -= a.treasury
                a.treasury = 0
            } else {
                a.distressUntil = day + pd.distressDays
                a.rating = 0
                withPlanet(body) { $0.aiEcon = a }
                bumpPlanetStats { $0.aiDefaults += 1 }
                news(LS("{0}（{1}在{2}的国家）还不上星际债券，进入重组。那里的税和查缉这阵子都松了", LD(n.name), n.ownerName, bodyName), .info)
                return
            }
        }
        if a.style == "expand" && a.port < 3 && a.treasury > 60 { a.treasury -= 50; a.port += 1 }
        if a.debt > 0 && a.treasury > 30 { let pay = min(a.debt, a.treasury - 20); a.debt -= pay; a.treasury -= pay }
        var s = 70 - 40 * min(2, a.debt / max(1, income * 3))
        if a.treasury > 40 { s += 5 }
        a.rating = [5.0, 15, 25, 35, 45, 55, 65, 75, 85].filter { s >= $0 }.count
        withPlanet(body) { $0.aiEcon = a }
    }

    private mutating func liquidateAIPlanet(_ body: String) {
        guard let n = spaceNation(on: body), let a = n.aiEcon, let d = spaceDef else { return }
        let bodyName = LD(d.body(body)?.name ?? body)
        withSpace { s in s.nations?.removeAll { $0.body == body } }
        bumpPlanetStats { $0.aiLiquidations += 1 }
        news(LS("{0}被破产清算，{1}的星城回到原来的管理处手里，税和查缉恢复正常", LD(n.name), bodyName), .good)
        if !state.blocked, !state.isSpectator {
            let price = (40 + 30 * Double(a.port)).rounded()
            let income = (price / 110 * 100).rounded() / 100
            state.pending = PendingEvent(eventID: "planetauction:ai:\(body)", title: LS("{0}的清算拍卖", LD(n.name)),
                                         text: LS("清算管理人正在拍卖{0}在{1}的太空港股份，起拍价 {2}。买下后每天大约带来 {3}。", n.ownerName, bodyName, Money.format(price), Money.format(income)),
                                         concept: nil,
                                         choices: [ChoiceDef(label: LS("买下股份"), effects: [EffectDef(type: "planetauction", value: 0)], hint: LS("花 {0}", Money.format(price)), symbol: "hammer.fill"),
                                                   ChoiceDef(label: LS("不参与"), effects: [EffectDef(type: "planetauction", value: 1)], hint: LS("让别的商会买走"), symbol: "xmark")],
                                         country: nil, region: nil, cost: price, symbol: "hammer.fill")
        }
    }

    // MARK: AI 代管

    mutating func autoManagePlanets() {
        guard planetDef != nil, !state.isSpectator else { return }
        for n in myPlanetStates {
            let body = n.body
            guard let e = planetEcon(body), e.distress == nil else { continue }
            // 有两座以上星城的星球先攒钱建太空港（到 2 级），其他时候留储备分红
            let saving = planetPortCost(e) != nil && e.port < 2 && coloniesOn(body).count >= 2
            let mode = saving ? 0 : 1
            if e.dividend != mode { setPlanetDividend(body, mode) }
            let net = planetNet(body, e)
            let want = e.treasury > 60 && net > 0 ? 2 : (e.treasury < 10 && net < 0 ? 0 : 1)
            if want != e.level { setPlanetLevel(body, want) }
            if let cost = planetPortCost(e) {
                if canBuildPlanetPort(body) == nil && e.treasury > cost + 25 {
                    buildPlanetPort(body)
                } else if e.rating >= 7, e.treasury + 50 > cost + 25, canIssuePlanetBond(body, 50) == nil, planetDebt(e) == 0 {
                    issuePlanetBond(body, 50, days: 360)
                    if canBuildPlanetPort(body) == nil { buildPlanetPort(body) }
                }
            }
            if let e2 = planetEcon(body) {
                for b in e2.bonds where e2.treasury > b.amount + 40 && canRepayPlanet(body, b.id) == nil { repayPlanetBond(body, b.id); break }
            }
            if let e3 = planetEcon(body), e3.treasury < 0, e3.unpaidDays > 15, canInjectPlanet(body) == nil, state.cash > 200 { injectPlanet(body) }
        }
    }

    func autoPlanetChoice(_ p: PendingEvent) -> Int? {
        if p.eventID.hasPrefix("planetdebt:") {
            for want in [2, 1, 3, 0] {
                if let i = p.choices.firstIndex(where: { Int($0.effects.first?.amount ?? -1) == want && planetChoiceBlock(p, $0) == nil }) { return i }
            }
        }
        if p.eventID.hasPrefix("planetauction:") {
            let ok = state.cash > p.cost * 3
            return p.choices.firstIndex { $0.effects.first?.amount == (ok ? 0 : 1) }
        }
        return nil
    }
}

extension GameEngine {
    /// 截图用：直接改一个星球国家
    mutating func withSpaceNation(_ body: String, _ f: (inout SpaceNation) -> Void) { withPlanet(body, f) }
}

/// 截图用：星球的名字
func d0Name(_ e: GameEngine, _ body: String) -> String { e.spaceDef?.body(body)?.name ?? body }
