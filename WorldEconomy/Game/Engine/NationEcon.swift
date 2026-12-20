import Foundation

// MARK: - 1.18 国家经营
// 国家像一家公司那样经营：预算、收入、产业园、国债和信用评级、货币、居民、季度财报。
// 经营不好会违约、重组、破产清算；没有战争和伤亡，冲突都是商业手段。
// 数值都写在 game_config.json 的 nation.econ 里。

/// 一块产业园
struct NationPark: Codable, Hashable, Identifiable {
    var id: Int
    var kind: String
    var level: Int
    var built: Int
    /// 一共投进去多少钱（清算时按它估价）
    var invested: Double
}

/// 一笔国债
struct NationBond: Codable, Hashable, Identifiable {
    var id: Int
    var amount: Double
    /// 年利率
    var rate: Double
    var issued: Int
    var due: Int
}

/// 一段时间内生效的小改变（季度财报里的决定留下的）
struct NationMod: Codable, Hashable {
    var key: String
    var value: Double
    var until: Int
}

/// 一个月的账
struct NationMonth: Codable, Hashable {
    var day: Int
    var income: Double
    var spend: Double
    var interest: Double
}

/// 违约以后的重组期
struct NationDistress: Codable, Hashable {
    var since: Int
    var until: Int
    /// 欠着没还的本金
    var owed: Double
    /// 选了哪条路：austerity / sell / 空着表示还没选
    var path: String? = nil
}

struct NationEcon: Codable, Hashable {
    /// 预算档位：0 紧、1 正常、2 宽
    var level = 1
    /// 六项预算的比例，加起来是 1
    var shares: [String: Double]
    var parks: [NationPark] = []
    var bonds: [NationBond] = []
    /// 0 = D … 9 = AAA
    var rating = 6
    /// usd / peg / float
    var currency = "usd"
    var reserves = 0.0
    var inflation = 0.0
    /// 汇率（浮动时会动，1 是起点）
    var fx = 1.0
    /// 居民，单位千人
    var population: Double
    /// 来注册的外国公司
    var firms = 0
    var research = 0.0
    var mods: [NationMod] = []
    var history: [NationMonth] = []
    var monthIncome = 0.0
    var monthSpend = 0.0
    var monthInterest = 0.0
    var lastMonthDay: Int
    var lastQuarterDay: Int
    var distress: NationDistress? = nil
    var bailoutUsed = false
    var ratingFloorUntil = 0
    var lastVoteDay = -999
    /// 最近一次违约在第几天（一年以后评级就不再因为它扣分）
    var lastDefault = -999
    var nextID = 1
    /// 昨天的收支，界面上显示
    var today: [String: Double] = [:]
}

/// AI 国家的账
struct RivalEcon: Codable, Hashable {
    /// steady 稳健 / expand 扩张 / gamble 投机
    var style: String
    var treasury: Double
    var debt: Double
    var rating: Int
    var tariff: Double
    var distressUntil: Int? = nil
}

/// 自己集团从清算拍卖里买下来的资产，每天给集团带来一点收入
struct NationHolding: Codable, Hashable, Identifiable {
    var id: Int
    var name: String
    var income: Double
    var day: Int
}

struct NationStats: Codable, Hashable {
    var founded = 0
    var defaults = 0
    var liquidations = 0
    var aiDefaults = 0
    var aiLiquidations = 0
    var bought = 0
}

extension GameEngine {

    var econDef: NationEconDef? { nationDef?.econ }
    var myEcon: NationEcon? { myNation?.econ }

    fileprivate mutating func withEcon(_ f: (inout NationEcon) -> Void) {
        guard var w = state.nations, var n = w.mine, var e = n.econ else { return }
        f(&e)
        n.econ = e
        w.mine = n
        state.nations = w
    }

    fileprivate mutating func withNationX(_ f: (inout Nation) -> Void) {
        guard var w = state.nations, var n = w.mine else { return }
        f(&n)
        w.mine = n
        state.nations = w
    }

    fileprivate mutating func withWorldX(_ f: (inout NationWorld) -> Void) {
        var w = nationWorld
        f(&w)
        state.nations = w
    }

    var nationStats: NationStats { nationWorld.stats ?? NationStats() }
    fileprivate mutating func bumpStats(_ f: (inout NationStats) -> Void) {
        var s = nationStats
        f(&s)
        withWorldX { $0.stats = s }
    }

    // MARK: 建国时

    func freshEcon(method: String) -> NationEcon {
        let d = econDef
        let pop = d?.population[method] ?? 100
        let day = state.dayInt
        var shares: [String: Double] = [:]
        for b in d?.budget ?? [] { shares[b.id] = 1 / Double(max(1, d?.budget.count ?? 6)) }
        return NationEcon(shares: shares, population: pop, lastMonthDay: day, lastQuarterDay: day)
    }

    /// 1.18 以前建的国家没有账本，第一次用到时补上
    mutating func ensureEcon() {
        guard let n = myNation, n.econ == nil else { return }
        let e = freshEcon(method: n.method)
        withNationX { $0.econ = e }
    }

    // MARK: 评级和利率

    static let ratingNames = ["D", "C", "CC", "CCC", "B", "BB", "BBB", "A", "AA", "AAA"]
    func ratingName(_ r: Int) -> String { Self.ratingNames[min(9, max(0, r))] }

    /// 这个评级借钱的年利率
    func bondRate(_ rating: Int) -> Double? {
        guard let d = econDef, rating >= 1 else { return nil }
        let base = d.rates[min(d.rates.count - 1, max(0, rating))]
        return base + Double(min(3, nationWorld.defaultRecord ?? 0)) * d.defaultPenalty
    }

    /// 一年的收入（按最近几个月估）
    var nationAnnualIncome: Double {
        guard let e = myEcon else { return 0 }
        let months = e.history.suffix(3)
        if months.isEmpty { return max(1, nationGross) * 365 }
        return max(1, months.map(\.income).reduce(0, +) / Double(months.count) * 12)
    }

    var nationDebt: Double { myEcon?.bonds.reduce(0) { $0 + $1.amount } ?? 0 }

    /// 每天的利息
    var nationInterest: Double { (myEcon?.bonds ?? []).reduce(0) { $0 + $1.amount * $1.rate / 365 } }

    /// 按现在的评级还能借多少
    var debtCap: Double {
        guard let d = econDef, let e = myEcon else { return 0 }
        return nationAnnualIncome * d.debtCap[min(d.debtCap.count - 1, max(0, e.rating))]
    }

