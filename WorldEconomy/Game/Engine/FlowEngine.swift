import Foundation

// MARK: - 1.11：货物流动
// 每一趟送货是一「批」货：从哪来、到哪个城市、卖掉多少、剩下多少进了库存。
// 同一个国家同一种货送得太多，市场会饱和，卖不掉的进库存，按天收仓储费，有的货会过期。
// 卖不掉的可以甩卖、转运到别的国家、拆解回收，违禁品可以销毁。
// 港口海关有排队：一下子到太多批，车船变慢，但检查员忙不过来，查得也松一点。

struct CargoBatch: Codable, Hashable, Identifiable {
    var id: Int
    var routeID: Int
    var good: String
    var origin: String
    var dest: String
    var city: String?
    var mode: TransportMode
    var smuggling: Bool
    var day: Int
    /// 这批货按全价能卖多少（百万美元）
    var value: Double
    /// 已经到手的钱
    var earned: Double = 0
    /// sold 全卖掉 / partial 一部分进了库存 / seized 被扣 / lost 被劫或毁 / 库存的去向：dumped moved scrapped destroyed expired
    var status: String
    /// 一路发生的事，按时间先后
    var trail: [String] = []
}

struct StockLot: Codable, Hashable, Identifiable {
    var id: Int
    var batch: Int
    var good: String
    var country: String
    var city: String?
    /// 剩下的货按全价值多少
    var value: Double
    var arrivedDay: Int
    var expiresDay: Int?
    var fees: Double = 0
    var smuggling: Bool
    /// 转运途中，到这天才能开卖
    var transitUntil: Int? = nil
}

struct FlowState: Codable, Hashable {
    var batches: [CargoBatch] = []
    var stock: [StockLot] = []
    /// 「国家|货物」的饱和度
    var glut: [String: Double] = [:]
    /// 每个国家港口海关在排队的批数
    var queue: [String: Double] = [:]
    /// 每条航线最近的流量（用来画线的粗细）
    var volume: [Int: Double] = [:]
    var nextID = 1
    var unsoldValue: Double = 0
    var feesPaid: Double = 0
    var recovered: Double = 0
    var expiredValue: Double = 0
}

extension GameEngine {

    var flowDef: FlowDef? { cfg.flow }
    var flow: FlowState { state.flow ?? FlowState() }

    // MARK: 查询

    func glut(_ country: String, _ good: String) -> Double { flow.glut[country + "|" + good] ?? 0 }

    /// 这个国家这种货的市场有多大：经济越大越能吃货；落脚的城市想要、在国内多开几个点，都能多卖
    func marketSize(_ country: String, _ good: String) -> Double {
        guard let f = flowDef, let i = idx(country) else { return 1 }
        let share = state.econ[i].gdp / max(1, world.totalGDP)
        var m = f.marketBase + f.marketGDP * sqrt(max(0, share))
        if cityDemandBonus(country, good) > 1 { m += f.marketCityDemand }
        m += f.marketPerOutlet * Double(max(0, myCities(in: country).count - 1))
        return m
    }

    /// 市场饱和到什么程度：0 = 很空，1 = 刚好到门槛，再往上就开始卖不掉
    func glutLevel(_ country: String, _ good: String) -> Double {
        guard let f = flowDef else { return 0 }
        return glut(country, good) / max(0.01, f.glutFree)
    }

    /// 下一批到货能当场卖掉几成
    func sellShare(_ country: String, _ good: String) -> Double {
        guard let f = flowDef else { return 1 }
        let g = glut(country, good)
        guard g > f.glutFree else { return 1 }
        return max(f.minSellShare, 1 - (g - f.glutFree) * f.glutSlope)
    }

    func queue(_ country: String) -> Double { flow.queue[country] ?? 0 }

    /// 海关堵到什么程度：超过容量的批数
    func queueOver(_ country: String) -> Double {
        guard let f = flowDef else { return 0 }
        return max(0, queue(country) - f.queueCapacity)
    }

    /// 堵的时候车船慢多少（1 = 不慢）
    func queueSpeed(_ country: String) -> Double {
        guard let f = flowDef else { return 1 }
        return 1 - min(f.queueSlowMax, queueOver(country) * f.queueSlow)
    }

    /// 堵的时候走私被查的概率乘多少（检查员忙不过来）
    func queueInspect(_ country: String) -> Double {
        guard let f = flowDef else { return 1 }
        return 1 - min(f.queueInspectCutMax, queueOver(country) * f.queueInspectCut)
    }

