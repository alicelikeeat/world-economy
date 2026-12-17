import Foundation

// MARK: - 股市
// 最大的十几个经济体各有一个国家指数，走势跟着真实 GDP 增速和收入水平；
// 对手集团也上市。走私会冲击当地产业，严查会让指数下跌，举报对手会让它的股价暴跌。
// 可以买、卖、做空，也可以借股市洗钱。

struct Stock: Codable, Hashable, Identifiable {
    var id: String            // 国家代码，或者对手集团的编号
    var name: String
    var price: Double
    var history: [Double]
    var drift: Double         // 每天的长期走势
    var vol: Double           // 每天的波动
    var rival: Bool = false
    var delisted = false
}

struct Position: Codable, Hashable, Identifiable {
    var id: String            // 股票编号
    var shares: Double        // 负数 = 做空
    var avgPrice: Double
}

struct MarketState: Codable, Hashable {
    var stocks: [Stock] = []
    var positions: [Position] = []
    var laundered: Double = 0
    var lastLaunderDay: Int = -999
}

extension GameEngine {

    var marketDef: MarketDef { cfg.business.market }
    var market: MarketState { state.market ?? MarketState() }

    func stock(_ id: String) -> Stock? { market.stocks.first { $0.id == id } }
    func position(_ id: String) -> Position? { market.positions.first { $0.id == id } }

    /// 持仓市值（做空是负数）
    var portfolioValue: Double {
        market.positions.reduce(0) { s, p in s + p.shares * (stock(p.id)?.price ?? 0) }
    }

    func positionProfit(_ p: Position) -> Double {
        guard let s = stock(p.id) else { return 0 }
        return p.shares * (s.price - p.avgPrice)
    }

    var tradeFee: Double { marketDef.fee * (hasIdleFinance ? 0.5 : 1) }

    // MARK: 开市

    mutating func setupMarket() {
        var m = MarketState()
        let top = world.countries.indices.sorted { state.econ[$0].gdp > state.econ[$1].gdp }.prefix(marketDef.listCount)
        for i in top {
            let c = world.countries[i]
            let e = state.econ[i]
            let rich = e.gdpPerCapita > 20000
            let g = e.growth ?? (rich ? 2.0 : 4.5)
            let drift = (g + 2.0) / 100 / 365        // 增速加上分红和通胀
            let vol = rich ? 0.009 : 0.014
            let p0 = (100 + Double(c.index % 7) * 15).rounded()
            m.stocks.append(Stock(id: c.id, name: LS("{0}指数", c.name), price: p0, history: [p0], drift: drift, vol: vol))
        }
        state.market = m
        for r in rivals { listRival(r) }
    }

    mutating func listRival(_ r: RivalGroup) {
        guard var m = state.market, !m.stocks.contains(where: { $0.id == r.id }) else { return }
        let p = max(5, (rivalValuation(r) / 10).rounded())
        m.stocks.append(Stock(id: r.id, name: r.name, price: p, history: [p], drift: 0.0002, vol: 0.02, rival: true))
        state.market = m
    }

    /// 某只股票突然涨跌（严查、举报、收购……）
    mutating func shockStock(_ id: String, _ pct: Double) {
        guard var m = state.market, let i = m.stocks.firstIndex(where: { $0.id == id }) else { return }
        m.stocks[i].price = max(0.5, m.stocks[i].price * (1 + pct))
        state.market = m
    }

    // MARK: 交易

    func canTrade(_ id: String, amount: Double) -> String? {
        guard let s = stock(id), !s.delisted else { return LS("这只股票已经退市") }
        if amount > 0 && state.cash < amount * (1 + tradeFee) { return LS("资金不够") }
        return nil
    }

    /// 买入 amount 百万美元
    @discardableResult
    mutating func buyStock(_ id: String, amount: Double) -> Bool {
        guard canTrade(id, amount: amount) == nil, amount > 0, var m = state.market, let s = stock(id) else { return false }
        let shares = amount / s.price
        state.cash -= amount * (1 + tradeFee)
        if let i = m.positions.firstIndex(where: { $0.id == id }) {
            var p = m.positions[i]
            if p.shares < 0 {
                // 先平空头
                let cover = min(-p.shares, shares)
                p.shares += cover
                let rest = shares - cover
                if rest > 0 { p.shares = rest; p.avgPrice = s.price }
            } else {
                p.avgPrice = (p.avgPrice * p.shares + s.price * shares) / (p.shares + shares)
                p.shares += shares
            }
            m.positions[i] = p
        } else {
            m.positions.append(Position(id: id, shares: shares, avgPrice: s.price))
        }
        m.positions.removeAll { abs($0.shares) < 1e-6 }
        state.market = m
        return true
    }

    /// 做空 amount 百万美元：借股票卖掉，钱进账，以后要买回来还
    func canShort(_ id: String, amount: Double) -> String? {
        guard let s = stock(id), !s.delisted else { return LS("这只股票已经退市") }
        if let p = position(id), p.shares > 0 { return LS("先把持有的卖掉才能做空") }
        let exposure = -(position(id)?.shares ?? 0) * s.price + amount
        if exposure > max(10, netWorth * 0.5) { return LS("空头太大了，券商不肯再借") }
        return nil
    }