    func computeRating(_ e: NationEcon, _ n: Nation) -> Int {
        if e.distress != nil { return 0 }
        let ratio = nationDebt / max(1, nationAnnualIncome)
        let deficits = e.history.suffix(3).filter { $0.income < $0.spend + $0.interest }.count
        var s = 70.0
        s -= 30 * min(2, ratio)
        s -= 6 * Double(deficits)
        s += (n.support - 50) / 2.5
        s -= 4 * Double(n.sanctions.count)
        s -= 2 * e.inflation
        if state.dayInt - e.lastDefault < 360 { s -= 15 }
        if e.reserves > 50 { s += 5 }
        if n.treasury < 0 { s -= 10 }
        s += modSum("rating", e)
        let cuts = [5.0, 15, 25, 35, 45, 55, 65, 75, 85]
        var r = cuts.filter { s >= $0 }.count
        if state.dayInt < e.ratingFloorUntil { r = min(r, 2) }
        return r
    }

    func modSum(_ key: String, _ e: NationEcon? = nil) -> Double {
        let day = state.dayInt
        return (e ?? myEcon)?.mods.filter { $0.key == key && $0.until > day }.reduce(0) { $0 + $1.value } ?? 0
    }

    // MARK: 预算

    /// 某一项预算够不够：1 是刚好，低于 1 不够
    func budgetAdequacy(_ id: String) -> Double {
        guard let d = econDef, let e = myEcon else { return 1 }
        let mult = d.levels[min(d.levels.count - 1, max(0, e.level))].mult
        return (e.shares[id] ?? 0) * Double(d.budget.count) * mult
    }

    /// 预算效果：-1（完全没钱）到 +0.5（投得很足）
    func budgetEffect(_ id: String) -> Double { min(1.5, budgetAdequacy(id)) - 1 }

    /// 每天的预算支出
    var budgetSpend: Double {
        guard let d = econDef, let e = myEcon else { return 0 }
        let lv = d.levels[min(d.levels.count - 1, max(0, e.level))]
        let size = 1 + (e.population / 1000) * 0.3 + Double(e.parks.count) * 0.1
        return d.budgetBase * size * lv.mult * (myEcon?.distress?.path == "austerity" ? 0.5 : 1)
    }

    func canSetBudget() -> String? {
        guard myNation != nil else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        return nil
    }

    mutating func setBudgetLevel(_ lv: Int) {
        guard canSetBudget() == nil, let d = econDef else { return }
        let v = min(d.levels.count - 1, max(0, lv))
        withEcon { $0.level = v }
    }

    /// 把一项预算调多或调少（别的项按比例让出来）
    mutating func nudgeBudget(_ id: String, by delta: Double) {
        guard canSetBudget() == nil, var shares = myEcon?.shares else { return }
        let old = shares[id] ?? 0
        let new = min(0.6, max(0, old + delta))
        let restOld = 1 - old, restNew = 1 - new
        for k in shares.keys where k != id {
            shares[k] = restOld > 0.0001 ? (shares[k] ?? 0) / restOld * restNew : restNew / Double(max(1, shares.count - 1))
        }
        shares[id] = new
        withEcon { $0.shares = shares }
    }

    mutating func resetBudget() {
        guard canSetBudget() == nil, let d = econDef else { return }
        var s: [String: Double] = [:]
        for b in d.budget { s[b.id] = 1 / Double(d.budget.count) }
        withEcon { $0.shares = s }
    }

    // MARK: 收入

    /// 关税、过路费这些原来的收入（按港口预算、汇率、AI 国家抢船调整）
    var nationTariffIncome: Double {
        guard let n = myNation else { return 0 }
        var v = nationIncome
        v *= 1 + 0.25 * budgetEffect("port")
        // AI 国家关税比你低，会抢走一部分船
        let cheaper = rivalNations.filter { ($0.econ?.tariff ?? 0.06) < n.tariff - 0.005 }.count
        v *= max(0.6, 1 - 0.05 * Double(cheaper))
        v *= 1 + modSum("port")
        return max(0, v)
    }

    var nationResidentTax: Double {
        guard let d = econDef, let e = myEcon, let n = myNation else { return 0 }
        let low = n.laws.contains("lowTax") ? 0.6 : 1
        return e.population / 1000 * d.residentTax * low
    }

    var nationFirmFees: Double {
        guard let d = econDef, let e = myEcon else { return 0 }
        return Double(e.firms) * d.firmFee * (1 + modSum("firms"))
    }

    func parkDef(_ kind: String) -> NationParkDef? { econDef?.parks.first { $0.id == kind } }

    var nationParkIncome: Double {
        guard let e = myEcon else { return 0 }
        var v = 0.0
        for p in e.parks {
            guard let d = parkDef(p.kind) else { continue }
            var inc = d.income * Double(p.level)
            if p.kind == "port" { inc *= 1 + 0.25 * budgetEffect("port") }
            v += inc
        }
        return v
    }

    var nationSeigniorage: Double {
        guard let d = econDef, let e = myEcon else { return 0 }
        switch e.currency {
        case "peg": return e.population / 1000 * d.seigniorage * 0.5
        case "float": return e.population / 1000 * d.seigniorage
        default: return 0
        }
    }

    /// 每天总收入
    var nationGross: Double {
        let fx = myEcon?.currency == "float" ? (myEcon?.fx ?? 1) : 1
        return (nationTariffIncome + nationResidentTax + nationFirmFees + nationParkIncome) * fx + nationSeigniorage + modSum("flat")
    }

    var nationParkUpkeep: Double {
        guard let e = myEcon else { return 0 }
        return e.parks.reduce(0) { $0 + (parkDef($1.kind)?.upkeep ?? 0) * Double($1.level) }
    }

    // MARK: 产业园

    func parkCost(_ kind: String, level: Int) -> Double {
        guard let d = parkDef(kind) else { return 0 }
        return (d.cost * Double(level) * (1 + 0.25 * Double(level - 1))).rounded()
    }

    func parkLocked(_ kind: String) -> String? {
        guard let d = parkDef(kind), let e = myEcon, let n = myNation else { return LS("还没有国家") }
        if e.research < d.research { return LS("研发要到 {0}（现在 {1}）", Int(d.research), Int(e.research)) }
        if let law = d.law, !n.laws.contains(law) { return LS("要先颁布「{0}」", LD(nationDef?.law(law)?.name ?? law)) }
        return nil
    }

    func canBuildPark(_ kind: String) -> String? {
        guard let d = parkDef(kind), let e = myEcon, let n = myNation, let ed = econDef else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if e.distress != nil { return LS("重组期间不能新建") }
        if let r = parkLocked(kind) { return r }
        let existing = e.parks.first { $0.kind == kind }
        if let p = existing, p.level >= d.maxLevel { return LS("已经是最高级了") }
        if existing == nil && e.parks.count >= ed.maxParks { return LS("最多 {0} 块产业园", ed.maxParks) }
        let cost = parkCost(kind, level: (existing?.level ?? 0) + 1)
        if n.treasury < cost { return LS("国库要 {0}", Money.format(cost)) }
        return nil
    }