    /// 航线流量的档位：0 细线 … 3 最粗
    func flowTier(_ routeID: Int) -> Int {
        let v = flow.volume[routeID] ?? 0
        return v >= 6 ? 3 : v >= 3 ? 2 : v >= 1.2 ? 1 : 0
    }

    /// 地图要不要重画流量相关的东西：线的粗细档位、海关排队点
    var flowMapSig: String {
        guard let f = state.flow, let d = flowDef else { return "" }
        let tiers = state.routes.map { "\($0.id):\(flowTier($0.id))" }.joined(separator: ",")
        let q = f.queue.filter { $0.value >= 1 }.map { "\($0.key)\($0.value > d.queueCapacity ? "!" : "")" }.sorted().joined(separator: ",")
        return tiers + "|" + q
    }

    /// 1.20.1：地图用的流量签名。只看哪些国家的海关在排队、堵没堵；航线粗细只在「流畅」档才看流量档。
    /// 以前排队数一过 1 就把地图上的标记全拆了重建，是地图一直在忙的原因之一
    func mapFlowSig(rich: Bool) -> String {
        guard let f = state.flow, let d = flowDef else { return "" }
        let q = f.queue.filter { $0.value >= 1 }.map { "\($0.key)\($0.value > d.queueCapacity ? "!" : "")" }.sorted().joined(separator: ",")
        guard rich else { return q }
        return state.routes.map { "\($0.id):\(flowTier($0.id))" }.joined(separator: ",") + "|" + q
    }

    func hasOwnWarehouse(_ country: String) -> Bool {
        facilities.contains { $0.country == country && ($0.kind == "warehouse" || $0.kind == "dock" || $0.kind == "depot") }
    }

    func stockValue(in country: String? = nil) -> Double {
        flow.stock.filter { country == nil || $0.country == country }.reduce(0) { $0 + $1.value }
    }

    /// 每天的仓储费
    var dailyStorageFees: Double {
        guard let f = flowDef else { return 0 }
        return flow.stock.reduce(0) { $0 + $1.value * (hasOwnWarehouse($1.country) ? f.feeOwnWarehouse : f.feeRented) }
    }

    /// 货在这个国家落到哪座城市：先找对应的设施（海运码头、陆运车队站、货仓），再找你有建筑的城市，最后是最大的城市
    func arrivalCity(_ country: String, mode: TransportMode) -> String? {
        let fs = facilities(in: country)
        let prefer: [String] = mode == .sea ? ["dock", "warehouse"] : mode == .land ? ["depot", "warehouse"] : ["warehouse"]
        for k in prefer { if let f = fs.first(where: { $0.kind == k }) { return f.city } }
        if let c = myCities(in: country).first { return c }
        let cs = landingCities(country)
        if mode == .sea, let p = cs.first(where: { city($0.name, in: country)?.port == true }) { return p.name }
        if mode == .air, let p = cs.first(where: { city($0.name, in: country)?.airport == true }) { return p.name }
        return cs.first?.name
    }

    /// 国内分销线：从落地城市到你在这个国家其他有建筑的城市
    func distributionLines(_ country: String) -> [(from: GeoPoint, to: GeoPoint)] {
        let mine = myCities(in: country)
        guard mine.count >= 2, let hub = mine.first, let h = city(hub, in: country) else { return [] }
        return mine.dropFirst().compactMap { c in city(c, in: country).map { (h.point, $0.point) } }
    }

    /// 海关排队的地点：有排队的国家，在落地港口画一个点
    var customsPoints: [(country: String, city: String, point: GeoPoint, queue: Double, jammed: Bool)] {
        guard let f = flowDef else { return [] }
        return flow.queue.compactMap { (c, q) in
            guard q >= 1, let name = arrivalCity(c, mode: .sea), let p = city(name, in: c) else { return nil }
            return (c, name, p.point, q, q > f.queueCapacity)
        }.sorted { $0.queue > $1.queue }
    }

    // MARK: 送货时记账

    private mutating func withFlow(_ body: (inout FlowState) -> Void) {
        var f = state.flow ?? FlowState()
        body(&f)
        state.flow = f
    }

    /// 一批货进港：加排队
    mutating func flowArrive(_ country: String) {
        guard let f = flowDef else { return }
        withFlow { $0.queue[country, default: 0] += f.queuePerBatch }
    }

