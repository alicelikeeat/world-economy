import Foundation

// MARK: - 1.14 太空篇
// 赢过一局、而且建了国，主界面就会出现「太空篇」。新开一局：你的发射场在总部所在的国家，
// 把地球货送上月球、金星、火星和小行星带的星城，在星城建前哨，把太空资源运回地球卖。
// 火星、金星、小行星带要等发射窗口；可以走引力弹弓，省燃料但慢。
// 每座星城都有殖民管理局（收税）、轨道海关（查走私）和太空巡逻舰。走私不交税，但可能被拦下。

struct SpaceFlight: Codable, Hashable, Identifiable {
    var id: Int
    var colony: String
    /// true：地球 → 星城（地球货）；false：星城 → 地球（太空资源）
    var outbound: Bool
    /// 地球货的 id，或者太空资源的 id
    var good: String
    var pods: Int
    /// 货值（卖价的基数）
    var value: Double
    var departDay: Double
    var arriveDay: Double
    var smuggle: Bool
    var escort: Bool
    var slingshot: Bool
    /// 1.16：星城之间直达的航线，从哪座星城的前哨出发（地球出发的航班没有）
    var from: String? = nil
}

struct Outpost: Codable, Hashable, Identifiable {
    var colony: String
    var level: Int
    var stock: Double
    var built: Int
    /// 被突袭后关闭到哪天
    var closedUntil: Int? = nil
    var id: String { colony }
}

struct AlienVisit: Codable, Hashable {
    var colony: String
    var until: Int
    var boon: String?
    var traded = false
}

struct SpaceState: Codable, Hashable {
    /// 发射场所在的国家
    var site: String
    var padLevel = 1
    var outposts: [Outpost] = []
    var flights: [SpaceFlight] = []
    /// 被轨道海关拦下、等你决定的货船
    var held: SpaceFlight? = nil
    /// 每座星城的轨道海关热度 0…100
    var heat: [String: Double] = [:]
    var fuelPrice = 1.0
    /// 太空营收（交完税以后从太空拿回来的钱）
    var revenue = 0.0
    var landed = 0
    var seized = 0
    /// 每座星城成功送到过几批地球货
    var delivered: [String: Int]? = nil
    var boons: [String] = []
    var alien: AlienVisit? = nil
    var nextAlienDay = 60
    /// 上一局带过来的声望
    var prestige = 0.0
    var log: [String] = []
    /// 1.16：星球上的国家（你的和 AI 商会的），AI 商会下一次考虑建国的日子
    var nations: [SpaceNation]? = nil
    var nextAIStateDay: Int? = nil
    /// 1.17：近日轨道站和日冕族
    var corona: CoronaState? = nil
    /// 1.19：清算过的星球要等到哪天才能再建国；拍来的太空港股份；星球国家的统计
    var stateCooldown: [String: Int]? = nil
    var holdings: [NationHolding]? = nil
    var planetStats: PlanetStats? = nil
}

/// 太空篇的解锁和上一局的声望（存在手机上，跟存档无关）
enum SpaceUnlock {
    static let key = "dc.space.unlocked"
    static let prestigeKey = "dc.space.prestige"

    static var unlocked: Bool { UserDefaults.standard.bool(forKey: key) }
    static var prestige: Double { UserDefaults.standard.double(forKey: prestigeKey) }

    /// 一局结束时调用：赢了而且建了国，就解锁太空篇，并记下声望
    static func record(won: Bool, nation: Bool, score: Int) {
        guard won && nation else { return }
        UserDefaults.standard.set(true, forKey: key)
        let p = min(GameConfig.shared.space?.prestigeMax ?? 200, Double(score) / 40)
        UserDefaults.standard.set(max(prestige, p.rounded()), forKey: prestigeKey)
    }
}

extension GameEngine {

    var spaceDef: SpaceDef? { cfg.space }
    var space: SpaceState? { state.space }
    var isSpaceGame: Bool { state.space != nil }

    mutating func withSpace(_ f: (inout SpaceState) -> Void) {
        guard var s = state.space else { return }
        f(&s)
        state.space = s
    }