    /// 建或者升级一块产业园（每种一块，最多三级）
    mutating func buildPark(_ kind: String) {
        guard canBuildPark(kind) == nil, let d = parkDef(kind), let n = myNation else { return }
        let lv = (myEcon?.parks.first { $0.kind == kind }?.level ?? 0) + 1
        let cost = parkCost(kind, level: lv)
        let day = state.dayInt
        withNationX { $0.treasury -= cost }
        withEcon { e in
            if let i = e.parks.firstIndex(where: { $0.kind == kind }) {
                e.parks[i].level = lv
                e.parks[i].invested += cost
            } else {
                e.parks.append(NationPark(id: e.nextID, kind: kind, level: 1, built: day, invested: cost))
                e.nextID += 1
            }
        }
        news(lv == 1 ? LS("{0}建起了{1}", n.name, LD(d.name)) : LS("{0}的{1}升到 {2} 级", n.name, LD(d.name), lv), .good)
    }

    // MARK: 国债

    var bondAmounts: [Double] { econDef?.bondAmounts ?? [50, 100, 200] }
    var bondTerms: [Int] { econDef?.bondTerms ?? [180, 360, 720] }

    func canIssueBond(_ amount: Double) -> String? {
        guard let e = myEcon else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if e.distress != nil { return LS("违约了，没人肯借") }
        guard bondRate(e.rating) != nil else { return LS("评级太低，借不到钱") }
        if nationDebt + amount > debtCap { return LS("按 {0} 评级最多借 {1}，已经借了 {2}", ratingName(e.rating), Money.format(debtCap), Money.format(nationDebt)) }
        return nil
    }

    /// 发一笔国债，钱进国库
    @discardableResult
    mutating func issueBond(_ amount: Double, days: Int, quiet: Bool = false) -> Bool {
        guard canIssueBond(amount) == nil, let e = myEcon, let rate = bondRate(e.rating), let n = myNation else { return false }
        let day = state.dayInt
        withEcon { e in
            e.bonds.append(NationBond(id: e.nextID, amount: amount, rate: rate, issued: day, due: day + days))
            e.nextID += 1
        }
        withNationX { $0.treasury += amount }
        if !quiet { news(LS("{0}发了 {1} 国债，年利率 {2}%，{3} 天后到期", n.name, Money.format(amount), String(format: "%.1f", rate * 100), days), .info) }
        return true
    }

    func canRepay(_ id: Int) -> String? {
        guard let b = myEcon?.bonds.first(where: { $0.id == id }), let n = myNation else { return LS("没有这笔债") }
        return n.treasury < b.amount ? LS("国库要 {0}", Money.format(b.amount)) : nil
    }

    /// 提前还掉一笔国债
    mutating func repayBond(_ id: Int) {
        guard canRepay(id) == nil, let b = myEcon?.bonds.first(where: { $0.id == id }) else { return }
        withNationX { $0.treasury -= b.amount }
        withEcon { $0.bonds.removeAll { $0.id == id } }
        news(LS("提前还清了一笔 {0} 的国债", Money.format(b.amount)), .good)
    }

    // MARK: 货币

    func canSetCurrency(_ c: String) -> String? {
        guard let e = myEcon, let d = econDef else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if e.currency == c { return nil }
        if c == "peg" && e.reserves + (myNation?.treasury ?? 0) < d.pegReserves { return LS("钉住美元要 {0} 外汇储备", Money.format(d.pegReserves)) }
        return nil
    }

    mutating func setCurrency(_ c: String) {
        guard canSetCurrency(c) == nil, let d = econDef, let e = myEcon, e.currency != c, let n = myNation else { return }
        if c == "peg" && e.reserves < d.pegReserves {
            let need = d.pegReserves - e.reserves
            withNationX { $0.treasury -= need }
            withEcon { $0.reserves += need }
        }
        withEcon { $0.currency = c; if c != "float" { $0.fx = 1 } }
        let names = ["usd": LS("直接用美元"), "peg": LS("本国货币钉住美元"), "float": LS("本国货币自由浮动")]
        news(LS("{0}改了货币：{1}", n.name, names[c] ?? c), .info)
    }