    /// 一批货没送到（被扣、被劫、毁于战火）
    mutating func flowLost(route r: RouteState, value: Double, status: String, note: String) {
        guard flowDef != nil else { return }
        let city = arrivalCity(r.dest, mode: r.mode)
        let day = state.dayInt
        withFlow { fl in
            let b = CargoBatch(id: fl.nextID, routeID: r.id, good: r.goodID, origin: r.origin, dest: r.dest, city: city,
                               mode: r.mode, smuggling: r.smuggling, day: day, value: value, status: status, trail: [note])
            fl.nextID += 1
            fl.batches.append(b)
        }
        trimBatches()
    }

    /// 一批货送到：按市场饱和度决定当场卖掉多少，剩下的进库存。返回当场到手的钱
    mutating func flowDeliver(route r: RouteState, revenue: Double) -> Double {
        guard let f = flowDef, revenue > 0 else { return revenue }
        let key = r.dest + "|" + r.goodID
        let share = sellShare(r.dest, r.goodID)
        let sold = revenue * share
        let unsold = revenue - sold
        let city = arrivalCity(r.dest, mode: r.mode)
        let market = marketSize(r.dest, r.goodID)
        let day = state.dayInt
        let shelf = f.shelfDays[r.goodID].map { Int(Double($0) * (hasOwnWarehouse(r.dest) ? f.warehouseShelfMult : 1)) }
        let where_ = city.map { "\(name(r.dest))\($0)" } ?? name(r.dest)
        let startNote = LS("{0}从{1}出发", r.mode.name, name(r.origin))
        withFlow { fl in
            fl.glut[key, default: 0] += f.glutPerBatch / max(0.2, market)
            fl.volume[r.id, default: 0] += 1
            var trail = [startNote, LS("到达{0}", where_)]
            if unsold > 0.0001 {
                trail.append(LS("当场卖掉 {0}%，{1} 的货进了库存", Int((share * 100).rounded()), Money.format(unsold)))
                // 同一个国家、同一种货、半个月内进的库存并成一批，免得库存列表太长
                if let j = fl.stock.lastIndex(where: { $0.country == r.dest && $0.good == r.goodID && $0.smuggling == r.smuggling && $0.transitUntil == nil && day - $0.arrivedDay <= 15 }) {
                    fl.stock[j].value += unsold
                    fl.stock[j].batch = fl.nextID
                } else {
                    fl.stock.append(StockLot(id: fl.nextID + 1, batch: fl.nextID, good: r.goodID, country: r.dest, city: city, value: unsold,
                                             arrivedDay: day, expiresDay: shelf.map { day + $0 }, smuggling: r.smuggling))
                }
                fl.unsoldValue += unsold
            } else {
                trail.append(LS("全部卖掉"))
            }
            fl.batches.append(CargoBatch(id: fl.nextID, routeID: r.id, good: r.goodID, origin: r.origin, dest: r.dest, city: city,
                                         mode: r.mode, smuggling: r.smuggling, day: day, value: revenue, earned: sold,
                                         status: unsold > 0.0001 ? "partial" : "sold", trail: trail))
            fl.nextID += 2
        }
        if unsold > 0.0001, share < 0.75, state.rng.chance(0.35), let g = cfg.good(r.goodID) {
            news(LS("{0}的{1}卖不动了，这批只卖掉 {2}%，剩下的进了库存", name(r.dest), g.name, Int((share * 100).rounded())), .warn)
        }
        trimBatches()
        return sold
    }

    private mutating func trimBatches() {
        let cap = flowDef?.batchLog ?? 120
        withFlow { fl in if fl.batches.count > cap { fl.batches.removeFirst(fl.batches.count - cap) } }
    }

    private mutating func noteBatch(_ id: Int, _ text: String, earned: Double = 0, status: String? = nil) {
        withFlow { fl in
            guard let i = fl.batches.firstIndex(where: { $0.id == id }) else { return }
            if !text.isEmpty { fl.batches[i].trail.append(text) }
            fl.batches[i].earned += earned
            if let s = status { fl.batches[i].status = s }
        }
    }

    // MARK: 每天

