import Foundation

// MARK: - 代理人
// 在各国招募律师、黑客、海关内线、金融操盘手。待命时有被动效果，也可以派出去开分店、洗钱、打探、截胡对手。
// 任务失败可能被捕；忠诚太低会叛变，向警方或对手出卖你。

enum OperativeStatus: String, Codable { case idle, mission, arrested, defected }

struct OpMission: Codable, Hashable {
    var kind: String
    var target: String        // 国家
    var endsDay: Int
    var amount: Double = 0    // 洗钱的金额
    var rival: String? = nil  // 截胡的对手
}

struct Operative: Codable, Hashable, Identifiable {
    var id: Int
    var codename: String
    var specialty: String
    var country: String
    var skill: Double         // 0…1
    var loyalty: Double       // 0…100
    var salary: Double        // 每天（百万美元）
    var hiredDay: Int = 0
    var status: OperativeStatus = .idle
    var mission: OpMission? = nil
    var successes = 0
    var releaseDay: Int? = nil
}

extension GameEngine {

    var opDef: OperativesDef { cfg.business.operatives }
    var operatives: [Operative] { state.operatives ?? [] }
    var activeOperatives: [Operative] { operatives.filter { $0.status == .idle || $0.status == .mission } }
    var recruits: [Operative] { state.recruits ?? [] }

    func hireCost(_ o: Operative) -> Double { (opDef.hireBase + opDef.hireSkill * o.skill).rounded() }

    func idleOperatives(in country: String, _ specialty: String) -> [Operative] {
        operatives.filter { $0.status == .idle && $0.country == country && $0.specialty == specialty }
    }

    /// 海关内线让所在国查扣率降低
    func operativeSeizureFactor(_ country: String) -> Double {
        idleOperatives(in: country, "customs").isEmpty ? 1 : 0.8
    }

    /// 追击时，当地有律师或黑客能帮灯塔少一点风险
    func operativeChaseCut(_ country: String) -> Double {
        let n = operatives.filter { $0.status == .idle && $0.country == country && ($0.specialty == "hacker" || $0.specialty == "lawyer") }.count
        // 间谍提前听到风声
        let spy = idleOperatives(in: country, "spy").isEmpty ? 0.0 : 0.05
        return min(0.14, 0.05 * Double(n) + spy)
    }

    var hasIdleFinance: Bool { operatives.contains { $0.status == .idle && $0.specialty == "finance" } }

    /// 任务成功率
    func missionChance(_ o: Operative, _ kind: String, target: String) -> Double {
        let m = opDef.mission(kind)
        var p = m.baseChance + 0.3 * o.skill + (o.specialty == m.specialty ? 0.15 : 0)
        p -= 0.05 * Double(oversightLevel(target, .police))
        p -= (cstate(target)?.alert ?? 0) / 400
        if isAlly(target) { p += 0.05 }
        return min(0.95, max(0.1, p))
    }

    func canHire(_ o: Operative) -> String? {
        if activeOperatives.count >= opDef.maxCount { return "最多 \(opDef.maxCount) 个代理人" }
        if state.cash < hireCost(o) { return "资金不够" }
        return nil
    }

    func canSend(_ id: Int, _ kind: String, target: String) -> String? {
        guard let o = operatives.first(where: { $0.id == id }) else { return "找不到这个代理人" }
        if o.status != .idle { return "\(o.codename)正在忙" }
        let m = opDef.mission(kind)
        if state.cash < m.cost { return "资金不够" }
        let p = cstate(target)?.penetration ?? 0
        switch kind {
        case "branch":
            let nearby = target == o.country || (def(o.country)?.neighbors.contains(target) ?? false)
            if !nearby { return "只能在\(name(o.country))或邻国开分店" }
            if p >= 0.6 { return "这里已经铺得很开了" }
        case "launder":
            if state.cash < m.cost + 10 { return "账上至少要有 \(Money.format(m.cost + 10)) 才能洗" }
        case "sabotage", "infiltrate":
            if rivalsIn(target).isEmpty { return "这里没有对手的生意" }
        case "turn":
            if p < 0.01 && safehouse(in: target) == nil { return "你在这里还没有落脚点" }
        case "counterintel":
            if state.agent.huntLevel < 1 && state.enforcement < 10 { return "现在没人在追你，不用放假线索" }
        default: break
        }
        return nil
    }

