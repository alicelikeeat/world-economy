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

    // 1.8：忠诚度和信仰
    /// 野心：越大越容易被收买，高层人物天生野心大
    var ambition: Double? = nil
    /// 信仰的教团（nil 是不信）
    var faith: String? = nil
    /// 和灯塔一起办过的见不得光的事：越多越不容易走，但一旦背叛伤害更大
    var secrets: Int? = nil
    /// 正在被哪个对手集团收买，从哪天开始
    var courtedBy: String? = nil
    var courtedDay: Int? = nil
    /// 监视到哪一天
    var watchedUntil: Int? = nil
    /// 监视发现他准备背叛：这一天之前不处理就会走
    var turningDay: Int? = nil
    var lastBonusDay: Int? = nil
    var rescueTried: Bool? = nil
    var talked: Bool? = nil
    /// 叛变去了哪里、哪天；策反回来以后是双面人
    var defectedTo: String? = nil
    var defectedDay: Int? = nil
    var winBackDay: Int? = nil
    var doubleAgent: Bool? = nil
}

extension GameEngine {

    var opDef: OperativesDef { cfg.business.operatives }
    var operatives: [Operative] { state.operatives ?? [] }
    var activeOperatives: [Operative] { operatives.filter { $0.status == .idle || $0.status == .mission } }
    var recruits: [Operative] { state.recruits ?? [] }

    func hireCost(_ o: Operative) -> Double {
        ((opDef.hireBase + opDef.hireSkill * o.skill) * (opDef.specialty(o.specialty).hireMult ?? 1)).rounded()
    }

    func idleOperatives(in country: String, _ specialty: String) -> [Operative] {
        operatives.filter { $0.status == .idle && $0.country == country && $0.specialty == specialty }
    }

    /// 海关内线让所在国查扣率降低
    func operativeSeizureFactor(_ country: String) -> Double {
        if !idleOperatives(in: country, "minister").isEmpty { return 0.7 }
        return idleOperatives(in: country, "customs").isEmpty ? 1 : 0.8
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
        if activeOperatives.count >= opMaxCount { return LS("最多 {0} 个代理人", opMaxCount) }
        if state.cash < hireCost(o) { return LS("资金不够") }
        return nil
    }