    @discardableResult
    mutating func shortStock(_ id: String, amount: Double) -> Bool {
        guard canShort(id, amount: amount) == nil, amount > 0, var m = state.market, let s = stock(id) else { return false }
        let shares = amount / s.price
        state.cash += amount * (1 - tradeFee)
        if let i = m.positions.firstIndex(where: { $0.id == id }) {
            var p = m.positions[i]
            p.avgPrice = (p.avgPrice * -p.shares + s.price * shares) / (-p.shares + shares)
            p.shares -= shares
            m.positions[i] = p
        } else {
            m.positions.append(Position(id: id, shares: -shares, avgPrice: s.price))
        }
        state.market = m
        return true
    }

    /// 平仓：多头卖出，空头买回
    @discardableResult
    mutating func closePosition(_ id: String) -> Bool {
        guard var m = state.market, let i = m.positions.firstIndex(where: { $0.id == id }), let s = stock(id) else { return false }
        let p = m.positions[i]
        let value = p.shares * s.price
        if p.shares < 0 { state.ex.stats.shortProfit += max(0, positionProfit(p)) }
        if value >= 0 { state.cash += value * (1 - tradeFee) }
        else { state.cash += value * (1 + tradeFee) }
        m.positions.remove(at: i)
        state.market = m
        return true
    }

    // MARK: 洗钱

    var launderCooldownLeft: Int { max(0, market.lastLaunderDay + marketDef.launderCooldown - state.dayInt) }
    var launderFee: Double { hasIdleFinance ? marketDef.launderFinanceFee : marketDef.launderFee }

    func canLaunder(_ amount: Double) -> String? {
        if launderCooldownLeft > 0 { return LS("资金流动太频繁会被盯上，{0} 天后再来", launderCooldownLeft) }
        if state.cash < amount { return LS("资金不够") }
        if state.enforcement < 1 { return LS("现在没有执法压力，不用洗") }
        return nil
    }

    /// 借股市洗钱：损耗一部分，执法压力下降，总部税务压力也下降
    @discardableResult
    mutating func launder(_ amount: Double) -> Bool {
        guard canLaunder(amount) == nil, var m = state.market else { return false }
        state.cash -= amount * launderFee
        let cut = min(marketDef.launderMaxCut, amount * marketDef.launderCut)
        state.enforcement = max(0, state.enforcement - cut)
        if let hi = idx(state.hq), var o = state.countries[hi].oversight, o.count == Agency.allCases.count {
            o[Agency.tax.rawValue] = max(0, o[Agency.tax.rawValue] - 0.4)
            state.countries[hi].oversight = o
        }
        m.laundered += amount
        state.ex.stats.laundered += amount
        m.lastLaunderDay = state.dayInt
        state.market = m
        news(LS("一笔 {0} 的资金在股市里转了几圈，干净了", Money.format(amount)), .info)
        return true
    }

    // MARK: 每日

    mutating func marketDaily() {
        guard var m = state.market else { return }
        let gd = globalDemand
        for k in m.stocks.indices where !m.stocks[k].delisted {
            var s = m.stocks[k]
            var ret = s.drift + s.vol * gaussian()
            if s.rival {
                if let r = rivals.first(where: { $0.id == s.id }) {
                    // 对手股价跟着估值走
                    let fair = max(1, rivalValuation(r) / 10)
                    ret += 0.03 * log(fair / max(0.5, s.price))
                    if r.relation == .destroyed { s.delisted = true }
                }
            } else if let ci = idx(s.id) {
                let c = state.countries[ci]
                ret += (gd - 1) * 0.004 + (countryDemand(s.id) - 1) * 0.004
                ret -= marketDef.smugglingDrag * c.penetration * c.smuggleShare
                if c.alert >= 60 { ret -= 0.0008 }
                for e in state.effects where e.target == s.id || e.targets.contains(s.id) {
                    if e.kind == "tariffWar" { ret -= 0.0015 }
                }
            }
            s.price = max(0.5, s.price * exp(ret))
            s.history.append(s.price)
            if s.history.count > marketDef.historyDays { s.history.removeFirst(s.history.count - marketDef.historyDays) }
            m.stocks[k] = s
        }
        // 空头的借券费
        for p in m.positions where p.shares < 0 {
            if let s = m.stocks.first(where: { $0.id == p.id }) { state.cash -= -p.shares * s.price * marketDef.shortFeePerDay }
        }
        // 退市的股票：多头按最后价格结算，空头白赚
        for p in m.positions {
            guard let s = m.stocks.first(where: { $0.id == p.id }), s.delisted else { continue }
            if p.shares > 0 { state.cash += p.shares * s.price * 0.2 } else { state.cash += 0 }
            news(LS("{0}退市，你的仓位已经结算", s.name), p.shares < 0 ? .good : .bad)
        }
        m.positions.removeAll { p in m.stocks.first { $0.id == p.id }?.delisted ?? true }
        state.market = m
    }

    /// 某国严查（警觉升级、加入联合执法）时指数下跌
    mutating func crackdownShock(_ country: String) {
        guard stock(country) != nil else { return }
        shockStock(country, -marketDef.crackdownDrop * (0.6 + state.rng.double()))
    }

    mutating func gaussian() -> Double {
        let u1 = max(1e-9, state.rng.double()), u2 = state.rng.double()
        return sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }
}
