import Foundation

// MARK: - 1.17 太空篇支线：日冕族
// 日冕族是住在太阳磁场环里的等离子体生命（虚构，设定参考了等离子体里带电尘埃会自己排成螺旋的计算机模拟）。
// 水星的前哨满级以后能建近日轨道站，收到它们的信号。它们不要钱，要「秩序」：
// 你的航线、前哨和安全屋的布局、市场记录。换回来的是日辉晶，运回地球卖得很贵。
// 共鸣度高时，太阳风暴（它们迁徙引起的）会提前预警；太低时风暴可能毁掉一班货船。
// 支线不影响太空篇的输赢。

struct CoronaState: Codable, Hashable {
    /// 近日轨道站建在第几天（没建是 nil）
    var station: Int? = nil
    var resonance = 0.0
    var crystals = 0.0
    var exchanges = 0
    var lastExchangeDay = 0
    /// 上次交换时的航线数、布局数、市场记录的日子
    var lastRoutes = 0.0
    var lastLayout = 0.0
    var lastMarketDay = 0
    /// 下一场风暴、正在刮的风暴到哪天、这场风暴有没有预警过
    var nextStorm = 0
    var stormUntil = 0
    var warnedFor = 0
    var storms = 0
    /// 科研机构的事：helped（帮它抓）/ sabotaged（搅黄）/ ignored（不理）
    var research: String? = nil
    /// 帮科研机构抓过以后，日冕族再也不理你
    var silent = false
    var deep = false
}

extension GameEngine {

    var coronaDef: CoronaDef? { spaceDef?.corona }
    var corona: CoronaState? { space?.corona }
    var hasStation: Bool { corona?.station != nil }

    mutating func withCorona(_ f: (inout CoronaState) -> Void) {
        withSpace { s in
            var c = s.corona ?? CoronaState()
            f(&c)
            s.corona = c
        }
    }

    /// 风暴刮着的时候，轨道海关查得松
    var stormCustomsMult: Double {
        guard let d = coronaDef, let c = corona, state.dayInt < c.stormUntil else { return 1 }
        return d.stormCustoms
    }
    var stormActive: Bool { (corona?.stormUntil ?? 0) > state.dayInt }

    // MARK: 近日轨道站

