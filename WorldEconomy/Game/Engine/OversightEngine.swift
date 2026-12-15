import Foundation

// MARK: - 各地监管：警察、海关、税务、情报
// 每个国家有四个部门，各自 0…5 级。生意做得越大、越招眼，这些部门就越认真。
// 它们不会一下子把你掐死，而是一点点抬高成本：查扣更多、利润更薄、扩散更慢、追捕更紧。

enum Agency: Int, CaseIterable, Codable, Identifiable {
    case police, customs, tax, intel
    var id: Int { rawValue }

    var name: String {
        switch self {
        case .police: return "警察"
        case .customs: return "海关"
        case .tax: return "税务"
        case .intel: return "情报"
        }
    }

    var symbol: String {
        switch self {
        case .police: return "shield.lefthalf.filled"
        case .customs: return "shippingbox.and.arrow.backward"
        case .tax: return "building.columns"
        case .intel: return "eye"
        }
    }

    /// 每一级具体带来什么
    func effectText(_ lv: Int) -> String {
        switch self {
        case .police: return "网络扩散 −\(lv * 10)%，包围圈收紧 +\(lv * 8)%，陆运过境更难"
        case .customs: return "走私查扣率 +\(lv * 14)%"
        case .tax: return "合规利润和被动收入 −\(lv * 5)%"
        case .intel: return "每天推高全球联合执法"
        }
    }

    /// 疏通这个部门的办法
    var easeLabel: String {
        switch self {
        case .police: return "请律师周旋"
        case .customs: return "换一家报关行"
        case .tax: return "补税和解"
        case .intel: return "放出假消息"
        }
    }

    func levelUpNews(_ country: String, _ lv: Int) -> String {
        let lines: [String]
        switch self {
        case .police:
            lines = ["\(country)警方开始盘查可疑商人",
                     "\(country)警方成立专案组，分销网点被频繁突击",
                     "\(country)警方在路口设卡、派出便衣，灯塔在这里更难藏身",
                     "\(country)警方全城搜捕，安全屋随时可能暴露",
                     "\(country)进入戒严状态，街头到处是检查站"]
        case .customs:
            lines = ["\(country)海关加派人手查验集装箱",
                     "\(country)海关启用 X 光扫描，走私货更容易被查出",
                     "\(country)海关开始和邻国共享情报",
                     "\(country)海关对每个入境货柜开箱检查",
                     "\(country)海关进入最高级别管控"]
        case .tax:
            lines = ["\(country)税务局给你的公司发来问询函",
                     "\(country)税务局开始审查你的账目",
                     "\(country)税务局派驻稽查组，利润被层层扣减",
                     "\(country)税务局盯上了你的每一笔往来款",
                     "\(country)税务局对你全面稽查"]
        case .intel:
            lines = ["\(country)情报部门开始收集你的资料",
                     "\(country)情报部门把你列为重点对象",
                     "\(country)情报部门向全球执法机构共享线索",
                     "\(country)情报部门在你的网络里安插了线人",
                     "\(country)情报部门把灯塔列为头号目标"]
        }
        return lines[max(0, min(4, lv - 1))] + "（\(name) \(lv) 级）"
    }
}

extension GameEngine {
    static let maxOversight = 5.0

    func oversight(_ i: Int, _ a: Agency) -> Double {
        guard let o = state.countries[i].oversight, o.count == Agency.allCases.count else { return 0 }
        return o[a.rawValue]
    }

    func oversightLevel(_ i: Int, _ a: Agency) -> Int { Int(oversight(i, a)) }

    func oversightLevel(_ id: String, _ a: Agency) -> Int {
        guard let i = idx(id) else { return 0 }
        return oversightLevel(i, a)
    }

    /// 一个国家四个部门的等级合计（0…20）
    func oversightSum(_ i: Int) -> Int { Agency.allCases.reduce(0) { $0 + oversightLevel(i, $1) } }