    private mutating func spaceLog(_ text: String) {
        let line = LS("第 {0} 天：{1}", state.dayInt, text)
        withSpace {
            $0.log.insert(line, at: 0)
            if $0.log.count > 30 { $0.log.removeLast($0.log.count - 30) }
        }
    }

    // MARK: 开局

    mutating func setupSpace(prestige: Double) {
        guard let d = spaceDef else { return }
        var s = SpaceState(site: state.hq)
        s.prestige = min(d.prestigeMax, max(0, prestige))
        s.nextAlienDay = 45 + state.rng.int(30)
        state.space = s
        state.cash += d.startCash + s.prestige
        state.influence += d.startInfluence
        // 发射场的主人早就是个大贸易商：太空最想要的地球货都已经能卖
        let wanted = Set(d.colonies.flatMap { $0.demand.keys })
        for g in cfg.playableGoods where wanted.contains(g.id) { state.unlockedGoods.insert(g.id) }
        let site = d.launchSites[state.hq] ?? LS("发射场")
        news(LS("{0}点火成功。月球、金星、火星和小行星带的星城都在等地球货。", LD(site)), .good)
        if s.prestige > 0 { news(LS("上一局的声望折成 {0} 启动资金", Money.format(s.prestige)), .info) }
    }

    // MARK: 查询

    var launchSiteName: String { LD(spaceDef?.launchSites[space?.site ?? state.hq] ?? LS("发射场")) }
    var pad: LaunchPadDef? { spaceDef.map { $0.pad(space?.padLevel ?? 1) } }
    func hasBoon(_ kind: String) -> Double {
        guard let d = spaceDef, let s = space else { return 0 }
        return s.boons.compactMap { d.boon($0) }.filter { $0.kind == kind }.reduce(0) { $0 + $1.value }
    }
    var podCapacity: Int { (pad?.pods ?? 4) + Int(hasBoon("pods")) }
    var flightSlots: Int { pad?.flights ?? 2 }
    var flightsInAir: Int { (space?.flights.count ?? 0) + (space?.held == nil ? 0 : 1) }

    func colonyBody(_ c: ColonyDef) -> SpaceBodyDef? { spaceDef?.body(c.body) }
    func outpost(_ colony: String) -> Outpost? { space?.outposts.first { $0.colony == colony } }
    func heat(_ colony: String) -> Double { space?.heat[colony] ?? 0 }
    func deliveries(_ colony: String) -> Int { space?.delivered?[colony] ?? 0 }

    /// 发射窗口现在开着吗
    func windowOpen(_ b: SpaceBodyDef, day: Int? = nil) -> Bool {
        guard let every = b.windowEvery, let len = b.windowDays, every > 0 else { return true }
        let d = day ?? state.dayInt
        return (d + every - len / 2) % every < len
    }

    /// 离下次开窗还有几天（开着就是 0）
    func daysToWindow(_ b: SpaceBodyDef) -> Int {
        guard b.windowEvery != nil else { return 0 }
        for k in 0..<400 where windowOpen(b, day: state.dayInt + k) { return k }
        return 0
    }

    /// 这扇窗口还开几天
    func windowLeft(_ b: SpaceBodyDef) -> Int {
        guard b.windowEvery != nil, windowOpen(b) else { return 0 }
        var k = 0
        while k < 400 && windowOpen(b, day: state.dayInt + k) { k += 1 }
        return k
    }

    func travelDays(_ b: SpaceBodyDef, slingshot: Bool) -> Int {
        Int((Double(b.travelDays) * (slingshot ? 1.5 : 1)).rounded())
    }

    /// 一个货舱的地球货值多少
    func podValue(_ good: String) -> Double {
        (cfg.good(good)?.value ?? 1) * (spaceDef?.podValue ?? 4)
    }

    func fuelCost(_ b: SpaceBodyDef, pods: Int, slingshot: Bool, homebound: Bool = false) -> Double {
        let s = space
        let disc = (1 - (pad?.fuelDiscount ?? 0)) * (1 - hasBoon("fuel"))
        let price = s?.fuelPrice ?? 1
        // 从月球、火星这些小星球起飞，引力小，燃料便宜
        return b.fuelPerPod * Double(pods) * price * disc * (slingshot ? 0.55 : 1) * (homebound ? 0.6 : 1)
    }