    func canPrintMoney() -> String? {
        guard let e = myEcon else { return LS("还没有国家") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if e.currency == "usd" { return LS("直接用美元时不能印钞") }
        return nil
    }

    var printAmount: Double { max(10, (nationAnnualIncome * 0.08).rounded()) }

    /// 印钞：国库多一笔钱，通胀上去
    mutating func printMoney() {
        guard canPrintMoney() == nil, let d = econDef, let n = myNation else { return }
        let amt = printAmount
        withNationX { $0.treasury += amt }
        withEcon { $0.inflation += d.printInflation }
        news(LS("{0}印了 {1} 的钞票，物价开始往上走", n.name, Money.format(amt)), .warn)
    }

    // MARK: 每天

    mutating func nationEconDaily() {
        ensureEcon()
        guard let d = econDef, let n = myNation, let e0 = myEcon else { return }
        let day = state.dayInt

        // 收支
        let tariff = nationTariffIncome, residents = nationResidentTax, firms = nationFirmFees, parks = nationParkIncome
        let seign = nationSeigniorage
        let fx = e0.currency == "float" ? e0.fx : 1
        let gross = (tariff + residents + firms + parks) * fx + seign + modSum("flat")
        let budget = budgetSpend, interest = nationInterest, parkUp = nationParkUpkeep
        let security = nationUpkeep
        withNationX {
            $0.incomeToday = gross
            $0.upkeepToday = security + budget + parkUp
            $0.treasury += gross - budget - parkUp - interest - security
        }
        withEcon {
            $0.monthIncome += gross
            $0.monthSpend += budget + parkUp + security
            $0.monthInterest += interest
            $0.today = ["tariff": tariff * fx, "residents": residents * fx, "firms": firms * fx, "parks": parks * fx, "seign": seign,
                        "budget": budget, "parks_up": parkUp, "security": security, "interest": interest]
        }

        // 研发、居民、注册公司
        let research = budgetAdequacy("research") * d.researchPerDay
        let attract = (n.support - 50) / 50 + 0.5 * budgetEffect("services") + (n.laws.contains("lowTax") ? 0.3 : 0)
            - e0.inflation / 20 - (e0.distress != nil ? 0.5 : 0)
        let popGrowth = e0.population * d.popGrowth * attract
        let popCap = (d.population[n.method] ?? 100) * 4
        let firmCap = n.laws.contains("offshore") ? d.firmCap + 20 * (e0.parks.first { $0.kind == "finance" }?.level ?? 0) : 0
        let addFirm = firmCap > e0.firms && day % 3 == 0 && state.rng.chance(0.6 + 0.2 * budgetEffect("customs"))
        let loseFirm = e0.firms > firmCap || (e0.distress != nil && day % 5 == 0)
        withEcon { e in
            e.research += research
            e.population = min(popCap, max(1, e.population + popGrowth))
            if addFirm { e.firms += 1 } else if loseFirm && e.firms > 0 { e.firms -= 1 }
            e.mods.removeAll { $0.until <= day }
        }

        // 海关预算：所在国家的警觉慢慢降
        if let i = idx(n.host) {
            state.countries[i].alert = max(0, state.countries[i].alert - 0.04 * (1 + budgetEffect("customs")))
        }

        // 浮动汇率
        if e0.currency == "float" {
            let step = (state.rng.double() - 0.5) * 0.02 - e0.inflation * 0.0008
            withEcon { $0.fx = min(1.3, max(0.7, $0.fx + step)) }
        }

        // 钉住美元：盈余的一成存进储备；国库见底又没储备，钉不住
        if e0.currency == "peg" {
            if gross > budget + interest { withEcon { $0.reserves += (gross - budget - interest) * 0.1 } }
            if n.treasury < 0 && e0.reserves < 5 {
                withEcon { $0.currency = "float"; $0.inflation += d.pegBreakInflation; $0.fx = 0.85 }
                news(LS("{0}的外汇储备见底，钉不住美元了，货币一夜贬值", n.name), .bad)
            }
        }

        // 国库是负的：评级还行就自动借短期债，不行就付不出钱
        if let t = myNation?.treasury, t < 0, myEcon?.distress == nil {
            let need = (-t * 1.5).rounded(.up)
            if canIssueBond(need) == nil {
                issueBond(need, days: 90, quiet: true)
                if day % 15 == 0 { news(LS("{0}的国库见底，借了一笔短期债周转", n.name), .warn) }
                withNationX { $0.unpaidDays = 0 }
            } else {
                withNationX { $0.unpaidDays += 1 }
                if (myNation?.unpaidDays ?? 0) % 10 == 1 { news(LS("{0}付不起安保合同了", n.name), .warn) }
                if (myNation?.unpaidDays ?? 0) > 20, let m = myNation?.mercs.first(where: { $0.value > 0 }) {
                    let u = m.key
                    withNationX { $0.mercs[u, default: 1] -= 1; if $0.mercs[u] == 0 { $0.mercs[u] = nil } }
                    news(LS("一份安保合同到期没续上（{0}）", LD(nationDef?.unit(u)?.name ?? u)), .bad)
                }
                if (myNation?.unpaidDays ?? 0) > 30 { startDistress(owed: -t, why: LS("{0}连续一个月付不出钱，宣布暂停偿还国债", n.name)) }
            }
        } else if (myNation?.treasury ?? 0) >= 0 {
            withNationX { $0.unpaidDays = 0 }
        }

        // 国债到期
        for b in myEcon?.bonds ?? [] where b.due <= day {
            payBondAtMaturity(b)
            if myNation == nil { return }
        }

        // 重组期到了
        if let ds = myEcon?.distress, day >= ds.until {
            finishDistress()
            if myNation == nil { return }
        }

        // 每月
        if let e = myEcon, day - e.lastMonthDay >= 30 { closeMonth() }
        // 每季度财报
        if let e = myEcon, day - e.lastQuarterDay >= 90, !state.blocked, myEcon?.distress == nil { quarterlyReport() }
    }

    private mutating func payBondAtMaturity(_ b: NationBond) {
        guard let n = myNation, let e = myEcon else { return }
        if n.treasury >= b.amount {
            withNationX { $0.treasury -= b.amount }
            withEcon { $0.bonds.removeAll { $0.id == b.id } }
            return
        }
        // 评级还过得去：借新还旧
        if e.distress == nil, e.rating >= 4, let rate = bondRate(e.rating) {
            let day = state.dayInt
            withEcon { e in
                e.bonds.removeAll { $0.id == b.id }
                e.bonds.append(NationBond(id: e.nextID, amount: b.amount, rate: rate, issued: day, due: day + 360))
                e.nextID += 1
            }
            news(LS("{0}的一笔 {1} 国债到期，借新还旧，新利率 {2}%", n.name, Money.format(b.amount), String(format: "%.1f", rate * 100)), .info)
            return
        }
        if e.distress != nil {
            withEcon { $0.bonds.removeAll { $0.id == b.id }; $0.distress?.owed += b.amount }
            return
        }
        withEcon { $0.bonds.removeAll { $0.id == b.id } }
        startDistress(owed: b.amount, why: LS("{0}有一笔 {1} 的国债到期还不上，宣布暂停偿还", n.name, Money.format(b.amount)))
    }

    private mutating func closeMonth() {
        guard let e = myEcon, let n = myNation, let d = econDef else { return }
        let m = NationMonth(day: state.dayInt, income: e.monthIncome, spend: e.monthSpend, interest: e.monthInterest)
        let day = state.dayInt
        withEcon {
            $0.history.append(m)
            if $0.history.count > 12 { $0.history.removeFirst($0.history.count - 12) }
            $0.monthIncome = 0; $0.monthSpend = 0; $0.monthInterest = 0
            $0.lastMonthDay = day
            $0.inflation = max(0, $0.inflation - d.inflationDecay)
        }
        guard let e2 = myEcon, let n2 = myNation else { return }
        let r = computeRating(e2, n2)
        if r != e.rating {
            withEcon { $0.rating = r }
            news(r > e.rating ? LS("评级机构把{0}的评级上调到 {1}", n.name, ratingName(r)) : LS("评级机构把{0}的评级下调到 {1}", n.name, ratingName(r)),
                 r > e.rating ? .good : .warn)
        }
    }

    // MARK: 违约、重组、清算

    var distressDaysLeft: Int { max(0, (myEcon?.distress?.until ?? 0) - state.dayInt) }

    private mutating func startDistress(owed: Double, why: String) {
        guard let d = econDef, let n = myNation, myEcon?.distress == nil else { return }
        let day = state.dayInt
        withEcon {
            $0.distress = NationDistress(since: day, until: day + d.distressDays, owed: owed)
            $0.rating = 0
            $0.lastDefault = day
        }
        withWorldX { $0.defaultRecord = ($0.defaultRecord ?? 0) + 1 }
        bumpStats { $0.defaults += 1 }
        news(why, .bad)
        offerDistressChoices(n)
    }

    /// 重组期的几条路
    private mutating func offerDistressChoices(_ n: Nation) {
        guard let ds = myEcon?.distress else { return }
        let owed = ds.owed + max(0, -n.treasury)
        let best = myEcon?.parks.max { $0.invested < $1.invested }
        var choices = [
            ChoiceDef(label: LS("紧缩"), effects: [EffectDef(type: "nationdebt", value: 0)],
                      hint: LS("预算砍一半，民心掉 10；{0} 天后看国库够不够还", distressDaysLeft), symbol: "scissors"),
            ChoiceDef(label: LS("卖资产"), effects: [EffectDef(type: "nationdebt", value: 1)],
                      hint: best.map { LS("把{0}卖给 AI 商会，大约收回 {1}", LD(parkDef($0.kind)?.name ?? ""), Money.format(($0.invested * 0.7).rounded())) } ?? LS("没有产业园可以卖"),
                      symbol: "building.2.crop.circle"),
        ]
        if !(myEcon?.bailoutUsed ?? true) {
            choices.append(ChoiceDef(label: LS("找国际清算基金"), effects: [EffectDef(type: "nationdebt", value: 2)],
                                     hint: LS("一次还清，条件是废除金融保密和离岸注册，正统性掉 10"), symbol: "building.columns.fill"))
        }
        choices.append(ChoiceDef(label: LS("集团注资"), effects: [EffectDef(type: "nationdebt", value: 3)],
                                 hint: LS("从集团账上拿 {0} 补上，执法机构会多看你一眼", Money.format(owed.rounded(.up))), symbol: "banknote.fill"))
        choices.append(ChoiceDef(label: LS("和债权人谈"), effects: [EffectDef(type: "nationdebt", value: 4)],
                                 hint: LS("欠的钱打六折，半年里评级最高只能到 CC"), symbol: "person.2.fill"))
        state.pending = PendingEvent(eventID: "nationdebt:\(state.dayInt)", title: LS("{0}违约了", n.name),
                                     text: LS("{0}有 {1} 的债还不上。接下来 {2} 天是重组期：想办法把钱补上，否则国家会被破产清算。清算不会有任何伤亡，只是国家的资产会被公开拍卖。", n.name, Money.format(owed.rounded(.up)), distressDaysLeft),
                                     concept: nil, choices: choices, country: n.host, region: nil, cost: owed, symbol: "exclamationmark.triangle.fill")
    }

    func distressChoiceBlock(_ c: ChoiceDef) -> String? {
        guard c.effects.first?.type == "nationdebt", let n = myNation else { return nil }
        let action = Int(c.effects.first?.amount ?? 0)
        let owed = (myEcon?.distress?.owed ?? 0) + max(0, -n.treasury)
        if action == 1 && (myEcon?.parks.isEmpty ?? true) { return LS("没有产业园可以卖") }
        if action == 3 && state.cash < owed { return LS("集团现金不够 {0}", Money.format(owed.rounded(.up))) }
        return nil
    }

    mutating func resolveNationDebt(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("nationdebt:") else { return false }
        state.pending = nil
        guard let n = myNation, let ds = myEcon?.distress, let d = econDef else { return true }
        var action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 0) : nil } ?? 0
        if let c = choice, c < p.choices.count, distressChoiceBlock(p.choices[c]) != nil { action = 0 }
        let owed = ds.owed + max(0, -n.treasury)
        let day = state.dayInt
        switch action {
        case 1:
            if let best = myEcon?.parks.max(by: { $0.invested < $1.invested }) {
                let price = (best.invested * 0.7).rounded()
                withEcon { $0.parks.removeAll { $0.id == best.id }; $0.distress?.path = "sell" }
                withNationX { $0.treasury += price }
                news(LS("{0}把{1}卖给了 AI 商会，收回 {2}", n.name, LD(parkDef(best.kind)?.name ?? ""), Money.format(price)), .warn)
            }
        case 2:
            withNationX {
                $0.treasury = max(0, $0.treasury)
                $0.laws.removeAll { $0 == "secrecy" || $0 == "offshore" }
                $0.legitimacy = max(0, $0.legitimacy - 10)
            }
            let rate = d.rates[4]
            withEcon { e in
                e.bailoutUsed = true
                e.distress = nil
                e.bonds.append(NationBond(id: e.nextID, amount: owed, rate: rate, issued: day, due: day + 720))
                e.nextID += 1
                e.rating = 2
            }
            news(LS("国际清算基金接手了{0}的 {1} 债务，条件是废除金融保密和离岸注册", n.name, Money.format(owed.rounded())), .warn)
        case 3:
            state.cash -= owed
            withNationX { $0.treasury = max(0, $0.treasury) }
            withEcon { $0.distress = nil; $0.rating = 3 }
            state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
            news(LS("集团拿出 {0} 替{1}还了债，重组结束", Money.format(owed.rounded()), n.name), .warn)
        case 4:
            let keep = (owed * 0.6).rounded()
            let rate = d.rates[3]
            withNationX { $0.treasury = max(0, $0.treasury); $0.legitimacy = max(0, $0.legitimacy - 5) }
            withEcon { e in
                e.distress = nil
                e.bonds = e.bonds.map { var b = $0; b.amount = (b.amount * 0.6).rounded(); return b }
                e.bonds.append(NationBond(id: e.nextID, amount: keep, rate: rate, issued: day, due: day + 720))
                e.nextID += 1
                e.rating = 1
                e.ratingFloorUntil = day + 180
            }
            news(LS("{0}和债权人谈妥：欠的钱打六折，两年内还清", n.name), .warn)
        default:
            withEcon { $0.distress?.path = "austerity" }
            withNationX { $0.support = max(0, $0.support - 10) }
            news(LS("{0}宣布紧缩，预算砍一半", n.name), .warn)
        }
        return true
    }

    /// 重组期结束：钱够就还上，不够就清算
    private mutating func finishDistress() {
        guard let n = myNation, let ds = myEcon?.distress else { return }
        if n.treasury >= ds.owed {
            withNationX { $0.treasury -= ds.owed }
            withEcon { $0.distress = nil; $0.rating = 2 }
            news(LS("{0}还上了欠的 {1}，重组结束，评级从 D 回到 CC", n.name, Money.format(ds.owed.rounded())), .good)
        } else {
            liquidateNation(LS("{0}重组期满还是还不上钱", n.name))
        }
    }

    /// 破产清算：清算管理人接管，资产公开拍卖，没有伤亡
    mutating func liquidateNation(_ why: String) {
        guard let n = myNation, let d = econDef else { return }
        let e = n.econ
        let assets = (e?.parks.reduce(0) { $0 + $1.invested * 0.6 } ?? 0) + (e?.reserves ?? 0) + max(0, n.treasury)
        let debt = (e?.bonds.reduce(0) { $0 + $1.amount } ?? 0) + (e?.distress?.owed ?? 0)
        let left = max(0, assets - debt)
        let best = e?.parks.max { $0.invested < $1.invested }
        let day = state.dayInt
        withWorldX {
            $0.mine = nil
            $0.fallen.append(n.name)
            $0.cooldownUntil = day + d.refoundCooldown
        }
        bumpStats { $0.liquidations += 1 }
        state.cash += left
        state.enforcement = min(100, state.enforcement + 3 * difficulty.enforcementScale)
        if let i = idx(n.host) { state.countries[i].alert = min(100, state.countries[i].alert + 10) }
        addExposure(8)
        news(LS("{0}。清算管理人接管了{1}，资产公开拍卖，还完债剩下 {2} 退回集团", why, n.name, Money.format(left.rounded())), .bad)
        switch n.method {
        case "seastead": news(LS("{0}成了一座无主的人工岛，以后谁都可以再买下来", n.capitalName), .info)
        case "proxy": news(LS("{0}换上了过渡政府", name(n.host)), .info)
        default: news(LS("{0}回到了{1}手里", n.capitalName, name(n.host)), .info)
        }
        // 拍卖会上可以把最值钱的产业园买回来，变成集团在海外的资产
        if let b = best, let pd = parkDef(b.kind), !state.blocked {
            let price = (b.invested * 0.5).rounded()
            let income = (pd.income * Double(b.level) * 0.5 * 100).rounded() / 100
            state.pending = PendingEvent(eventID: "nationauction:mine:\(b.kind):\(b.level)", title: LS("{0}的清算拍卖", n.name),
                                         text: LS("清算管理人正在拍卖{0}的资产。{1}（{2} 级）起拍价 {3}，买下后归集团所有，每天大约带来 {4}。", n.name, LD(pd.name), b.level, Money.format(price), Money.format(income)),
                                         concept: nil,
                                         choices: [ChoiceDef(label: LS("买下{0}", LD(pd.name)), effects: [EffectDef(type: "auction", value: 0)], hint: LS("花 {0}", Money.format(price)), symbol: "hammer.fill"),
                                                   ChoiceDef(label: LS("不参与"), effects: [EffectDef(type: "auction", value: 1)], hint: LS("让 AI 商会买走"), symbol: "xmark")],
                                         country: n.host, region: nil, cost: price, symbol: "hammer.fill")
        }
    }

    // MARK: 拍卖

    func auctionChoiceBlock(_ p: PendingEvent, _ c: ChoiceDef) -> String? {
        guard c.effects.first?.type == "auction", c.effects.first?.amount == 0 else { return nil }
        return state.cash < p.cost ? LS("集团现金不够 {0}", Money.format(p.cost)) : nil
    }

    mutating func resolveAuction(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("nationauction:") else { return false }
        state.pending = nil
        let buy = choice.flatMap { $0 < p.choices.count ? p.choices[$0] : nil }.map { $0.effects.first?.amount == 0 && auctionChoiceBlock(p, $0) == nil } ?? false
        let parts = p.eventID.split(separator: ":").map(String.init)
        guard buy, parts.count >= 3 else {
            news(LS("拍卖结束，资产被 AI 商会买走了"), .info)
            return true
        }
        state.cash -= p.cost
        let day = state.dayInt
        var income = 0.0
        var name = ""
        if parts[1] == "mine", parts.count >= 4, let pd = parkDef(parts[2]) {
            income = pd.income * Double(Int(parts[3]) ?? 1) * 0.5
            name = LD(pd.name)
        } else if parts[1] == "ai" {
            income = (p.cost / 120 * 100).rounded() / 100
            name = parts.count > 3 ? parts[3...].joined(separator: ":") : LS("港口经营权")
        }
        withWorldX { w in
            var h = w.holdings ?? []
            h.append(NationHolding(id: (h.map(\.id).max() ?? 0) + 1, name: name, income: income, day: day))
            w.holdings = h
        }
        bumpStats { $0.bought += 1 }
        news(LS("你在拍卖会上买下了{0}，每天给集团带来 {1}", name, Money.format(income)), .good)
        return true
    }

    /// 拍来的海外资产，每天的收入
    var holdingsIncome: Double { (nationWorld.holdings ?? []).reduce(0) { $0 + $1.income } }

    // MARK: 居民投票（代替原来的政变）

    mutating func offerVote() {
        guard let n = myNation, let d = econDef, !state.blocked else { return }
        let day = state.dayInt
        guard day - (myEcon?.lastVoteDay ?? -999) >= d.voteCooldown else { return }
        withEcon { $0.lastVoteDay = day }
        let reform = d.reformCost
        let win = min(0.8, max(0.2, n.support / 25))
        state.pending = PendingEvent(eventID: "nationvote:\(day)", title: LS("{0}的居民要求投票", n.name),
                                     text: LS("民心只剩 {0}。居民联名要求投票决定要不要解散{1}。解散就是破产清算，不会有任何伤亡。", Int(n.support), n.name),
                                     concept: nil,
                                     choices: [ChoiceDef(label: LS("承诺改革"), effects: [EffectDef(type: "nationvote", value: 0)], hint: LS("国库花 {0}，民心涨 15，公共服务预算加一截", Money.format(reform)), symbol: "hand.raised.fill"),
                                               ChoiceDef(label: LS("举行投票"), effects: [EffectDef(type: "nationvote", value: 1)], hint: LS("大约 {0}% 能留下来，输了就清算", Int(win * 100)), symbol: "checkmark.seal.fill"),
                                               ChoiceDef(label: LS("和平解散"), effects: [EffectDef(type: "nationvote", value: 2)], hint: LS("马上清算，以后可以再建"), symbol: "flag.slash.fill")],
                                     country: n.host, region: nil, cost: reform, symbol: "person.3.sequence.fill")
    }

    func voteChoiceBlock(_ c: ChoiceDef) -> String? {
        guard c.effects.first?.type == "nationvote", c.effects.first?.amount == 0, let n = myNation, let d = econDef else { return nil }
        return n.treasury < d.reformCost ? LS("国库要 {0}", Money.format(d.reformCost)) : nil
    }

    mutating func resolveVote(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("nationvote:") else { return false }
        state.pending = nil
        guard let n = myNation, let d = econDef else { return true }
        var action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 1) : nil } ?? 1
        if let c = choice, c < p.choices.count, voteChoiceBlock(p.choices[c]) != nil { action = 1 }
        switch action {
        case 0:
            withNationX { $0.treasury -= d.reformCost; $0.support = min(100, $0.support + 15) }
            nudgeBudget("services", by: 0.08)
            news(LS("{0}承诺改革，居民暂时满意了", n.name), .info)
        case 2:
            liquidateNation(LS("{0}的居民投票决定解散", n.name))
        default:
            let win = min(0.8, max(0.2, n.support / 25))
            if state.rng.chance(win) {
                withNationX { $0.support = min(100, $0.support + 10); $0.legitimacy = min(100, $0.legitimacy + 5) }
                news(LS("投票结果：{0}留了下来", n.name), .good)
            } else {
                liquidateNation(LS("投票结果：{0}的居民选择解散", n.name))
            }
        }
        return true
    }

    // MARK: 季度财报

    private mutating func quarterlyReport() {
        guard let n = myNation, let e = myEcon else { return }
        let day = state.dayInt
        withEcon { $0.lastQuarterDay = day }
        let months = e.history.suffix(3)
        let inc = months.map(\.income).reduce(0, +), out = months.map { $0.spend + $0.interest }.reduce(0, +)
        let summary = LS("这一季收入 {0}，支出 {1}，负债 {2}，评级 {3}，居民 {4} 千人，民心 {5}。", Money.format(inc.rounded()), Money.format(out.rounded()),
                         Money.format(nationDebt.rounded()), ratingName(e.rating), Int(e.population), Int(n.support))
        let kinds = ["hq", "extradite", "strike", "rating", "fund"]
        let k = kinds[state.rng.int(kinds.count)]
        var title = "", text = ""
        var choices: [ChoiceDef] = []
        func c(_ l: String, _ v: Double, _ h: String, _ s: String) -> ChoiceDef { ChoiceDef(label: l, effects: [EffectDef(type: "nationreport", value: v)], hint: h, symbol: s) }
        switch k {
        case "hq":
            title = LS("一家大公司想把总部搬来")
            text = LS("一家跨国公司（虚构）想把总部搬到{0}，条件是一年免税。", n.name)
            choices = [c(LS("答应"), 0, LS("注册公司多 8 家，一年里公司注册费少两成"), "building.2.fill"), c(LS("不答应"), 1, LS("什么都不变"), "xmark")]
        case "extradite":
            title = LS("邻国要求引渡")
            text = LS("一个邻国要求{0}交出一名注册在这里的商人，说他偷逃了税。", n.name)
            choices = [c(LS("交人"), 0, LS("正统性涨 5，注册公司少 5 家，所在国警觉降 10"), "person.fill.checkmark"),
                       c(LS("拒绝"), 1, LS("筹码涨 5，所在国警觉涨 10"), "hand.raised.fill")]
        case "strike":
            title = LS("港口工会要求加薪")
            text = LS("{0}的港口工会要求加薪，不然停工十天。", n.name)
            choices = [c(LS("加薪"), 0, LS("国库花 15，民心涨 4"), "banknote.fill"), c(LS("不加"), 1, LS("十天里关税收入减半，民心掉 4"), "xmark")]
        case "rating":
            title = LS("评级机构准备调整评级")
            text = LS("一家评级机构（虚构）要重新给{0}打分。", n.name)
            choices = [c(LS("公开全部财务"), 0, LS("账好看就升一级，赤字就降一级"), "doc.text.magnifyingglass"),
                       c(LS("花钱沟通"), 1, LS("国库花 20，三个月里评级加分，正统性掉 3"), "bubble.left.and.bubble.right.fill"),
                       c(LS("不理它"), 2, LS("三个月里评级扣分"), "xmark")]
        default:
            title = LS("主权基金邀请投资")
            text = LS("一个外国主权基金（虚构）邀请{0}一起投资一个港口项目。", n.name)
            choices = [c(LS("投 40"), 0, LS("国库花 40，一年里每天多 0.25"), "chart.line.uptrend.xyaxis"), c(LS("不投"), 1, LS("什么都不变"), "xmark")]
        }
        state.pending = PendingEvent(eventID: "nationreport:\(k)", title: LS("季度财报 · {0}", title),
                                     text: summary + "\n\n" + text, concept: nil, choices: choices, country: n.host, region: nil, cost: 0, symbol: "doc.text.fill")
    }

    func reportChoiceBlock(_ p: PendingEvent, _ c: ChoiceDef) -> String? {
        guard c.effects.first?.type == "nationreport", let n = myNation else { return nil }
        let v = c.effects.first?.amount ?? 0
        let k = p.eventID.split(separator: ":").last.map(String.init) ?? ""
        if v == 0 && k == "strike" && n.treasury < 15 { return LS("国库要 {0}", Money.format(15)) }
        if v == 0 && k == "fund" && n.treasury < 40 { return LS("国库要 {0}", Money.format(40)) }
        if v == 1 && k == "rating" && n.treasury < 20 { return LS("国库要 {0}", Money.format(20)) }
        return nil
    }

    mutating func resolveReport(_ p: PendingEvent, choice: Int?) -> Bool {
        guard p.eventID.hasPrefix("nationreport:") else { return false }
        state.pending = nil
        guard let n = myNation else { return true }
        let k = p.eventID.split(separator: ":").last.map(String.init) ?? ""
        var v = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 1) : nil } ?? 1
        if let c = choice, c < p.choices.count, reportChoiceBlock(p, p.choices[c]) != nil { v = k == "rating" ? 2 : 1 }
        let day = state.dayInt
        switch (k, v) {
        case ("hq", 0):
            withEcon { $0.firms += 8; $0.mods.append(NationMod(key: "firms", value: -0.2, until: day + 360)) }
            news(LS("一家大公司把总部搬到了{0}", n.name), .good)
        case ("extradite", 0):
            withNationX { $0.legitimacy = min(100, $0.legitimacy + 5) }
            withEcon { $0.firms = max(0, $0.firms - 5) }
            if let i = idx(n.host) { state.countries[i].alert = max(0, state.countries[i].alert - 10) }
        case ("extradite", _):
            withNationX { $0.leverage = min(100, $0.leverage + 5) }
            if let i = idx(n.host) { state.countries[i].alert = min(100, state.countries[i].alert + 10) }
        case ("strike", 0):
            withNationX { $0.treasury -= 15; $0.support = min(100, $0.support + 4) }
        case ("strike", _):
            withNationX { $0.support = max(0, $0.support - 4) }
            withEcon { $0.mods.append(NationMod(key: "port", value: -0.5, until: day + 10)) }
            news(LS("{0}的港口停工十天", n.name), .warn)
        case ("rating", 0):
            let deficit = (myEcon?.history.suffix(3) ?? []).contains { $0.income < $0.spend + $0.interest }
            withEcon { $0.rating = max(0, min(9, $0.rating + (deficit ? -1 : 1))) }
            news(deficit ? LS("账上有赤字，{0}的评级被下调", n.name) : LS("账很干净，{0}的评级被上调", n.name), deficit ? .warn : .good)
        case ("rating", 1):
            withNationX { $0.treasury -= 20; $0.legitimacy = max(0, $0.legitimacy - 3) }
            withEcon { $0.mods.append(NationMod(key: "rating", value: 8, until: day + 90)) }
        case ("rating", _):
            withEcon { $0.mods.append(NationMod(key: "rating", value: -8, until: day + 90)) }
        case ("fund", 0):
            withNationX { $0.treasury -= 40 }
            withEcon { $0.mods.append(NationMod(key: "flat", value: 0.25, until: day + 360)) }
            news(LS("{0}投了港口项目，一年里每天多一笔收入", n.name), .info)
        default: break
        }
        return true
    }

    // MARK: AI 国家的账

    func rivalStyle(_ personality: String) -> String {
        switch personality {
        case "aggressive": return "gamble"
        case "expansion": return "expand"
        default: return "steady"
        }
    }

    /// 每 10 天算一次 AI 国家的账；钱不够会违约、清算
    mutating func rivalEconRound() {
        guard let d = econDef else { return }
        let day = state.dayInt
        for rn in rivalNations {
            var ec = rn.econ ?? RivalEcon(style: rivalStyle(rival(rn.id)?.personality ?? ""), treasury: 40, debt: 0, rating: 6,
                                          tariff: d.aiTariff[rivalStyle(rival(rn.id)?.personality ?? "")] ?? 0.06)
            let income = (1.0 + 0.3 * rn.power) * 10
            let spendMult: Double
            switch ec.style {
            case "expand": spendMult = 1.14
            case "gamble": spendMult = 0.9 + state.rng.double() * 0.45
            default: spendMult = 0.85
            }
            let interest = ec.debt * (d.rates[min(9, max(1, ec.rating))]) / 36.5
            ec.treasury += income - income * spendMult - interest
            // 偶尔出事：港口停工、项目烂尾、汇率大跌
            if state.rng.chance(ec.style == "steady" ? 0.02 : 0.05) { ec.treasury -= income * (2 + state.rng.double() * 3) }
            // 借钱
            let cap = income * 10 * d.debtCap[min(d.debtCap.count - 1, max(0, ec.rating))]
            let wantBorrow = (ec.style == "expand" && ec.treasury < 30) || (ec.style == "gamble" && ec.treasury < 10) || ec.treasury < 0
            if wantBorrow && ec.distressUntil == nil && ec.rating >= 2 && ec.debt + 50 <= cap {
                ec.debt += 50
                ec.treasury += 50
            }
            // 还一点
            if ec.style == "steady" && ec.treasury > 80 && ec.debt > 0 { let pay = min(ec.debt, 40); ec.debt -= pay; ec.treasury -= pay }
            // 评级
            let ratio = ec.debt / max(1, income * 36.5)
            var s = 70 - 30 * min(2, ratio) + (ec.treasury < 0 ? -15 : 5)
            if ec.distressUntil != nil { s = 0 }
            ec.rating = [5.0, 15, 25, 35, 45, 55, 65, 75, 85].filter { s >= $0 }.count
            // 违约和清算
            if let until = ec.distressUntil {
                if ec.treasury >= 0 {
                    ec.distressUntil = nil
                    news(LS("{0}还上了钱，重组结束", rn.name), .info)
                } else if day >= until {
                    // 母公司兜一半；兜不住就清算
                    if let r = rival(rn.id), r.cash > -ec.treasury * 2, state.rng.chance(0.5) {
                        let need = -ec.treasury
                        rivalUpdate(rn.id) { $0.cash -= need }
                        ec.treasury = 10
                        ec.distressUntil = nil
                        news(LS("{0}拿钱救了{1}", rn.group, rn.name), .info)
                    } else {
                        liquidateRivalNation(rn, ec)
                        continue
                    }
                }
            } else if ec.treasury < 0 && (ec.rating < 2 || ec.debt + 50 > cap) {
                ec.distressUntil = day + d.distressDays
                bumpStats { $0.aiDefaults += 1 }
                news(LS("{0}宣布暂停偿还国债，进入 {1} 天重组期", rn.name, d.distressDays), .warn)
            }
            let id = rn.id
            withWorldX { w in if let i = w.rivals.firstIndex(where: { $0.id == id }) { w.rivals[i].econ = ec } }
        }
    }

    private mutating func liquidateRivalNation(_ rn: RivalNation, _ ec: RivalEcon) {
        withWorldX { $0.rivals.removeAll { $0.id == rn.id }; $0.fallen.append(rn.name) }
        bumpStats { $0.aiLiquidations += 1 }
        rivalUpdate(rn.id) { $0.cash = max(0, $0.cash - 40); $0.lastMove = LS("国家被清算了") }
        news(LS("清算管理人接管了{0}，资产公开拍卖", rn.name), .good)
        guard !state.blocked else { return }
        let price = (20 + rn.power * 8).rounded()
        let label = LS("{0}港口经营权", rn.capitalName)
        state.pending = PendingEvent(eventID: "nationauction:ai:\(rn.id):\(label)", title: LS("{0}的清算拍卖", rn.name),
                                     text: LS("{0}破产了，清算管理人正在拍卖它的资产。{1}起拍价 {2}，买下后归集团所有，每天大约带来 {3}。", rn.name, label, Money.format(price), Money.format((price / 120 * 100).rounded() / 100)),
                                     concept: nil,
                                     choices: [ChoiceDef(label: LS("买下"), effects: [EffectDef(type: "auction", value: 0)], hint: LS("花 {0}", Money.format(price)), symbol: "hammer.fill"),
                                               ChoiceDef(label: LS("不参与"), effects: [EffectDef(type: "auction", value: 1)], hint: LS("让别人买走"), symbol: "xmark")],
                                     country: rn.host, region: nil, cost: price, symbol: "hammer.fill")
    }

    // MARK: AI 代管

    mutating func autoManageEcon() {
        guard let e = myEcon, let n = myNation, let d = econDef else { return }
        // 产业园：先港区，再物流园，国库够厚才建
        for p in d.parks where canBuildPark(p.id) == nil {
            let lv = (e.parks.first { $0.kind == p.id }?.level ?? 0) + 1
            if n.treasury > parkCost(p.id, level: lv) * 2 { buildPark(p.id); break }
        }
        // 国库薄，评级还行就借一点
        if n.treasury < budgetSpend * 20, e.rating >= 6, let a = bondAmounts.first, canIssueBond(a) == nil { issueBond(a, days: bondTerms.last ?? 720) }
        // 国库厚就提前还债
        if n.treasury > 200, let b = e.bonds.min(by: { $0.due < $1.due }), canRepay(b.id) == nil { repayBond(b.id) }
        // 入不敷出：先解约最贵的安保合同
        if nationGross < budgetSpend + nationUpkeep + nationInterest, totalUnits > 1,
           let u = (nationDef?.units ?? []).filter({ unitCount($0.id) > 0 }).max(by: { $0.upkeep < $1.upkeep }) {
            disband(u.id)
        }
        // 民心低就多投公共服务
        if n.support < 40, (e.shares["services"] ?? 0) < 0.3 { nudgeBudget("services", by: 0.05) }
        if n.support > 65, (e.shares["services"] ?? 0) > 0.2 { nudgeBudget("services", by: -0.03) }
        // 预算档位跟着国库走
        let want = n.treasury < 20 ? 0 : (n.treasury > 150 ? 2 : 1)
        if want != e.level { setBudgetLevel(want) }
    }

    /// AI 代管时遇到国家的事件，按稳妥的方式选
    func autoNationChoice(_ p: PendingEvent) -> Int? {
        if p.eventID.hasPrefix("nationdebt:") {
            // 集团付得起就注资，不然卖资产，再不然谈判
            for want in [3, 1, 4, 0] {
                if let i = p.choices.firstIndex(where: { Int($0.effects.first?.amount ?? -1) == want && distressChoiceBlock($0) == nil }) { return i }
            }
        }
        if p.eventID.hasPrefix("nationvote:") {
            if let i = p.choices.firstIndex(where: { $0.effects.first?.amount == 0 && voteChoiceBlock($0) == nil }) { return i }
            return p.choices.firstIndex { $0.effects.first?.amount == 1 }
        }
        if p.eventID.hasPrefix("nationauction:") {
            let ok = state.cash > p.cost * 3
            return p.choices.firstIndex { $0.effects.first?.amount == (ok ? 0 : 1) }
        }
        return autoPlanetChoice(p)
    }
}