    /// 全世界最严的几个地方，给面板和测试用
    var oversightHotspots: [(country: String, total: Int)] {
        world.countries.indices.map { (world.countries[$0].id, oversightSum($0)) }
            .filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
    }

    // MARK: 影响

    /// 查扣率倍数（海关）
    func customsSeizureMult(_ i: Int) -> Double { 1 + 0.14 * Double(oversightLevel(i, .customs)) }

    /// 合规利润、被动收入倍数（税务）
    func taxMult(_ i: Int) -> Double { max(0.6, 1 - 0.05 * Double(oversightLevel(i, .tax))) }

    /// 网络扩散倍数（警察）
    func policeSpreadMult(_ i: Int) -> Double { max(0.4, 1 - 0.10 * Double(oversightLevel(i, .police))) }

    /// 包围圈收紧倍数（灯塔所在国家的警察）
    var policeHuntMult: Double {
        guard let i = idx(state.agent.location) else { return 1 }
        return 1 + 0.08 * Double(oversightLevel(i, .police))
    }

    /// 情报部门每天推高的全球联合执法
    var intelEnforcementPerDay: Double {
        var s = 0.0
        for i in world.countries.indices {
            let lv = Double(oversightLevel(i, .intel))
            guard lv > 0 else { continue }
            let w = state.econ[i].gdp / max(1, world.totalGDP)
            s += lv * (0.0012 + 0.025 * w)
        }
        return s * difficulty.enforcementScale
    }

    // MARK: 每日

    private mutating func setOversight(_ i: Int, _ values: [Double]) {
        state.countries[i].oversight = values
    }

    /// 某国某部门加一点（送货、查扣、陆运过境时调用）
    mutating func bumpOversight(_ i: Int, _ a: Agency, _ v: Double) {
        var o = state.countries[i].oversight ?? Array(repeating: 0, count: Agency.allCases.count)
        if o.count != Agency.allCases.count { o = Array(repeating: 0, count: Agency.allCases.count) }
        o[a.rawValue] = min(Self.maxOversight, max(0, o[a.rawValue] + v * max(0.2, 1 + effect("oversightGain"))))
        state.countries[i].oversight = o
    }

    mutating func oversightDaily() {
        let gain = (balance.oversightGain ?? 0.01) * difficulty.enforcementScale * pressureScale * max(0.2, 1 + effect("oversightGain"))
        let decay = balance.oversightDecay ?? 0.004
        let lv = state.agent.huntLevel
        for i in world.countries.indices {
            let c = state.countries[i]
            let id = world.countries[i].id
            let active = c.penetration > 0.02 || c.alert > 5
            if !active && c.oversight == nil { continue }
            var o = c.oversight ?? Array(repeating: 0, count: Agency.allCases.count)
            if o.count != Agency.allCases.count { o = Array(repeating: 0, count: Agency.allCases.count) }
            let heat = c.alert / 100
            let presence = sqrt(max(0, c.penetration))
            let houses = Double(state.safehouses.filter { $0.country == id }.count)
            let agentHere = state.agent.location == id
            let customs = world.countries[i].customs
            var inc = [Double](repeating: 0, count: Agency.allCases.count)
            inc[Agency.police.rawValue] = heat * 0.8 + presence * 0.3 + (agentHere && lv >= 1 ? 0.25 * Double(lv) : 0) + houses * 0.08
            inc[Agency.customs.rawValue] = heat * 0.6 * (0.5 + customs) + c.smuggleShare * presence * 0.7
            inc[Agency.tax.rawValue] = presence * 0.6 * (1 - 0.5 * c.smuggleShare) + min(0.4, c.revenue / 4000)
            inc[Agency.intel.rawValue] = heat * heat * 0.9 + (c.joinedEnforcement ? 0.4 : 0) + (agentHere && lv >= 2 ? 0.3 : 0)
            let cooling = heat < 0.25 && !agentHere
            for a in Agency.allCases {
                var v = o[a.rawValue] + gain * inc[a.rawValue]
                if cooling { v -= decay }
                o[a.rawValue] = min(Self.maxOversight, max(0, v))
            }
            state.countries[i].oversight = o

            // 升级播报
            var said = c.oversightLevels ?? Array(repeating: 0, count: Agency.allCases.count)
            if said.count != Agency.allCases.count { said = Array(repeating: 0, count: Agency.allCases.count) }
            for a in Agency.allCases {
                let now = Int(o[a.rawValue])
                if now > said[a.rawValue] {
                    news(a.levelUpNews(world.countries[i].name, now), now >= 3 ? .bad : .warn)
                }
                said[a.rawValue] = now
            }
            state.countries[i].oversightLevels = said
        }

        // 情报部门把压力传给全球联合执法
        state.enforcement = min(100, state.enforcement + intelEnforcementPerDay)

        // 高等级警察可能顺藤摸瓜突袭安全屋
        var raided: [Safehouse] = []
        for h in state.safehouses where state.safehouses.count > 1 {
            guard let i = idx(h.country) else { continue }
            let p = oversightLevel(i, .police)
            if p >= 3 && state.rng.chance(Double(p - 2) * 0.0015 * difficulty.enforcementScale) { raided.append(h) }
        }
        for h in raided where state.safehouses.count > 1 {
            state.safehouses.removeAll { $0.id == h.id }
            news("\(name(h.country))警方顺着线索找到了灯塔的一处安全屋", .bad)
            if state.agent.location == h.country, let next = state.safehouses.first?.country {
                state.agent.location = next
                addExposure(20)
                news("灯塔从后门离开，转移到了\(name(next))", .warn)
            }
        }
    }