    func escortCost(_ b: SpaceBodyDef, slingshot: Bool) -> Double {
        (spaceDef?.escortPerDay ?? 0.35) * Double(travelDays(b, slingshot: slingshot))
    }

    struct LaunchQuote: Hashable {
        var buy: Double
        var fuel: Double
        var escort: Double
        var sale: Double
        var tax: Double
        var days: Int
        var total: Double { buy + fuel + escort }
        /// 一路平安时到手多少
        var net: Double { sale - tax - total }
    }

    func quote(colony: String, good: String, pods: Int, smuggle: Bool, escort: Bool, slingshot: Bool) -> LaunchQuote? {
        guard let d = spaceDef, let c = d.colony(colony), let b = colonyBody(c) else { return nil }
        let value = podValue(good) * Double(pods)
        let sale = value * b.markup * (c.demand[good] ?? 1) * (smuggle ? 1.15 : 1)
        let tax = smuggle ? 0 : sale * effectiveTax(c)
        let sling = slingshot && b.slingshot == true
        return LaunchQuote(buy: value * d.buyShare, fuel: fuelCost(b, pods: pods, slingshot: sling),
                           escort: escort ? escortCost(b, slingshot: sling) : 0, sale: sale, tax: tax,
                           days: travelDays(b, slingshot: sling))
    }

    /// 有前哨的星城，殖民管理局的税少收两成
    func effectiveTax(_ c: ColonyDef) -> Double { c.tax * (outpost(c.id) == nil ? 1 : 0.8) * stateTaxMult(c.body) }

    /// 走私被拦下的概率
    func interceptChance(_ c: ColonyDef, escort: Bool) -> Double {
        guard let d = spaceDef else { return 0 }
        let h = heat(c.id)
        let p = d.interceptBase * c.customs * (0.6 + h / 100) * (escort ? 0.5 : 1) * (1 - (pad?.defense ?? 0)) * (1 - hasBoon("stealth")) * stateCustomsMult(c.body) * stormCustomsMult
        return min(0.9, max(0.02, p))
    }

    func canLaunch(colony: String, good: String, pods: Int, smuggle: Bool, escort: Bool, slingshot: Bool) -> String? {
        guard let d = spaceDef, let c = d.colony(colony), let b = colonyBody(c) else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if !windowOpen(b) { return LS("{0}的发射窗口还没开，还要 {1} 天", LD(b.name), daysToWindow(b)) }
        if flightsInAir >= flightSlots { return LS("发射场同时只能有 {0} 班在天上，先升级发射场", flightSlots) }
        if pods < 1 || pods > podCapacity { return LS("一班最多装 {0} 个货舱", podCapacity) }
        if !state.unlockedGoods.contains(good) { return LS("这种货还没解锁") }
        guard let q = quote(colony: colony, good: good, pods: pods, smuggle: smuggle, escort: escort, slingshot: slingshot) else { return LS("算不出价钱") }
        if state.cash < q.total { return LS("钱不够，这一班要 {0}", Money.format(q.total)) }
        return nil
    }

    // MARK: 操作

    @discardableResult
    mutating func launch(colony: String, good: String, pods: Int, smuggle: Bool, escort: Bool, slingshot: Bool) -> Bool {
        guard canLaunch(colony: colony, good: good, pods: pods, smuggle: smuggle, escort: escort, slingshot: slingshot) == nil,
              let d = spaceDef, let c = d.colony(colony), let b = colonyBody(c),
              let q = quote(colony: colony, good: good, pods: pods, smuggle: smuggle, escort: escort, slingshot: slingshot) else { return false }
        state.cash -= q.total
        let sling = slingshot && b.slingshot == true
        let f = SpaceFlight(id: state.nextID, colony: colony, outbound: true, good: good, pods: pods, value: podValue(good) * Double(pods),
                            departDay: state.day, arriveDay: state.day + Double(q.days), smuggle: smuggle, escort: escort, slingshot: sling)
        state.nextID += 1
        withSpace { $0.flights.append(f) }
        let gname = LD(cfg.good(good)?.name ?? good)
        news(LS("货船从{0}起飞，{1} 个货舱的{2}飞往{3}，{4} 天后到", launchSiteName, pods, gname, LD(c.name), q.days), .info)
        spaceLog(LS("发往{0}：{1} 舱{2}{3}", LD(c.name), pods, gname, smuggle ? LS("（走私）") : ""))
        return true
    }