    mutating func flowDaily() {
        guard let f = flowDef, var fl = state.flow else { return }
        let day = state.dayInt
        // 饱和、排队、流量慢慢消退
        for (k, v) in fl.glut { let nv = v * (1 - f.glutDecay); fl.glut[k] = nv < 0.01 ? nil : nv }
        for (k, v) in fl.queue { let nv = v * (1 - f.queueDecay); fl.queue[k] = nv < 0.05 ? nil : nv }
        for (k, v) in fl.volume { let nv = v * (1 - f.volumeDecay); fl.volume[k] = nv < 0.05 ? nil : nv }
        state.flow = fl

        // 库存：收仓储费、慢慢卖、过期
        var keep: [StockLot] = []
        var income = 0.0, fees = 0.0
        var expiredNews: [String] = []
        for var lot in fl.stock {
            let own = hasOwnWarehouse(lot.country)
            let fee = lot.value * (own ? f.feeOwnWarehouse : f.feeRented)
            fees += fee
            lot.fees += fee
            if let e = lot.expiresDay, day >= e {
                state.flow?.expiredValue += lot.value
                noteBatch(lot.batch, LS("第 {0} 天：库存里剩下的 {1} 过期报废", day, Money.format(lot.value)), status: "expired")
                if let g = cfg.good(lot.good) { expiredNews.append(LS("{0}仓库里的一批{1}过期了，损失 {2}", name(lot.country), g.name, Money.format(lot.value))) }
                continue
            }
            if let t = lot.transitUntil {
                if day < t { keep.append(lot); continue }
                lot.transitUntil = nil
            }
            let g = glut(lot.country, lot.good)
            let room = max(0, 1 - g / max(0.01, f.glutFree))
            let sell = min(lot.value, lot.value * f.stockSellRate * (0.25 + room) * baseSellBoost(lot.country))
            if sell > 0 {
                lot.value -= sell
                income += sell
                let market = marketSize(lot.country, lot.good)
                state.flow?.glut[lot.country + "|" + lot.good, default: 0] += f.glutPerBatch * (sell / max(1, lot.value + sell)) * 0.3 / max(0.2, market)
                noteBatch(lot.batch, "", earned: sell)
            }
            if lot.value < 0.05 {
                income += lot.value
                noteBatch(lot.batch, LS("第 {0} 天：库存全部卖完", day), earned: lot.value, status: "sold")
                continue
            }
            if lot.good == "contraband", let i = idx(lot.country) {
                state.countries[i].alert = min(100, state.countries[i].alert + f.contrabandAlertPerDay)
            }
            keep.append(lot)
        }
        state.flow?.stock = keep
        state.cash += income - fees
        state.totalRevenue += income
        state.flow?.feesPaid += fees
        for t in expiredNews.prefix(2) { news(t, .bad) }
    }

    // MARK: 玩家处理库存

    func stockLot(_ id: Int) -> StockLot? { flow.stock.first { $0.id == id } }

    private mutating func removeLot(_ id: Int) -> StockLot? {
        guard let i = state.flow?.stock.firstIndex(where: { $0.id == id }) else { return nil }
        return state.flow?.stock.remove(at: i)
    }

    /// 折价甩卖：马上拿到一部分钱，当地市场更饱和
    @discardableResult
    mutating func dumpStock(_ id: Int) -> Result<String, ActionError> {
        guard let f = flowDef, let lot = stockLot(id), lot.transitUntil == nil else { return .failure(.message(LS("这批货现在不能处理"))) }
        _ = removeLot(id)
        let cash = lot.value * f.dumpShare
        state.cash += cash
        state.totalRevenue += cash
        state.flow?.recovered += cash
        let market = marketSize(lot.country, lot.good)
        state.flow?.glut[lot.country + "|" + lot.good, default: 0] += f.glutPerBatch * 0.4 / max(0.2, market)
        if lot.smuggling, let i = idx(lot.country) { state.countries[i].alert = min(100, state.countries[i].alert + 1.5) }
        noteBatch(lot.batch, LS("第 {0} 天：折价甩卖，拿回 {1}", state.dayInt, Money.format(cash)), earned: cash, status: "dumped")
        return .success(LS("甩卖掉了，拿回 {0}", Money.format(cash)))
    }

    /// 可以转运去的国家：你的生意进得去、这种货还没饱和的地方，越空越靠前
    func transferTargets(_ id: Int) -> [(country: String, room: Double, fee: Double)] {
        guard let f = flowDef, let lot = stockLot(id) else { return [] }
        let fee = lot.value * f.transferFee
        let cands = state.countries.indices.compactMap { i -> (String, Double, Double)? in
            let c = world.countries[i].id
            guard c != lot.country, state.countries[i].penetration > 0.05 || c == state.hq else { return nil }
            let room = max(0, 1 - glutLevel(c, lot.good))
            guard room > 0.2 else { return nil }
            return (c, room * sqrt(marketSize(c, lot.good)), fee)
        }
        return cands.sorted { $0.1 > $1.1 }.prefix(8).map { (country: $0.0, room: $0.1, fee: $0.2) }
    }