    // MARK: 玩家应对

    func easeCost(_ id: String, _ a: Agency) -> Int {
        1 + oversightLevel(id, a)
    }

    func canEase(_ id: String, _ a: Agency) -> String? {
        guard let i = idx(id) else { return "找不到这个国家" }
        if oversight(i, a) < 1 { return "这个部门还没盯上你" }
        if let d = state.countries[i].easedDay, state.dayInt - d < 30 { return "刚疏通过，\(30 - (state.dayInt - d)) 天后才能再来" }
        if a == .police && state.agent.location != id && safehouse(in: id) == nil {
            return "灯塔要在这里或者有安全屋，才找得到可靠的律师"
        }
        let cost = easeCost(id, a)
        if state.influence < Double(cost) { return "影响力不够，要 \(cost)" }
        if a == .tax && state.cash < Double(cost) * 2 { return "资金不够，补税要 \(Money.format(Double(cost) * 2))" }
        return nil
    }

    /// 降一级监管。代价：影响力，税务另付现金，情报会让别处更警觉
    @discardableResult
    mutating func ease(_ id: String, _ a: Agency) -> Bool {
        guard canEase(id, a) == nil, let i = idx(id) else { return false }
        let cost = easeCost(id, a)
        state.influence -= Double(cost)
        if a == .tax { state.cash -= Double(cost) * 2 }
        var o = state.countries[i].oversight ?? Array(repeating: 0, count: Agency.allCases.count)
        o[a.rawValue] = max(0, o[a.rawValue] - 1)
        state.countries[i].oversight = o
        var said = state.countries[i].oversightLevels ?? Array(repeating: 0, count: Agency.allCases.count)
        if said.count == Agency.allCases.count { said[a.rawValue] = Int(o[a.rawValue]) }
        state.countries[i].oversightLevels = said
        state.countries[i].easedDay = state.dayInt
        switch a {
        case .police: addExposure(6)
        case .customs: state.countries[i].alert = max(0, state.countries[i].alert - 6)
        case .tax: break
        case .intel:
            for nb in world.countries[i].neighbors { if let j = idx(nb) { state.countries[j].alert = min(100, state.countries[j].alert + 4) } }
        }
        news("你在\(name(id))\(a.easeLabel)，\(a.name)的压力降了一级", .info)
        return true
    }
}