    func outpostBuildCost(_ c: ColonyDef) -> Double { c.outpostCost }
    func outpostUpgradeCost(_ c: ColonyDef, _ o: Outpost) -> Double { c.outpostCost * (spaceDef?.upgradeMult ?? 0.9) * Double(o.level) }

    func canBuildOutpost(_ colony: String) -> String? {
        guard let c = spaceDef?.colony(colony) else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if outpost(colony) != nil { return LS("这里已经有前哨了") }
        let need = spaceDef?.outpostDeliveries ?? 0
        let done = deliveries(colony)
        if done < need { return LS("先往这里送 {0} 批货才能建前哨（已送 {1} 批）", need, done) }
        if state.cash < c.outpostCost { return LS("钱不够，要 {0}", Money.format(c.outpostCost)) }
        return nil
    }

    @discardableResult
    mutating func buildOutpost(_ colony: String) -> Bool {
        guard canBuildOutpost(colony) == nil, let c = spaceDef?.colony(colony) else { return false }
        state.cash -= c.outpostCost
        let o = Outpost(colony: colony, level: 1, stock: 0, built: state.dayInt)
        withSpace { $0.outposts.append(o) }
        news(LS("你在{0}建了前哨，{1}给你的税少收两成", LD(c.name), LD(c.authority)), .good)
        spaceLog(LS("在{0}建前哨", LD(c.name)))
        return true
    }

    func canUpgradeOutpost(_ colony: String) -> String? {
        guard let d = spaceDef, let c = d.colony(colony) else { return LS("这局不是太空篇") }
        guard let o = outpost(colony) else { return LS("这里还没有前哨") }
        if o.level >= d.maxOutpostLevel { return LS("已经满级") }
        if state.cash < outpostUpgradeCost(c, o) { return LS("钱不够，要 {0}", Money.format(outpostUpgradeCost(c, o))) }
        return nil
    }

    @discardableResult
    mutating func upgradeOutpost(_ colony: String) -> Bool {
        guard canUpgradeOutpost(colony) == nil, let c = spaceDef?.colony(colony), let o = outpost(colony) else { return false }
        state.cash -= outpostUpgradeCost(c, o)
        withSpace { s in
            if let i = s.outposts.firstIndex(where: { $0.colony == colony }) { s.outposts[i].level += 1 }
        }
        news(LS("{0}的前哨升到 {1} 级", LD(c.name), o.level + 1), .good)
        return true
    }

    /// 把前哨的存货运回地球
    func canShipHome(_ colony: String) -> String? {
        guard let c = spaceDef?.colony(colony), let b = colonyBody(c) else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        guard let o = outpost(colony) else { return LS("这里还没有前哨") }
        if o.stock < 1 { return LS("前哨还没攒够一舱货") }
        if !windowOpen(b) { return LS("{0}的发射窗口还没开，还要 {1} 天", LD(b.name), daysToWindow(b)) }
        if flightsInAir >= flightSlots { return LS("发射场同时只能有 {0} 班在天上，先升级发射场", flightSlots) }
        let pods = min(podCapacity, Int(o.stock))
        if state.cash < fuelCost(b, pods: pods, slingshot: false, homebound: true) { return LS("钱不够付燃料") }
        return nil
    }

    func homePods(_ colony: String) -> Int { min(podCapacity, Int(outpost(colony)?.stock ?? 0)) }