    // MARK: 操作

    mutating func refreshRecruits() {
        var out: [Operative] = []
        let pool = (origins + state.countries.indices.filter { state.countries[$0].penetration > 0.05 }.map { world.countries[$0].id })
        let uniq = Array(Set(pool)).sorted()
        let used = Set(operatives.map(\.codename))
        var names = opDef.codenames.filter { !used.contains($0) }
        if names.isEmpty { names = opDef.codenames }
        for _ in 0..<opDef.recruitCount {
            guard !uniq.isEmpty else { break }
            let c = uniq[state.rng.int(uniq.count)]
            let sp = opDef.specialties[state.rng.int(opDef.specialties.count)].id
            let skill = 0.25 + state.rng.double() * 0.7
            let ni = state.rng.int(names.count)
            let n = names.remove(at: ni)
            if names.isEmpty { names = opDef.codenames }
            out.append(Operative(id: state.nextID, codename: n, specialty: sp, country: c, skill: skill,
                                 loyalty: 45 + state.rng.double() * 35,
                                 salary: opDef.salaryBase + opDef.salarySkill * skill))
            state.nextID += 1
        }
        state.recruits = out
        state.recruitsDay = state.dayInt
    }

    @discardableResult
    mutating func hire(_ id: Int) -> Bool {
        guard var o = recruits.first(where: { $0.id == id }), canHire(o) == nil else { return false }
        state.cash -= hireCost(o)
        o.hiredDay = state.dayInt
        state.operatives = operatives + [o]
        state.recruits = recruits.filter { $0.id != id }
        news("\(name(o.country))的\(opDef.specialty(o.specialty).name)「\(o.codename)」开始为你做事", .good)
        return true
    }