    /// 转运：付一笔运费，过几天在别的国家开卖
    @discardableResult
    mutating func transferStock(_ id: Int, to country: String) -> Result<String, ActionError> {
        guard let f = flowDef, var lot = stockLot(id), lot.transitUntil == nil else { return .failure(.message(LS("这批货现在不能处理"))) }
        let fee = lot.value * f.transferFee
        guard state.cash >= fee else { return .failure(.message(LS("钱不够付运费"))) }
        guard transferTargets(id).contains(where: { $0.country == country }) else { return .failure(.message(LS("那里卖不动这批货"))) }
        _ = removeLot(id)
        state.cash -= fee
        let from = lot.country
        lot.country = country
        lot.city = arrivalCity(country, mode: .land)
        lot.transitUntil = state.dayInt + 6
        state.flow?.stock.append(lot)
        state.flow?.feesPaid += fee
        noteBatch(lot.batch, LS("第 {0} 天：从{1}转运去{2}，运费 {3}", state.dayInt, name(from), name(country), Money.format(fee)), status: "moved")
        return .success(LS("已经转运去{0}，6 天后开卖", name(country)))
    }

    /// 拆解回收：只有电子类的货能拆，拿回一小部分，不惊动任何人
    @discardableResult
    mutating func scrapStock(_ id: Int) -> Result<String, ActionError> {
        guard let f = flowDef, let lot = stockLot(id), lot.transitUntil == nil else { return .failure(.message(LS("这批货现在不能处理"))) }
        guard f.scrappable.contains(lot.good) else { return .failure(.message(LS("这种货拆不了"))) }
        _ = removeLot(id)
        let cash = lot.value * f.scrapShare
        state.cash += cash
        state.flow?.recovered += cash
        noteBatch(lot.batch, LS("第 {0} 天：拆解回收，拿回 {1}", state.dayInt, Money.format(cash)), earned: cash, status: "scrapped")
        return .success(LS("拆解回收，拿回 {0}", Money.format(cash)))
    }

    /// 销毁：违禁品和走私货可以就地销毁，当地警觉和灯塔的暴露都会降一点
    @discardableResult
    mutating func destroyStock(_ id: Int) -> Result<String, ActionError> {
        guard let f = flowDef, let lot = stockLot(id), lot.transitUntil == nil else { return .failure(.message(LS("这批货现在不能处理"))) }
        guard lot.smuggling || lot.good == "contraband" else { return .failure(.message(LS("正规货不用销毁，可以甩卖"))) }
        _ = removeLot(id)
        if let i = idx(lot.country) { state.countries[i].alert = max(0, state.countries[i].alert - f.destroyAlert) }
        if lot.good == "contraband" { addExposure(-f.destroyExposure) }
        noteBatch(lot.batch, LS("第 {0} 天：就地销毁，没留下痕迹", state.dayInt), status: "destroyed")
        return .success(LS("销毁了，{0}的警觉降了一点", name(lot.country)))
    }

    /// 能对这批库存做什么
    func stockOptions(_ lot: StockLot) -> [String] {
        guard let f = flowDef else { return [] }
        var out = ["dump", "transfer"]
        if f.scrappable.contains(lot.good) { out.append("scrap") }
        if lot.smuggling || lot.good == "contraband" { out.append("destroy") }
        return out
    }

    /// AI 代管和旁观时处理库存：违禁品销毁，快过期的或放太久的甩卖
    mutating func autoHandleStock() {
        guard flowDef != nil else { return }
        let day = state.dayInt
        for lot in flow.stock where lot.transitUntil == nil {
            if lot.good == "contraband" { destroyStock(lot.id); continue }
            let near = lot.expiresDay.map { $0 - day <= 8 } ?? false
            if near || day - lot.arrivedDay > 30 {
                if let t = transferTargets(lot.id).first, t.room > 1.2, !near, state.cash > t.fee * 3 {
                    transferStock(lot.id, to: t.country)
                } else {
                    dumpStock(lot.id)
                }
            }
        }
    }
}