    @discardableResult
    mutating func shipHome(_ colony: String) -> Bool {
        guard canShipHome(colony) == nil, let d = spaceDef, let c = d.colony(colony), let b = colonyBody(c),
              let r = d.resource(c.resource) else { return false }
        let pods = homePods(colony)
        state.cash -= fuelCost(b, pods: pods, slingshot: false, homebound: true)
        withSpace { s in
            if let i = s.outposts.firstIndex(where: { $0.colony == colony }) { s.outposts[i].stock -= Double(pods) }
        }
        let f = SpaceFlight(id: state.nextID, colony: colony, outbound: false, good: r.id, pods: pods, value: r.price * Double(pods),
                            departDay: state.day, arriveDay: state.day + Double(b.travelDays), smuggle: false, escort: false, slingshot: false)
        state.nextID += 1
        withSpace { $0.flights.append(f) }
        news(LS("{0} 舱{1}从{2}起飞回地球", pods, LD(r.name), LD(c.name)), .info)
        return true
    }

    func canUpgradePad() -> String? {
        guard let d = spaceDef, let s = space else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if s.padLevel >= d.pads.count { return LS("已经满级") }
        let cost = d.pad(s.padLevel + 1).cost
        if state.cash < cost { return LS("钱不够，要 {0}", Money.format(cost)) }
        return nil
    }

    @discardableResult
    mutating func upgradePad() -> Bool {
        guard canUpgradePad() == nil, let d = spaceDef, let s = space else { return false }
        let next = d.pad(s.padLevel + 1)
        state.cash -= next.cost
        withSpace { $0.padLevel += 1 }
        news(LS("{0}升到 {1} 级：一班 {2} 舱，同时 {3} 班", launchSiteName, s.padLevel + 1, next.pods, next.flights), .good)
        return true
    }

    // MARK: 外星商船

    /// 外星商船收哪些前哨的货：和它停靠的星城在同一颗星球上的
    func alienStock() -> (pods: Double, value: Double) {
        guard let d = spaceDef, let a = space?.alien, let ac = d.colony(a.colony) else { return (0, 0) }
        var pods = 0.0, value = 0.0
        for o in space?.outposts ?? [] {
            guard let c = d.colony(o.colony), c.body == ac.body, let r = d.resource(c.resource) else { continue }
            pods += floor(o.stock)
            value += floor(o.stock) * r.price * d.alienBuyMult
        }
        return (pods, value)
    }

    mutating func sellToAlien() {
        guard let d = spaceDef, let a = space?.alien, !a.traded, let ac = d.colony(a.colony), !state.isSpectator else { return }
        let (pods, value) = alienStock()
        guard pods >= 1 else { return }
        withSpace { s in
            for i in s.outposts.indices {
                guard let c = d.colony(s.outposts[i].colony), c.body == ac.body else { continue }
                s.outposts[i].stock -= floor(s.outposts[i].stock)
            }
            s.alien?.traded = true
            s.revenue += value
        }
        state.cash += value
        state.totalRevenue += value
        news(LS("外星商船收走了 {0} 舱太空资源，付了 {1}", Int(pods), Money.format(value)), .good)
        spaceLog(LS("卖给外星商船：{0}", Money.format(value)))
    }