    func canBuildStation() -> String? {
        guard let d = coronaDef, let c = spaceDef?.colony(d.stationColony) else { return LS("这局不是太空篇") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if hasStation { return LS("近日轨道站已经建好了") }
        if (outpost(d.stationColony)?.level ?? 0) < d.stationLevel { return LS("先把{0}的前哨升到 {1} 级", LD(c.name), d.stationLevel) }
        if state.cash < d.stationCost { return LS("钱不够，要 {0}", Money.format(d.stationCost)) }
        return nil
    }

    @discardableResult
    mutating func buildStation() -> Bool {
        guard canBuildStation() == nil, let d = coronaDef else { return false }
        state.cash -= d.stationCost
        let day = state.dayInt
        let routes = routesValue, layout = layoutValue
        let first = day + d.stormEvery / 2 + state.rng.int(max(1, d.stormJitter))
        withCorona { c in
            c.station = day
            c.lastExchangeDay = day
            c.lastMarketDay = day
            // 一开始只算一半，免得第一次交换太多
            c.lastRoutes = routes / 2
            c.lastLayout = layout / 2
            c.nextStorm = first
        }
        news(LS("近日轨道站建好了。站里的仪器收到一串很有规律的磁场信号，像是有什么东西在打招呼。"), .good)
        state.pending = PendingEvent(eventID: "corona:contact", title: LS("第一次对话"),
                                     text: LS("信号来自太阳表面上方的磁场环。站里的科学家说，那里好像住着一种由等离子体和磁场组成的生命，它们想看看你的「秩序」。"),
                                     concept: nil, choices: [], country: nil, region: nil, cost: 0, symbol: "sun.max.fill")
        return true
    }

    // MARK: 交换秩序数据

    /// 航线：地球上的航线，加上运到星城的批数
    var routesValue: Double { Double(state.routes.count) + Double(space?.landed ?? 0) / 4 }
    /// 布局：前哨等级加安全屋
    var layoutValue: Double { Double((space?.outposts ?? []).reduce(0) { $0 + $1.level } + state.safehouses.count) }

    enum OrderKind: String, CaseIterable, Identifiable {
        case routes, layout, market
        var id: String { rawValue }
        var title: String {
            switch self {
            case .routes: return LS("航线图")
            case .layout: return LS("前哨和安全屋的布局")
            case .market: return LS("市场价格记录")
            }
        }
        var symbol: String {
            switch self {
            case .routes: return "point.topleft.down.to.point.bottomright.curvepath"
            case .layout: return "square.grid.3x3.fill"
            case .market: return "chart.xyaxis.line"
            }
        }
    }

    /// 这份数据现在能换几块晶体
    func orderValue(_ k: OrderKind) -> Double {
        guard let d = coronaDef, let c = corona else { return 0 }
        switch k {
        case .routes: return max(0, routesValue - c.lastRoutes) * d.perRoute
        case .layout: return max(0, layoutValue - c.lastLayout) * d.perLevel
        case .market: return state.dayInt - c.lastMarketDay >= d.marketEvery ? d.marketCrystals : 0
        }
    }

    func canExchange(_ k: OrderKind) -> String? {
        guard let d = coronaDef, let c = corona, c.station != nil else { return LS("先建近日轨道站") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if c.silent { return LS("日冕族不再回应你") }
        if c.crystals >= d.maxStock { return LS("站里的日辉晶满了，先运回地球") }
        if orderValue(k) < 1 {
            if k == .market { return LS("市场记录 {0} 天后才有新的", max(0, d.marketEvery - (state.dayInt - c.lastMarketDay))) }
            return LS("这份数据给过了，等有了新的航线或前哨再来")
        }
        return nil
    }

    @discardableResult
    mutating func exchange(_ k: OrderKind) -> Bool {
        guard canExchange(k) == nil, let d = coronaDef, let c = corona else { return false }
        let got = min(d.maxStock - c.crystals, orderValue(k).rounded(.down))
        let day = state.dayInt
        let routes = routesValue, layout = layoutValue
        withCorona { c in
            c.crystals += got
            c.exchanges += 1
            c.lastExchangeDay = day
            c.resonance = min(100, c.resonance + got * d.resonancePerCrystal)
            switch k {
            case .routes: c.lastRoutes = routes
            case .layout: c.lastLayout = layout
            case .market: c.lastMarketDay = day
            }
        }
        news(LS("你把{0}发给了日冕族，换回 {1} 块日辉晶", k.title, Int(got)), .good)
        return true
    }

    // MARK: 运日辉晶回地球

    func crystalPods() -> Int { min(podCapacity, Int(corona?.crystals ?? 0)) }

    func canShipCrystals() -> String? {
        guard let d = coronaDef, let col = spaceDef?.colony(d.stationColony), let b = colonyBody(col) else { return LS("先建近日轨道站") }
        if !hasStation { return LS("先建近日轨道站") }
        if state.isSpectator { return LS("旁观模式里只能看") }
        if crystalPods() < 1 { return LS("站里还没有日辉晶") }
        if !windowOpen(b) { return LS("{0}的发射窗口还没开，还要 {1} 天", LD(b.name), daysToWindow(b)) }
        if flightsInAir >= flightSlots { return LS("发射场同时只能有 {0} 班在天上，先升级发射场", flightSlots) }
        if state.cash < fuelCost(b, pods: crystalPods(), slingshot: false, homebound: true) { return LS("钱不够付燃料") }
        return nil
    }

    @discardableResult
    mutating func shipCrystals() -> Bool {
        guard canShipCrystals() == nil, let d = coronaDef, let col = spaceDef?.colony(d.stationColony), let b = colonyBody(col),
              let r = spaceDef?.resource(d.crystal) else { return false }
        let pods = crystalPods()
        state.cash -= fuelCost(b, pods: pods, slingshot: false, homebound: true)
        withCorona { $0.crystals -= Double(pods) }
        let f = SpaceFlight(id: state.nextID, colony: col.id, outbound: false, good: r.id, pods: pods, value: r.price * Double(pods),
                            departDay: state.day, arriveDay: state.day + Double(b.travelDays), smuggle: false, escort: false, slingshot: false)
        state.nextID += 1
        withSpace { $0.flights.append(f) }
        news(LS("{0} 块日辉晶从近日轨道站起飞回地球", pods), .info)
        return true
    }

    // MARK: 每天

    mutating func coronaDaily() {
        guard let d = coronaDef, let c = corona, c.station != nil else { return }
        let day = state.dayInt

        // 太久不交换，共鸣度慢慢降
        if !c.silent && day - c.lastExchangeDay > d.idleDays {
            withCorona { $0.resonance = max(0, $0.resonance - d.idleDecay) }
        }

        // 太阳风暴的预警
        if c.resonance >= d.warnResonance && !c.silent && c.warnedFor != c.nextStorm && day >= c.nextStorm - d.warnDays && day < c.nextStorm {
            let at = c.nextStorm
            withCorona { $0.warnedFor = at }
            news(LS("日冕族提醒你：{0} 天后有一场太阳风暴，货船会晚到", at - day), .warn)
        }

        // 太阳风暴来了
        if day >= c.nextStorm {
            let warned = c.warnedFor == c.nextStorm
            let delay = Double(warned ? d.stormDelay / 2 : d.stormDelay)
            let next = day + d.stormEvery - d.stormJitter / 2 + state.rng.int(max(1, d.stormJitter))
            let lose = !warned && c.resonance < d.lossResonance && !(space?.flights.isEmpty ?? true)
            let lostIndex = lose ? state.rng.int(space?.flights.count ?? 1) : -1
            withSpace { s in
                if lostIndex >= 0 && lostIndex < s.flights.count { s.flights.remove(at: lostIndex) }
                for i in s.flights.indices { s.flights[i].arriveDay += delay }
            }
            withCorona { c in
                c.stormUntil = day + d.stormDays
                c.nextStorm = next
                c.storms += 1
            }
            if warned { news(LS("太阳风暴来了。你提前收到了预警，货船只晚到 {0} 天；轨道海关停摆几天。", Int(delay)), .info) }
            else { news(LS("太阳风暴扫过内太阳系：在天上的货船晚到 {0} 天，轨道海关停摆几天。", Int(delay)), .warn) }
            if lose { news(LS("风暴里有一班货船失联了"), .bad) }
        }

        // 科研机构想抓一只日冕族
        if c.research == nil && c.resonance >= d.researchResonance && !state.blocked {
            withCorona { $0.research = "pending" }
            let choices = [
                ChoiceDef(label: LS("帮它抓"), effects: [EffectDef(type: "corona", value: 0)],
                          hint: LS("拿 {0}，但日冕族从此不再理你", Money.format(d.researchCash)), symbol: "banknote.fill"),
                ChoiceDef(label: LS("暗中搅黄"), effects: [EffectDef(type: "corona", value: 1)],
                          hint: LS("六成成功，共鸣度大涨；失手会被执法盯上"), symbol: "eye.slash.fill"),
                ChoiceDef(label: LS("不插手"), effects: [EffectDef(type: "corona", value: 2)],
                          hint: LS("共鸣度降一点"), symbol: "hand.raised.fill"),
            ]
            state.pending = PendingEvent(eventID: "corona:research", title: LS("有人想抓一只日冕族"),
                                         text: LS("一家科研机构（虚构）找上你：它想借近日轨道站，把一只日冕族装进磁场笼带回地球研究，愿意出一大笔钱。"),
                                         concept: nil, choices: choices, country: nil, region: nil, cost: 0, symbol: "sun.max.trianglebadge.exclamationmark")
        }

        // 深层的声音
        if let c2 = corona, !c2.deep && !c2.silent && c2.resonance >= d.deepResonance && c2.exchanges >= d.deepExchanges {
            withCorona { c in
                c.deep = true
                c.crystals = min(d.maxStock, c.crystals + d.deepCrystals)
            }
            news(LS("太阳深处最古老的日冕族第一次说话了：一段很长、很慢的磁场信号。站里多了 {0} 块日辉晶。", Int(d.deepCrystals)), .good)
        }
    }

    /// 日冕族的事件卡
    mutating func resolveCorona(_ p: PendingEvent, choice: Int?) {
        state.pending = nil
        guard p.eventID == "corona:research", let d = coronaDef else { return }
        let action = choice.flatMap { $0 < p.choices.count ? Int(p.choices[$0].effects.first?.amount ?? 2) : nil } ?? 2
        switch action {
        case 0:
            state.cash += d.researchCash
            state.totalRevenue += d.researchCash
            withCorona { c in
                c.research = "helped"
                c.silent = true
                c.resonance = 0
            }
            news(LS("科研机构抓走了一只日冕族。你拿到了钱，近日轨道站再也收不到它们的信号。"), .warn)
        case 1:
            if state.rng.chance(0.6) {
                withCorona { c in
                    c.research = "sabotaged"
                    c.resonance = min(100, c.resonance + 30)
                }
                news(LS("你悄悄关掉了科研机构的磁场笼。日冕族好像知道是你，信号变得更亮了。"), .good)
            } else {
                withCorona { c in
                    c.research = "sabotaged"
                    c.resonance = min(100, c.resonance + 10)
                }
                state.enforcement = min(100, state.enforcement + 8 * difficulty.enforcementScale)
                news(LS("搅黄科研机构的事被查到了，执法机构盯上了你"), .bad)
            }
        default:
            withCorona { c in
                c.research = "ignored"
                c.resonance = max(0, c.resonance - 10)
            }
            news(LS("你没有插手。科研机构的磁场笼没能抓住任何东西，日冕族的信号暗了一点。"), .info)
        }
    }
}