    func canSend(_ id: Int, _ kind: String, target: String) -> String? {
        guard let o = operatives.first(where: { $0.id == id }) else { return LS("找不到这个代理人") }
        if o.status != .idle { return LS("{0}正在忙", o.codename) }
        let m = opDef.mission(kind)
        if let only = m.only, !only.contains(o.specialty) { return LS("这件事只有{0}办得了", only.map { opDef.specialty($0).name }.joined(separator: LS("、"))) }
        if state.cash < m.cost { return LS("资金不够") }
        let p = cstate(target)?.penetration ?? 0
        switch kind {
        case "branch":
            let nearby = target == o.country || (def(o.country)?.neighbors.contains(target) ?? false)
            if !nearby { return LS("只能在{0}或邻国开分店", name(o.country)) }
            if p >= 0.6 { return LS("这里已经铺得很开了") }
        case "launder":
            if state.cash < m.cost + 10 { return LS("账上至少要有 {0} 才能洗", Money.format(m.cost + 10)) }
        case "sabotage", "infiltrate":
            if rivalsIn(target).isEmpty { return LS("这里没有对手的生意") }
        case "turn":
            if p < 0.01 && safehouse(in: target) == nil { return LS("你在这里还没有落脚点") }
        case "counterintel":
            if state.agent.huntLevel < 1 && state.enforcement < 10 { return LS("现在没人在追你，不用放假线索") }
        case "merger":
            if rivalsIn(target).isEmpty && rivalsAlive.isEmpty { return LS("没有对手可以并购") }
        case "dataShield":
            if state.agent.exposure < 5 && state.agent.huntLevel == 0 { return LS("现在没有需要抹掉的痕迹") }
        case "stateVisit":
            if isAlly(target) { return LS("{0}已经是你的盟友", name(target)) }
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
        let basic = opDef.specialties.filter { $0.level == 1 }
        let faithIDs = faiths.map(\.id)
        func make(_ c: String, _ sd: SpecialtyDef) {
            let skill = 0.25 + state.rng.double() * 0.7
            let ni = state.rng.int(names.count)
            let n = names.remove(at: ni)
            if names.isEmpty { names = opDef.codenames }
            var o = Operative(id: state.nextID, codename: n, specialty: sd.id, country: c, skill: skill,
                              loyalty: 45 + state.rng.double() * 35,
                              salary: (opDef.salaryBase + opDef.salarySkill * skill) * (sd.salaryMult ?? 1))
            o.ambition = min(1, max(0, (sd.ambition ?? 0.2) + (state.rng.double() - 0.5) * 0.3))
            if !faithIDs.isEmpty && state.rng.chance(0.6) { o.faith = faithIDs[state.rng.int(faithIDs.count)] }
            out.append(o)
            state.nextID += 1
        }
        for _ in 0..<opDef.recruitCount {
            guard !uniq.isEmpty, !basic.isEmpty else { break }
            make(uniq[state.rng.int(uniq.count)], basic[state.rng.int(basic.count)])
        }
        // 大人物：只在你站稳了的国家出现
        var big: [(String, SpecialtyDef)] = []
        for c in uniq { for sd in opDef.specialties where sd.level > 1 && specialtyAvailable(sd, in: c) { big.append((c, sd)) } }
        for _ in 0..<(opDef.highTierRecruits ?? 2) {
            guard !big.isEmpty else { break }
            let k = state.rng.int(big.count)
            make(big[k].0, big[k].1)
            big.remove(at: k)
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
        news(LS("{0}的{1}「{2}」开始为你做事", name(o.country), opDef.specialty(o.specialty).name, o.codename), .good)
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
        if (o.status == .idle || o.status == .mission) && o.loyalty < 40 && state.rng.chance(0.35) {
            betray(o, reason: LS("被解雇后怀恨在心"))
        }
    }

    // MARK: 每日

    mutating func operativesDaily() {
        let day = state.dayInt
        if state.recruits == nil || day - (state.recruitsDay ?? 0) >= opDef.refreshDays { refreshRecruits() }
        guard var ops = state.operatives, !ops.isEmpty else { return }
        var betrayals: [Operative] = []
        var finished: [Int] = []
        for i in ops.indices {
            switch ops[i].status {
            case .arrested:
                if let r = ops[i].releaseDay, day >= r {
                    ops[i].status = .idle
                    ops[i].releaseDay = nil
                    ops[i].rescueTried = nil
                    ops[i].loyalty = max(0, ops[i].loyalty - 10)
                    news(LS("「{0}」被保释出来了", ops[i].codename), .info)
                } else {
                    var o = ops[i]
                    interrogationTick(&o)
                    ops[i] = o
                }
                continue
            case .defected: continue
            default: break
            }
            // 工资和忠诚
            state.cash -= ops[i].salary
            var o = ops[i]
            let leaving = loyaltyTick(&o, ops: ops)
            ops[i] = o
            // 被动效果
            if ops[i].status == .idle, let ci = idx(ops[i].country) {
                switch ops[i].specialty {
                case "lawyer": state.countries[ci].alert = max(0, state.countries[ci].alert - 0.12 * (0.5 + ops[i].skill))
                case "hacker": if state.agent.identity != nil { state.agent.exposure = max(0, state.agent.exposure - 0.08 * (0.5 + ops[i].skill)) }
                case "charm": state.countries[ci].alert = max(0, state.countries[ci].alert - 0.08 * (0.5 + ops[i].skill))
                case "cityOfficial": state.countries[ci].alert = max(0, state.countries[ci].alert - 0.1 * (0.5 + ops[i].skill))
                case "governor":
                    if day % 10 == 0 { lowerOversight(ci, .police, 0.05 * (0.5 + ops[i].skill)); lowerOversight(ci, .tax, 0.05 * (0.5 + ops[i].skill)) }
                case "techMogul": state.agent.exposure = max(0, state.agent.exposure - 0.12 * (0.5 + ops[i].skill))
                case "ceo": state.cash += 0.05 * (0.5 + ops[i].skill)
                case "president":
                    state.countries[ci].alert = max(0, state.countries[ci].alert - 0.4)
                    state.enforcement = max(0, state.enforcement - 0.02)
                    if day % 10 == 0 { for a in Agency.allCases { lowerOversight(ci, a, 0.05) } }
                default: break
                }
            }
            // 叛变
            if leaving {
                betrayals.append(ops[i])
                ops[i].status = .defected
                ops[i].defectedDay = day
                ops[i].turningDay = nil
                continue
            }
            // 任务到期
            if ops[i].status == .mission, let m = ops[i].mission, day >= m.endsDay {
                finished.append(ops[i].id)
            }
        }
        state.operatives = ops
        for id in finished { completeMission(id) }
        for o in betrayals { betray(o, reason: o.courtedBy != nil ? LS("被对手收买") : LS("忠诚耗尽")) }
    }

    private mutating func completeMission(_ id: Int) {
        guard var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == id }), let m = ops[i].mission else { return }
        let o = ops[i]
        let p = missionChance(o, m.kind, target: m.target)
        let ok = state.rng.chance(p)
        let who = LS("「{0}」", o.codename)
        ops[i].mission = nil
        ops[i].status = .idle
        if ok {
            if m.kind == "turn" || m.kind == "infiltrate" || m.kind == "counterintel" { state.ex.stats.specialOps += 1 }
            ops[i].successes += 1
            ops[i].loyalty = min(100, ops[i].loyalty + 8)
            if ["launder", "sabotage", "turn", "infiltrate", "counterintel", "policy", "merger", "stateVisit"].contains(m.kind) {
                ops[i].secrets = (ops[i].secrets ?? 0) + 1
            }
            if o.faith == "orbit" { ops[i].skill = min(1, ops[i].skill + 0.015) }
            ops[i].skill = min(1, ops[i].skill + 0.03)
            switch m.kind {
            case "branch":
                if let ci = idx(m.target) {
                    let before = state.countries[ci].penetration
                    state.countries[ci].penetration = min(1, max(before, 0.01) + 0.06 + 0.06 * o.skill)
                    state.influence += 1
                }
                news(LS("{0}在{1}铺开了门路，渗透率上升", who, name(m.target)), .good)
            case "launder":
                let fee = hasIdleFinance || o.specialty == "finance" ? cfg.business.market.launderFinanceFee : cfg.business.market.launderFee
                state.cash += m.amount * (1 - fee)
                let cut = min(cfg.business.market.launderMaxCut, m.amount * cfg.business.market.launderCut)
                state.enforcement = max(0, state.enforcement - cut)
                if let ci = idx(m.target) { lowerOversight(ci, .tax, 0.5) }
                news(LS("{0}把 {1} 洗干净了，执法压力降了 {2}", who, Money.format(m.amount), Int(cut.rounded())), .good)
            case "intel":
                if let ci = idx(m.target) {
                    state.countries[ci].alert = max(0, state.countries[ci].alert - 12)
                    lowerOversight(ci, .police, 0.6)
                    lowerOversight(ci, .intel, 0.6)
                }
                if let r = m.rival { exposeRival(r, in: m.target) }
                news(LS("{0}摸清了{1}警方的底", who, name(m.target)), .good)
            case "sabotage":
                if let r = m.rival { hitRival(r, in: m.target, by: 0.12, gain: 0.04) }
                news(LS("{0}在{1}截走了对手的一大单生意", who, name(m.target)), .good)
            case "turn":
                if let ci = idx(m.target) {
                    lowerOversight(ci, .customs, 1)
                    lowerOversight(ci, .police, 0.6)
                    state.countries[ci].alert = max(0, state.countries[ci].alert - 15)
                }
                state.ex.bribes[m.target] = state.dayInt + exDef.corruption.bribeDays
                news(LS("{0}和{1}几位关键官员交上了朋友，海关和警察那边都松了", who, name(m.target)), .good)
            case "infiltrate":
                if let r = m.rival {
                    exposeRival(r, in: m.target)
                    hitRival(r, in: m.target, by: 0.08, gain: 0.03)
                    let take = (4 + 6 * o.skill).rounded()
                    state.cash += take
                    news(LS("{0}混进了{1}，带回了客户名单和 {2} 的账外资金", who, rival(r)?.name ?? LS("对手"), Money.format(take)), .good)
                }
            case "counterintel":
                state.enforcement = max(0, state.enforcement - 4)
                if state.agent.huntLevel >= 2 {
                    state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + 600)
                }
                addExposure(-10)
                news(LS("{0}放出的假线索把追捕者引向了{1}", who, name(m.target)), .good)
            case "policy":
                if let ci = idx(m.target) {
                    for a in Agency.allCases { lowerOversight(ci, a, 1) }
                    state.countries[ci].alert = max(0, state.countries[ci].alert - 20)
                }
                news(LS("{0}推动{1}放宽了几条规定，四个部门都松了一级", who, name(m.target)), .good)
            case "merger":
                if let r = m.rival ?? rivalsAlive.first?.id {
                    hitRival(r, in: m.target, by: 0.2, gain: 0.06)
                    news(LS("{0}主导了一场并购，吃下了{1}在{2}的一大块生意", who, rival(r)?.name ?? LS("对手"), name(m.target)), .good)
                }
            case "dataShield":
                addExposure(-20)
                state.agent.huntRadius = min(cfg.hunt.maxRadiusKm, state.agent.huntRadius + 400)
                news(LS("{0}动用自家平台，把灯塔留下的数字痕迹抹得干干净净", who), .good)
            case "stateVisit":
                makeAlly(m.target)
                state.enforcement = max(0, state.enforcement - 8)
                news(LS("{0}的一次国事访问之后，{1}开始暗中帮你", who, name(m.target)), .good)
            default: break
            }
        } else if state.rng.chance(0.65 - 0.08 * Double(tier(o) - 1)) {
            ops[i].loyalty = max(0, ops[i].loyalty - 4)
            ops[i].status = .arrested
            ops[i].releaseDay = state.dayInt + 30 + state.rng.int(30)
            state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
            if let ci = idx(m.target) { state.countries[ci].alert = min(100, state.countries[ci].alert + 8) }
            if m.kind == "launder" { news(LS("{0}洗钱时被抓，{1} 被冻结", who, Money.format(m.amount)), .bad) }
            else { news(LS("{0}在{1}{2}时被捕", who, name(m.target), opDef.mission(m.kind).name), .bad) }
            addExposure(6)
            // 忠诚不够的人会在审讯里开口
            if ops[i].loyalty < 50 && state.rng.chance(0.5) {
                state.operatives = ops
                leakSafehouse(near: m.target, who: who)
                return
            }
        } else {
            ops[i].loyalty = max(0, ops[i].loyalty - 4)
            if m.kind == "launder" { state.cash += m.amount * 0.7 }
            news(LS("{0}在{1}没办成，全身而退", who, name(m.target)), .info)
        }
        state.operatives = ops
    }

    mutating func lowerOversight(_ ci: Int, _ a: Agency, _ v: Double) {
        guard var o = state.countries[ci].oversight, o.count == Agency.allCases.count else { return }
        o[a.rawValue] = max(0, o[a.rawValue] - v)
        state.countries[ci].oversight = o
    }

    /// 被捕或叛变的人供出附近的安全屋
    mutating func leakSafehouse(near country: String, who: String) {
        let near = state.safehouses.filter { $0.country == country || (def(country)?.neighbors.contains($0.country) ?? false) }
        if let h = near.first, state.safehouses.count > 1 {
            news(LS("{0}供出了一处安全屋", who), .bad)
            raidHouse(h, by: LS("警方按口供"))
        } else {
            state.enforcement = min(100, state.enforcement + 3 * difficulty.enforcementScale)
            news(LS("{0}向警方交代了你的生意", who), .bad)
        }
    }

    private mutating func betray(_ o: Operative, reason: String) {
        let who = LS("「{0}」", o.codename)
        let alive = rivals.filter { $0.relation == .rival }
        let courted = o.courtedBy.flatMap { c in alive.first { $0.id == c } }
        var joined: RivalGroup? = courted
        if joined == nil && !alive.isEmpty && state.rng.chance(0.5) { joined = alive[state.rng.int(alive.count)] }
        if var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == o.id }) {
            ops[i].defectedTo = joined?.id
            ops[i].courtedBy = nil
            state.operatives = ops
        }
        if tier(o) > 1 {
            news(LS("{0}{1}，背叛了你", who, reason), .bad)
            betrayalDamage(o, joined: joined?.id)
            return
        }
        if let r = joined {
            // 投靠对手，带走当地的生意
            news(LS("{0}{1}，投靠了{2}", who, reason, r.name), .bad)
            if let ci = idx(o.country) { state.countries[ci].penetration = max(0, state.countries[ci].penetration - 0.05) }
            boostRival(r.id, in: o.country, by: 0.08)
        } else {
            news(LS("{0}{1}，向{2}警方告密", who, reason, name(o.country)), .bad)
            leakSafehouse(near: o.country, who: who)
            if let ci = idx(o.country) { state.countries[ci].alert = min(100, state.countries[ci].alert + 15) }
        }
    }
}