    func canBuyBoon() -> String? {
        guard let d = spaceDef, let a = space?.alien, let id = a.boon, let b = d.boon(id) else { return LS("商船没有带东西来") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if space?.boons.contains(id) == true { return LS("已经买过了") }
        if state.cash < b.cost { return LS("钱不够，要 {0}", Money.format(b.cost)) }
        return nil
    }

    mutating func buyBoon() {
        guard canBuyBoon() == nil, let d = spaceDef, let id = space?.alien?.boon, let b = d.boon(id) else { return }
        state.cash -= b.cost
        withSpace { $0.boons.append(id) }
        news(LS("从外星商船买到「{0}」：{1}", LD(b.name), LD(b.text)), .good)
        spaceLog(LS("买到「{0}」", LD(b.name)))
    }

    // MARK: 胜负

    var spaceWinColonies: Int { spaceDef?.winColonies[state.difficultyID] ?? 4 }
    var spaceWinLevel: Int { spaceDef?.winLevel?[state.difficultyID] ?? 1 }
    var spaceWinBodies: Int { spaceDef?.winBodies?[state.difficultyID] ?? 1 }
    var spaceRevenueTarget: Double { difficulty.targetNetWorth * (spaceDef?.winRevenueShare ?? 0.3) }
    /// 够级别、算进胜利的前哨
    var spaceGoalOutposts: [Outpost] { (space?.outposts ?? []).filter { $0.level >= spaceWinLevel } }
    /// 这些前哨分布在几颗星球上
    var spaceGoalBodies: Int {
        guard let d = spaceDef else { return 0 }
        return Set(spaceGoalOutposts.compactMap { d.colony($0.colony)?.body }).count
    }
    var spaceWon: Bool {
        guard let s = space else { return false }
        return spaceGoalOutposts.count >= spaceWinColonies && spaceGoalBodies >= spaceWinBodies && s.revenue >= spaceRevenueTarget
    }

    /// 前哨和存货也算身家
    var spaceAssets: Double {
        guard let d = spaceDef, let s = space else { return 0 }
        return s.outposts.reduce(0) { sum, o in
            guard let c = d.colony(o.colony) else { return sum }
            return sum + c.outpostCost * Double(o.level) * 0.5 + o.stock * (d.resource(c.resource)?.price ?? 0) * 0.5
        }
    }

    // MARK: 每天

    mutating func spaceDaily() {
        guard let d = spaceDef, state.space != nil else { return }
        let day = state.dayInt

        // 燃料价格慢慢晃
        let wobble = (state.rng.double() - 0.5) * 0.05
        withSpace { s in
            s.fuelPrice += wobble + (1 - s.fuelPrice) * 0.03
            s.fuelPrice = min(1.45, max(0.75, s.fuelPrice))
        }

        // 前哨产出和小收入
        let yield = 1 + hasBoon("yield")
        let stationF = stationFactors()
        var income = 0.0
        withSpace { s in
            for i in s.outposts.indices {
                if let u = s.outposts[i].closedUntil {
                    if day < u { continue }
                    s.outposts[i].closedUntil = nil
                }
                let lv = Double(s.outposts[i].level)
                let own = d.colony(s.outposts[i].colony).map { b in (s.nations ?? []).contains { $0.body == b.body && $0.owner == "me" } } ?? false
                let boost = own ? 1 + (d.states?.myOutput ?? 0) * (stationF[d.colony(s.outposts[i].colony)?.body ?? ""] ?? 1) : 1
                s.outposts[i].stock = min(d.stockPerLevel * lv, s.outposts[i].stock + d.outputPerLevel * lv * yield * boost)
                income += d.incomePerLevel * lv
            }
            s.revenue += income
        }
        state.cash += income
        state.totalRevenue += income

        // 轨道海关的热度慢慢降；太高就突袭前哨
        for c in d.colonies {
            var h = heat(c.id)
            guard h > 0 else { continue }
            h = max(0, h - d.heatDecay)
            if h >= d.raidHeat, let o = outpost(c.id), o.closedUntil == nil {
                h = 40
                withSpace { s in
                    if let i = s.outposts.firstIndex(where: { $0.colony == c.id }) {
                        s.outposts[i].stock = 0
                        s.outposts[i].level = max(1, s.outposts[i].level - 1)
                        s.outposts[i].closedUntil = day + 20
                    }
                }
                news(LS("{0}突袭了你在{1}的前哨：存货全被没收，前哨关停 20 天", LD(c.authority), LD(c.name)), .bad)
                spaceLog(LS("{0}的前哨被突袭", LD(c.name)))
            }
            withSpace { $0.heat[c.id] = h }
        }

        // 1.16：星球上的国家
        spaceStatesDaily()
        // 1.17：日冕族
        coronaDaily()

        // 到港的货船
        let now = state.day
        let arrived = (space?.flights ?? []).filter { $0.arriveDay <= now }
        if !arrived.isEmpty { withSpace { s in s.flights.removeAll { $0.arriveDay <= now } } }
        for f in arrived { land(f) }

        // 外星商船
        if let a = space?.alien, day > a.until {
            let next = day + Int(Double(d.alienEvery) * (0.7 + 0.6 * state.rng.double()))
            withSpace { s in
                s.alien = nil
                s.nextAlienDay = next
            }
            news(LS("外星商船离开了太阳系"), .info)
        } else if space?.alien == nil, day >= (space?.nextAlienDay ?? 9999) {
            let mine = space?.outposts.map(\.colony) ?? []
            let pool = mine.isEmpty ? d.colonies.map(\.id) : mine
            let colony = pool[state.rng.int(pool.count)]
            let owned = Set(space?.boons ?? [])
            let left = d.boons.filter { !owned.contains($0.id) }
            let boon = left.isEmpty ? nil : left[state.rng.int(left.count)].id
            withSpace { $0.alien = AlienVisit(colony: colony, until: day + d.alienStay, boon: boon) }
            news(LS("一艘外星商船停在了{0}附近，愿意高价收太空资源", LD(d.colony(colony)?.name ?? colony)), .good)
        }
    }

    /// 一班货船到了
    private mutating func land(_ f: SpaceFlight) {
        if f.from != nil { interLand(f); return }
        guard let d = spaceDef, let c = d.colony(f.colony), let b = colonyBody(c) else { return }
        if !f.outbound {
            // 太空资源回到地球
            let sale = f.value * 0.95
            state.cash += sale
            state.totalRevenue += sale
            withSpace { $0.revenue += sale; $0.landed += 1 }
            let rname = LD(d.resource(f.good)?.name ?? f.good)
            news(LS("{0} 舱{1}运回地球，卖了 {2}", f.pods, rname, Money.format(sale)), .good)
            spaceLog(LS("{0}运回地球：{1}", rname, Money.format(sale)))
            return
        }
        let sale = f.value * b.markup * (c.demand[f.good] ?? 1) * (f.smuggle ? 1.15 : 1)
        let gname = LD(cfg.good(f.good)?.name ?? f.good)
        if f.smuggle {
            if state.rng.chance(interceptChance(c, escort: f.escort)) {
                if !state.blocked && space?.held == nil {
                    holdFlight(f, c)
                } else {
                    // 手上已经有一张事件卡：这班直接被扣
                    withSpace { s in
                        s.seized += 1
                        s.heat[c.id] = min(100, (s.heat[c.id] ?? 0) + 10)
                    }
                    news(LS("{0}的轨道海关扣下了 {1} 舱{2}", LD(c.name), f.pods, gname), .bad)
                    spaceLog(LS("{0}：货船被扣", LD(c.name)))
                }
                return
            }
            state.cash += sale
            state.totalRevenue += sale
            withSpace { s in
                s.revenue += sale
                s.landed += 1
                s.delivered = (s.delivered ?? [:]).merging([c.id: 1], uniquingKeysWith: +)
                s.heat[c.id] = min(100, (s.heat[c.id] ?? 0) + c.customs * 14)
            }
            news(LS("{0} 舱{1}躲过{2}的轨道海关，在黑市卖了 {3}", f.pods, gname, LD(c.name), Money.format(sale)), .good)
            spaceLog(LS("{0}走私成功：{1}", LD(c.name), Money.format(sale)))
        } else {
            let tax = sale * effectiveTax(c)
            state.cash += sale - tax
            state.totalRevenue += sale - tax
            withSpace { s in
                s.revenue += sale - tax
                s.landed += 1
                s.delivered = (s.delivered ?? [:]).merging([c.id: 1], uniquingKeysWith: +)
                s.heat[c.id] = max(0, (s.heat[c.id] ?? 0) - 3)
            }
            // 1.19：送到你自己国家的星城，国库按补给合同抽一点
            planetSupplyLanded(body: c.body, sale: sale)
            news(LS("{0} 舱{1}在{2}卖了 {3}，{4}收税 {5}", f.pods, gname, LD(c.name), Money.format(sale), LD(c.authority), Money.format(tax)), .good)
            spaceLog(LS("{0}到港：{1}", LD(c.name), Money.format(sale - tax)))
        }
    }

    // MARK: 轨道海关拦船

    mutating func holdFlight(_ f: SpaceFlight, _ c: ColonyDef) {
        withSpace { $0.held = f }
        let gname = LD(cfg.good(f.good)?.name ?? f.good)
        let bribe = (f.value * 0.3).rounded()
        let runOdds = f.escort ? LS("有巡逻舰护航，六成能冲过去") : LS("没有护航，只有两成五的机会")
        let choices = [
            ChoiceDef(label: LS("塞钱给巡逻舰长"), effects: [EffectDef(type: "space", value: 0)],
                      hint: LS("花 {0}，七成能放行", Money.format(bribe)), symbol: "banknote.fill"),
            ChoiceDef(label: LS("报一场舱外事故"), effects: [EffectDef(type: "space", value: 1)],
                      hint: LS("货抛进太空，船和船员保住，热度不涨"), symbol: "sparkles"),
            ChoiceDef(label: LS("关掉应答器硬闯"), effects: [EffectDef(type: "space", value: 2)],
                      hint: runOdds, symbol: "bolt.fill"),
        ]
        state.pending = PendingEvent(eventID: "space:\(f.id)", title: LS("轨道海关拦下了货船"),
                                     text: LS("{0}的巡逻舰在{1}外拦下了你的货船，舱里是 {2} 个货舱的{3}。", LD(c.authority), LD(c.name), f.pods, gname),
                                     concept: nil, choices: choices, country: nil, region: nil, cost: bribe, symbol: "airplane.departure")
    }

    /// 轨道海关的事件卡由这里结算
    mutating func resolveSpaceIfNeeded(_ p: PendingEvent, choice: Int?) -> Bool {
        if p.eventID.hasPrefix("corona:") { resolveCorona(p, choice: choice); return true }
        guard p.eventID.hasPrefix("space:") else { return false }
        state.pending = nil
        guard let d = spaceDef, let f = space?.held, let c = d.colony(f.colony), let b = colonyBody(c) else {
            withSpace { $0.held = nil }
            return true
        }
        withSpace { $0.held = nil }
        let action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 1) : nil } ?? 1
        let sale = f.value * b.markup * (c.demand[f.good] ?? 1) * 1.15
        let gname = LD(cfg.good(f.good)?.name ?? f.good)