    @discardableResult
    mutating func send(_ id: Int, _ kind: String, target: String, rival: String? = nil) -> Bool {
        guard canSend(id, kind, target: target) == nil, var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == id }) else { return false }
        let m = opDef.mission(kind)
        state.cash -= m.cost
        var amount = 0.0
        if kind == "launder" {
            amount = min(60, max(5, (state.cash * 0.25).rounded()))
            state.cash -= amount
        }
        ops[i].status = .mission
        ops[i].mission = OpMission(kind: kind, target: target, endsDay: state.dayInt + m.days, amount: amount,
                                   rival: rival ?? rivalsIn(target).first?.id)
        state.operatives = ops
        return true
    }

    /// 加薪：忠诚上升，工资涨三成
    @discardableResult
    mutating func raise(_ id: Int) -> Bool {
        guard var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == id }) else { return false }
        let cost = ops[i].salary * opDef.raiseCost
        guard state.cash >= cost else { return false }
        state.cash -= cost
        ops[i].salary *= 1.3
        ops[i].loyalty = min(100, ops[i].loyalty + 18)
        state.operatives = ops
        return true
    }

    func raiseCost(_ o: Operative) -> Double { o.salary * opDef.raiseCost }

    mutating func dismiss(_ id: Int) {
        guard let o = operatives.first(where: { $0.id == id }) else { return }
        state.operatives = operatives.filter { $0.id != id }
        if o.loyalty < 40 && state.rng.chance(0.35) {
            betray(o, reason: "被解雇后怀恨在心")
        }
    }

    // MARK: 每日

    mutating func operativesDaily() {
        let day = state.dayInt
        if state.recruits == nil || day - (state.recruitsDay ?? 0) >= opDef.refreshDays { refreshRecruits() }
        guard var ops = state.operatives, !ops.isEmpty else { return }
        let hunt = Double(state.agent.huntLevel)
        var betrayals: [Operative] = []
        var finished: [Int] = []
        for i in ops.indices {
            switch ops[i].status {
            case .arrested:
                if let r = ops[i].releaseDay, day >= r {
                    ops[i].status = .idle
                    ops[i].releaseDay = nil
                    ops[i].loyalty = max(0, ops[i].loyalty - 10)
                    news("「\(ops[i].codename)」被保释出来了", .info)
                }
                continue
            case .defected: continue
            default: break
            }
            // 工资和忠诚
            state.cash -= ops[i].salary
            var dl = -opDef.loyaltyDecay - opDef.loyaltyPerHunt * hunt
            if state.cash < 0 { dl -= 0.5 }
            if state.agent.reputation > 50 { dl += 0.03 }
            ops[i].loyalty = min(100, max(0, ops[i].loyalty + dl))
            // 被动效果
            if ops[i].status == .idle, let ci = idx(ops[i].country) {
                switch ops[i].specialty {
                case "lawyer": state.countries[ci].alert = max(0, state.countries[ci].alert - 0.12 * (0.5 + ops[i].skill))
                case "hacker": if state.agent.identity != nil { state.agent.exposure = max(0, state.agent.exposure - 0.08 * (0.5 + ops[i].skill)) }
                case "charm": state.countries[ci].alert = max(0, state.countries[ci].alert - 0.08 * (0.5 + ops[i].skill))
                default: break
                }
            }
            // 叛变
            if ops[i].loyalty < opDef.betrayBelow && state.rng.chance((opDef.betrayBelow - ops[i].loyalty) / 2500) {
                betrayals.append(ops[i])
                ops[i].status = .defected
                continue
            }
            // 任务到期
            if ops[i].status == .mission, let m = ops[i].mission, day >= m.endsDay {
                finished.append(ops[i].id)
            }
        }
        state.operatives = ops
        for id in finished { completeMission(id) }
        for o in betrayals { betray(o, reason: "忠诚耗尽") }
    }

    private mutating func completeMission(_ id: Int) {
        guard var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == id }), let m = ops[i].mission else { return }
        let o = ops[i]
        let p = missionChance(o, m.kind, target: m.target)
        let ok = state.rng.chance(p)
        let who = "「\(o.codename)」"
        ops[i].mission = nil
        ops[i].status = .idle
        if ok {
            if m.kind == "turn" || m.kind == "infiltrate" || m.kind == "counterintel" { state.ex.stats.specialOps += 1 }
            ops[i].successes += 1
            ops[i].loyalty = min(100, ops[i].loyalty + 8)
            ops[i].skill = min(1, ops[i].skill + 0.03)
            switch m.kind {
            case "branch":
                if let ci = idx(m.target) {
                    let before = state.countries[ci].penetration
                    state.countries[ci].penetration = min(1, max(before, 0.01) + 0.06 + 0.06 * o.skill)
                    state.influence += 1
                }
                news("\(who)在\(name(m.target))铺开了门路，渗透率上升", .good)
            case "launder":
                let fee = hasIdleFinance || o.specialty == "finance" ? cfg.business.market.launderFinanceFee : cfg.business.market.launderFee
                state.cash += m.amount * (1 - fee)
                let cut = min(cfg.business.market.launderMaxCut, m.amount * cfg.business.market.launderCut)
                state.enforcement = max(0, state.enforcement - cut)
                if let ci = idx(m.target) { lowerOversight(ci, .tax, 0.5) }
                news("\(who)把 \(Money.format(m.amount)) 洗干净了，执法压力降了 \(Int(cut.rounded()))", .good)
            case "intel":
                if let ci = idx(m.target) {
                    state.countries[ci].alert = max(0, state.countries[ci].alert - 12)
                    lowerOversight(ci, .police, 0.6)
                    lowerOversight(ci, .intel, 0.6)
                }
                if let r = m.rival { exposeRival(r, in: m.target) }
                news("\(who)摸清了\(name(m.target))警方的底", .good)
            case "sabotage":
                if let r = m.rival { hitRival(r, in: m.target, by: 0.12, gain: 0.04) }
                news("\(who)在\(name(m.target))截走了对手的一大单生意", .good)
            case "turn":
                if let ci = idx(m.target) {
                    lowerOversight(ci, .customs, 1)
                    lowerOversight(ci, .police, 0.6)
                    state.countries[ci].alert = max(0, state.countries[ci].alert - 15)
                }
                state.ex.bribes[m.target] = state.dayInt + exDef.corruption.bribeDays
                news("\(who)和\(name(m.target))几位关键官员交上了朋友，海关和警察那边都松了", .good)
            case "infiltrate":
                if let r = m.rival {
                    exposeRival(r, in: m.target)
                    hitRival(r, in: m.target, by: 0.08, gain: 0.03)
                    let take = (4 + 6 * o.skill).rounded()
                    state.cash += take
                    news("\(who)混进了\(rival(r)?.name ?? "对手")，带回了客户名单和 \(Money.format(take)) 的账外资金", .good)
                }
            case "counterintel":
                state.enforcement = max(0, state.enforcement - 4)
                if state.agent.huntLevel >= 2 {
                    state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + 600)
                }
                addExposure(-10)
                news("\(who)放出的假线索把追捕者引向了\(name(m.target))", .good)
            default: break
            }
        } else if state.rng.chance(0.65) {
            ops[i].status = .arrested
            ops[i].releaseDay = state.dayInt + 30 + state.rng.int(30)
            state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
            if let ci = idx(m.target) { state.countries[ci].alert = min(100, state.countries[ci].alert + 8) }
            if m.kind == "launder" { news("\(who)洗钱时被抓，\(Money.format(m.amount)) 被冻结", .bad) }
            else { news("\(who)在\(name(m.target))\(opDef.mission(m.kind).name)时被捕", .bad) }
            addExposure(6)
            // 忠诚不够的人会在审讯里开口
            if ops[i].loyalty < 50 && state.rng.chance(0.5) {
                state.operatives = ops
                leakSafehouse(near: m.target, who: who)
                return
            }
        } else {
            if m.kind == "launder" { state.cash += m.amount * 0.7 }
            news("\(who)在\(name(m.target))没办成，全身而退", .info)
        }
        state.operatives = ops
    }

    private mutating func lowerOversight(_ ci: Int, _ a: Agency, _ v: Double) {
        guard var o = state.countries[ci].oversight, o.count == Agency.allCases.count else { return }
        o[a.rawValue] = max(0, o[a.rawValue] - v)
        state.countries[ci].oversight = o
    }

    /// 被捕或叛变的人供出附近的安全屋
    private mutating func leakSafehouse(near country: String, who: String) {
        let near = state.safehouses.filter { $0.country == country || (def(country)?.neighbors.contains($0.country) ?? false) }
        if let h = near.first, state.safehouses.count > 1 {
            news("\(who)供出了一处安全屋", .bad)
            raidHouse(h, by: "警方按口供")
        } else {
            state.enforcement = min(100, state.enforcement + 3 * difficulty.enforcementScale)
            news("\(who)向警方交代了你的生意", .bad)
        }
    }

    private mutating func betray(_ o: Operative, reason: String) {
        let who = "「\(o.codename)」"
        let alive = rivalsAlive
        if !alive.isEmpty, state.rng.chance(0.5) {
            let r = alive[state.rng.int(alive.count)]
            // 投靠对手，带走当地的生意
            news("\(who)\(reason)，投靠了\(r.name)", .bad)
            if let ci = idx(o.country) { state.countries[ci].penetration = max(0, state.countries[ci].penetration - 0.05) }
            boostRival(r.id, in: o.country, by: 0.08)
        } else {
            news("\(who)\(reason)，向\(name(o.country))警方告密", .bad)
            leakSafehouse(near: o.country, who: who)
            if let ci = idx(o.country) { state.countries[ci].alert = min(100, state.countries[ci].alert + 15) }
        }
    }
}