        func sold(_ extraHeat: Double, _ text: String) {
            state.cash += sale
            state.totalRevenue += sale
            withSpace { s in
                s.revenue += sale
                s.landed += 1
                s.delivered = (s.delivered ?? [:]).merging([c.id: 1], uniquingKeysWith: +)
                s.heat[c.id] = min(100, (s.heat[c.id] ?? 0) + extraHeat)
            }
            news(text, .good)
        }
        func seized(_ extraHeat: Double, _ text: String) {
            withSpace { s in
                s.seized += 1
                s.heat[c.id] = min(100, (s.heat[c.id] ?? 0) + extraHeat)
            }
            state.totalSeizures += 1
            news(text, .bad)
            spaceLog(LS("{0}被扣：{1} 舱{2}", LD(c.name), f.pods, gname))
        }

        switch action {
        case 0:
            state.cash -= p.cost
            if state.rng.chance(0.7) { sold(8, LS("巡逻舰长收了钱，货船进了{0}，卖了 {1}", LD(c.name), Money.format(sale))) }
            else { seized(22, LS("巡逻舰长收了钱还是扣了货，{0}的热度涨了", LD(c.name))) }
        case 2:
            let odds = f.escort ? 0.6 : 0.25
            if state.rng.chance(odds) { sold(18, LS("货船甩掉了巡逻舰，在{0}的黑市卖了 {1}", LD(c.name), Money.format(sale))) }
            else {
                seized(32, LS("没冲过去：货被扣，{0}把你的船列进了黑名单", LD(c.authority)))
                state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
            }
        default:
            withSpace { $0.seized += 1 }
            news(LS("你报了一场舱外事故：{0} 舱{1}抛进了太空，巡逻舰没抓到把柄", f.pods, gname), .warn)
            spaceLog(LS("{0}外报了舱外事故", LD(c.name)))
        }
        return true
    }
}
