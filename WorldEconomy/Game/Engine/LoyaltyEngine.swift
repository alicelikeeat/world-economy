import Foundation

// MARK: - 代理人的忠诚、背叛和信仰（1.8）
// 忠诚受工资、分红、任务成败、有没有被救、和灯塔的共同秘密、对手收买、审讯压力、个人野心和信仰影响。
// 背叛之前会有征兆；你可以加薪、分红、换岗、监视、清除，叛变的人也能策反回来。
// 信仰是这个平行世界自己的教团，名字、教义、节日和圣地都是原创，不对应任何现实宗教。

struct FaithDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let color: String          // mint / amber / purple / sky / coral
    let creed: String          // 教义
    let festival: String       // 节日
    let holyPlace: String      // 圣地（只存在于这个世界）
    let perk: String           // 信众的特点
    let opposes: String?       // 和哪个教团合不来
}

struct FaithDemand: Codable, Hashable {
    var faith: String
    var kind: String           // donate / route / quiet / clean / shrine
    var country: String? = nil
    var amount: Double = 0
    var startDay: Int
    var endsDay: Int
}

struct FaithWorld: Codable, Hashable {
    var favor: [String: Double] = [:]       // 教团 → 对你的好感 0…100
    var shrines: [String: [String]] = [:]   // 教团 → 建了圣所的国家
    var demand: FaithDemand? = nil
    var nextDemandDay = 40
    var lastDonation: [String: Int] = [:]
    var schism: [String: Int] = [:]         // 教团 → 分裂到哪天
    var met = 0
    var failed = 0
}

enum LoyaltyBand {
    case solid, fine, shaky, danger
    var name: String {
        switch self {
        case .solid: return LS("可靠")
        case .fine: return LS("还行")
        case .shaky: return LS("动摇")
        case .danger: return LS("危险")
        }
    }
    static func of(_ v: Double) -> LoyaltyBand { v >= 70 ? .solid : v >= 50 ? .fine : v >= 35 ? .shaky : .danger }
}

extension GameEngine {

    // MARK: 层级

    func tier(_ o: Operative) -> Int { opDef.specialty(o.specialty).level }
    func isWatched(_ o: Operative) -> Bool { (o.watchedUntil ?? -1) >= state.dayInt }
    var opMaxCount: Int { opDef.maxCount + Int(effect("opSlots").rounded()) }

    /// 这种人在这个国家找不找得到
    func specialtyAvailable(_ s: SpecialtyDef, in country: String) -> Bool {
        if s.level == 1 { return true }
        let pen = cstate(country)?.penetration ?? 0
        if pen < (s.minPenetration ?? 0) { return false }
        if state.agent.reputation < (s.minReputation ?? 0) { return false }
        return true
    }

    /// 代理人能接的任务
    func missions(for o: Operative) -> [MissionDef] {
        opDef.missions.filter { m in m.only.map { $0.contains(o.specialty) } ?? true }
    }

    // MARK: 信仰

    var faiths: [FaithDef] { cfg.business.faiths ?? [] }
    func faithDef(_ id: String?) -> FaithDef? { id.flatMap { f in faiths.first { $0.id == f } } }
    var faithWorld: FaithWorld { state.faith ?? FaithWorld() }
    func favor(_ faith: String) -> Double { faithWorld.favor[faith] ?? 50 }
    func members(_ faith: String) -> [Operative] { activeOperatives.filter { $0.faith == faith } }
    func hasShrine(_ faith: String, in country: String) -> Bool { faithWorld.shrines[faith]?.contains(country) ?? false }
    func inSchism(_ faith: String) -> Bool { (faithWorld.schism[faith] ?? -1) >= state.dayInt }

    var donationCost: Double { 6 + 2 * Double(activeOperatives.filter { $0.faith != nil }.count) }
    var shrineCost: Double { 15 }

    func canDonate(_ faith: String) -> String? {
        if state.cash < donationCost { return LS("资金不够") }
        if let d = faithWorld.lastDonation[faith], state.dayInt - d < 15 { return LS("{0} 天后才能再捐", 15 - (state.dayInt - d)) }
        return nil
    }

    func canBuildShrine(_ faith: String, in country: String) -> String? {
        if hasShrine(faith, in: country) { return LS("这里已经有了") }
        if (cstate(country)?.penetration ?? 0) < 0.1 && safehouse(in: country) == nil { return LS("你在这里还没站稳") }
        if state.cash < shrineCost { return LS("资金不够") }
        return nil
    }

    mutating func donate(_ faith: String) {
        guard canDonate(faith) == nil else { return }
        state.cash -= donationCost
        var w = faithWorld
        w.favor[faith] = min(100, favor(faith) + 12)
        w.lastDonation[faith] = state.dayInt
        if let op = faithDef(faith)?.opposes { w.favor[op] = max(0, (w.favor[op] ?? 50) - 4) }
        if w.demand?.faith == faith && w.demand?.kind == "donate" { w.demand?.amount = 0 }
        state.faith = w
        bumpMembers(faith, 3)
        news(LS("你资助了{0}，信众很感激", faithDef(faith)?.name ?? LS("教团")), .good)
    }

    mutating func buildShrine(_ faith: String, in country: String) {
        guard canBuildShrine(faith, in: country) == nil else { return }
        state.cash -= shrineCost
        var w = faithWorld
        w.shrines[faith, default: []].append(country)
        w.favor[faith] = min(100, favor(faith) + 8)
        state.faith = w
        news(LS("{0}在{1}有了一处圣所", faithDef(faith)?.name ?? LS("教团"), name(country)), .good)
    }

    private mutating func bumpMembers(_ faith: String, _ v: Double) {
        guard var ops = state.operatives else { return }
        for i in ops.indices where ops[i].faith == faith && (ops[i].status == .idle || ops[i].status == .mission) {
            ops[i].loyalty = min(100, max(0, ops[i].loyalty + v))
        }
        state.operatives = ops
    }

    func demandText(_ d: FaithDemand) -> String {
        let n = faithDef(d.faith)?.name ?? LS("教团")
        switch d.kind {
        case "donate": return LS("{0}希望你在第 {1} 天前捐一笔钱", n, d.endsDay)
        case "route": return LS("{0}希望你开一条通往{1}的线路", n, name(d.country ?? ""))
        case "quiet": return LS("{0}希望灯塔这段时间别惹出动静：到期时追捕不能到二级", n)
        case "clean": return LS("{0}希望你这段时间不碰违禁品", n)
        case "shrine": return LS("{0}希望你再给它建一处圣所", n)
        default: return LS("{0}有事相求", n)
        }
    }

    private func demandMet(_ d: FaithDemand) -> Bool {
        switch d.kind {
        case "donate": return (faithWorld.lastDonation[d.faith] ?? -1) >= d.startDay
        case "route": return state.routes.contains { $0.dest == d.country || $0.origin == d.country }
        case "quiet": return state.agent.huntLevel < 2
        case "clean": return !state.routes.contains { $0.goodID == exDef.contraband.goodID }
        case "shrine": return (faithWorld.shrines[d.faith]?.count ?? 0) > Int(d.amount)
        default: return true
        }
    }

    private mutating func newDemand() {
        let withMembers = faiths.filter { !members($0.id).isEmpty }
        guard !withMembers.isEmpty else { return }
        let f = withMembers[state.rng.int(withMembers.count)]
        let day = state.dayInt
        var d = FaithDemand(faith: f.id, kind: "donate", startDay: day, endsDay: day + 30)
        switch f.id {
        case "tide":
            let far = state.countries.indices.filter { state.countries[$0].penetration < 0.2 && world.countries[$0].port != nil }
            if !far.isEmpty { d.kind = "route"; d.country = world.countries[far[state.rng.int(far.count)]].id }
        case "hush": d.kind = "quiet"
        case "ledger": d.kind = state.rng.chance(0.5) ? "clean" : "donate"
        case "orbit": d.kind = "shrine"; d.amount = Double(faithWorld.shrines[f.id]?.count ?? 0)
        default: break
        }
        var w = faithWorld
        w.demand = d
        state.faith = w
        news(LS("【教团】{0}", demandText(d)), .info)
    }

    mutating func faithDaily() {
        guard !faiths.isEmpty else { return }
        let day = state.dayInt
        var w = faithWorld
        // 好感慢慢回到中间
        for f in faiths {
            let v = w.favor[f.id] ?? 50
            w.favor[f.id] = v + (50 - v) * 0.004
        }
        state.faith = w
        if let d = w.demand {
            if day >= d.endsDay || demandMet(d) {
                let ok = demandMet(d)
                var w2 = faithWorld
                w2.demand = nil
                w2.nextDemandDay = day + 40 + state.rng.int(25)
                let n = faithDef(d.faith)?.name ?? LS("教团")
                if ok {
                    w2.favor[d.faith] = min(100, favor(d.faith) + 15)
                    w2.met += 1
                    state.faith = w2
                    bumpMembers(d.faith, 6)
                    news(LS("{0}的心愿你办到了，信众更信你了", n), .good)
                } else {
                    let v = max(0, favor(d.faith) - 20)
                    w2.favor[d.faith] = v
                    w2.failed += 1
                    state.faith = w2
                    bumpMembers(d.faith, -8)
                    news(LS("你没理会{0}的请求，信众有了怨言", n), .warn)
                    if v < 15 { schism(d.faith) }
                }
            }
        } else if day >= w.nextDemandDay {
            newDemand()
        }
    }

    /// 教团分裂：一部分信众被对手拉走
    private mutating func schism(_ faith: String) {
        var w = faithWorld
        w.schism[faith] = state.dayInt + 60
        w.favor[faith] = 30
        state.faith = w
        let rivals = self.rivals.filter { $0.relation == .rival }
        guard var ops = state.operatives else { return }
        let n = faithDef(faith)?.name ?? LS("教团")
        var hit = 0
        for i in ops.indices where ops[i].faith == faith && (ops[i].status == .idle || ops[i].status == .mission) {
            ops[i].loyalty = max(0, ops[i].loyalty - 12)
            if !rivals.isEmpty && state.rng.chance(0.4) && ops[i].courtedBy == nil {
                ops[i].courtedBy = rivals[state.rng.int(rivals.count)].id
                ops[i].courtedDay = state.dayInt
            }
            hit += 1
        }
        state.operatives = ops
        news(LS("{0}内部分裂，有一派说你不配得到他们的帮助，{1} 个信众动摇了", n, hit), .bad)
    }

    // MARK: 征兆

    /// 背叛之前看得到的迹象。没在监视的人，你只能看到模糊的样子
    func signs(_ o: Operative) -> [String] {
        var out: [String] = []
        let watched = isWatched(o)
        switch o.status {
        case .arrested:
            out.append(LS("在审讯室里，压力很大"))
            if o.talked == true { out.append(LS("已经开口了")) }
            return out
        case .defected:
            if let r = o.defectedTo.flatMap({ rival($0) }) { out.append(LS("投靠了{0}", r.name)) } else { out.append(LS("向警方告了密")) }
            return out
        default: break
        }
        if o.turningDay != nil { out.append(watched ? LS("监视发现他准备离开，要尽快处理") : LS("最近很反常")) }
        if let r = o.courtedBy {
            if watched { out.append(LS("在和{0}的人接触", rival(r)?.name ?? LS("对手"))) }
            else if o.loyalty < 50 { out.append(LS("有人看到他和陌生人吃饭")) }
        }
        if o.loyalty < 50 { out.append(LS("汇报越来越少")) }
        if o.loyalty < 40 { out.append(LS("账目上有对不上的钱")) }
        if (o.ambition ?? 0) > 0.6 && tier(o) >= 3 { out.append(LS("最近常谈自己的前途")) }
        if let f = o.faith, inSchism(f) { out.append(LS("他的教团正在闹分裂")) }
        return out
    }

    // MARK: 应对

    func bonusCost(_ o: Operative) -> Double { max(1, (o.salary * Double(opDef.bonusDays ?? 15)).rounded()) }
    func watchCost(_ o: Operative) -> Double { (opDef.watchCost ?? 1.5) * Double(tier(o)) }
    func purgeCost(_ o: Operative) -> Double { max(2, (o.salary * 60).rounded()) }
    func rescueCost(_ o: Operative) -> Double { 4 + 4 * Double(tier(o)) }
    func winBackCost(_ o: Operative) -> Double { 6 * Double(tier(o)) + 4 }

    func canBonus(_ o: Operative) -> String? {
        if let d = o.lastBonusDay, state.dayInt - d < (opDef.bonusCooldown ?? 20) { return LS("刚分过红") }
        if state.cash < bonusCost(o) { return LS("资金不够") }
        return nil
    }

    func reassignTargets(_ o: Operative) -> [String] {
        let pool = Set(origins + state.safehouses.map(\.country)).subtracting([o.country])
        return pool.sorted { (cstate($0)?.penetration ?? 0) > (cstate($1)?.penetration ?? 0) }.prefix(6).map { $0 }
    }

    func canReassign(_ o: Operative) -> String? {
        if !opDef.specialty(o.specialty).canMove { return LS("官员和大人物离不开自己的地盘") }
        if o.status != .idle { return LS("{0}正在忙", o.codename) }
        if state.cash < (opDef.reassignCost ?? 2) { return LS("资金不够") }
        if reassignTargets(o).isEmpty { return LS("没有别的落脚点") }
        return nil
    }

    func winBackChance(_ o: Operative) -> Double {
        var p = 0.3 + 0.25 * (1 - (o.ambition ?? 0.3))
        if let f = o.faith { p += (favor(f) - 50) / 250 }
        p += 0.04 * Double(min(3, o.secrets ?? 0))
        return min(0.75, max(0.1, p))
    }

    func canWinBack(_ o: Operative) -> String? {
        guard o.status == .defected else { return nil }
        if let d = o.winBackDay, state.dayInt - d < 30 { return LS("{0} 天后才能再试", 30 - (state.dayInt - d)) }
        if let d = o.defectedDay, state.dayInt - d > 120 { return LS("离开太久，已经找不到人了") }
        if state.cash < winBackCost(o) { return LS("资金不够") }
        return nil
    }

    private mutating func withOp(_ id: Int, _ f: (inout Operative) -> Void) {
        guard var ops = state.operatives, let i = ops.firstIndex(where: { $0.id == id }) else { return }
        f(&ops[i])
        state.operatives = ops
    }

    private func op(_ id: Int) -> Operative? { operatives.first { $0.id == id } }

    mutating func bonus(_ id: Int) {
        guard let o = op(id), canBonus(o) == nil else { return }
        state.cash -= bonusCost(o)
        let day = state.dayInt
        withOp(id) {
            $0.loyalty = min(100, $0.loyalty + 10)
            $0.lastBonusDay = day
            if $0.loyalty >= 45 { $0.turningDay = nil }
        }
        news(LS("「{0}」拿到一笔分红", o.codename), .info)
    }

    mutating func reassign(_ id: Int, to country: String) {
        guard let o = op(id), canReassign(o) == nil else { return }
        state.cash -= opDef.reassignCost ?? 2
        withOp(id) {
            $0.country = country
            $0.loyalty = max(0, $0.loyalty - 4)
            $0.courtedBy = nil
            $0.courtedDay = nil
            $0.turningDay = nil
        }
        news(LS("「{0}」换到了{1}，对手的人找不到他了", o.codename, name(country)), .info)
    }

    mutating func watch(_ id: Int) {
        guard let o = op(id), state.cash >= watchCost(o) else { return }
        state.cash -= watchCost(o)
        let until = state.dayInt + (opDef.watchDays ?? 45)
        let noticed = state.rng.chance(0.12)
        withOp(id) {
            $0.watchedUntil = until
            if noticed { $0.loyalty = max(0, $0.loyalty - 8) }
        }
        news(noticed ? LS("「{0}」发现自己被监视了，很不高兴", o.codename) : LS("开始暗中留意「{0}」", o.codename), noticed ? .warn : .info)
    }

    /// 清除：给一笔封口费，让他永远离开这一行
    mutating func purge(_ id: Int) {
        guard let o = op(id), state.cash >= purgeCost(o) else { return }
        state.cash -= purgeCost(o)
        state.operatives = operatives.filter { $0.id != id }
        let t = Double(tier(o))
        state.enforcement = min(100, state.enforcement + 0.8 * t * difficulty.enforcementScale)
        if (o.secrets ?? 0) >= 3 && state.rng.chance(0.3) {
            addExposure(8)
            news(LS("「{0}」拿钱离开了，可他知道的太多，消息还是漏了一点", o.codename), .warn)
        } else {
            news(LS("「{0}」拿了封口费，从此离开了这一行", o.codename), .info)
        }
    }

    mutating func rescue(_ id: Int) {
        guard let o = op(id), o.status == .arrested, o.rescueTried != true, state.cash >= rescueCost(o) else { return }
        state.cash -= rescueCost(o)
        var p = 0.55
        if !idleOperatives(in: o.country, "lawyer").isEmpty { p += 0.15 }
        if isAlly(o.country) { p += 0.1 }
        if state.rng.chance(p) {
            withOp(id) {
                $0.status = .idle
                $0.releaseDay = nil
                $0.loyalty = min(100, $0.loyalty + 25)
                $0.secrets = ($0.secrets ?? 0) + 1
            }
            news(LS("你把「{0}」捞了出来，他说这辈子记着", o.codename), .good)
        } else {
            let today = state.dayInt
            withOp(id) {
                $0.rescueTried = true
                $0.releaseDay = ($0.releaseDay ?? today) + 10
            }
            state.enforcement = min(100, state.enforcement + 2 * difficulty.enforcementScale)
            news(LS("营救「{0}」没成功，看守更严了", o.codename), .bad)
        }
    }

    mutating func winBack(_ id: Int) {
        guard let o = op(id), o.status == .defected, canWinBack(o) == nil else { return }
        state.cash -= winBackCost(o)
        let day = state.dayInt
        if state.rng.chance(winBackChance(o)) {
            let from = o.defectedTo
            withOp(id) {
                $0.status = .idle
                $0.loyalty = 45
                $0.doubleAgent = true
                $0.courtedBy = nil
                $0.turningDay = nil
                $0.defectedTo = nil
            }
            if let r = from, rival(r) != nil {
                exposeRival(r, in: o.country)
                hitRival(r, in: o.country, by: 0.06, gain: 0.02)
                news(LS("「{0}」被你策反回来，还带回了{1}的底细", o.codename, rival(r)?.name ?? LS("对手")), .good)
            } else {
                news(LS("「{0}」被你策反回来了", o.codename), .good)
            }
        } else {
            withOp(id) { $0.winBackDay = day }
            news(LS("策反「{0}」没成功", o.codename), .warn)
        }
    }

    // MARK: 每天的忠诚变化

    /// 一个人今天的忠诚变化（不含随机事件）
    func loyaltyDrift(_ o: Operative, ops: [Operative]) -> Double {
        let s = opDef.specialty(o.specialty)
        let hunt = Double(state.agent.huntLevel)
        var down = opDef.loyaltyDecay + opDef.loyaltyPerHunt * hunt
        down *= max(0.3, 1 + effect("opLoyalty"))
        // 共同秘密让人更难离开
        down *= 1 - min(0.4, 0.08 * Double(o.secrets ?? 0))
        if o.faith == "ledger" { down *= 0.6 }
        var dl = -down
        // 工资和市场价比
        let fair = (opDef.salaryBase + opDef.salarySkill * o.skill) * (s.salaryMult ?? 1)
        dl += min(0.06, max(-0.06, (o.salary / max(0.001, fair) - 1) * 0.05))
        if state.cash < 0 { dl -= 0.5 }
        if state.agent.reputation > 50 { dl += 0.03 }
        // 野心
        var amb = o.ambition ?? 0.2
        if o.faith == "orbit" { amb *= 0.5 }
        if o.loyalty < 85 { dl -= 0.03 * amb }
        // 被收买
        if o.courtedBy != nil { dl -= 0.25 }
        // 信仰
        if let f = o.faith {
            dl += (favor(f) - 50) / 50 * 0.04
            let peers = ops.filter { $0.id != o.id && $0.faith == f && ($0.status == .idle || $0.status == .mission) }.count
            dl += 0.01 * Double(min(3, peers))
            if hasShrine(f, in: o.country) { dl += 0.03 }
            if inSchism(f) { dl -= 0.05 }
        }
        if o.doubleAgent == true { dl -= 0.02 }
        dl += stateFaithLoyalty(o)
        return dl
    }

    /// 在 operativesDaily 里，每个在职的人每天调用一次；返回 true 表示今天叛变了
    mutating func loyaltyTick(_ o: inout Operative, ops: [Operative]) -> Bool {
        let day = state.dayInt
        o.loyalty = min(100, max(0, o.loyalty + loyaltyDrift(o, ops: ops)))
        // 对手来挖人
        let open = self.rivals.filter { $0.relation == .rival }
        if o.courtedBy == nil, !open.isEmpty {
            var p = 0.0015 * (1 + 2 * (o.ambition ?? 0.2))
            if o.loyalty < 60 { p *= 2 }
            if tier(o) >= 3 { p *= 1.5 }
            if state.rng.chance(p) {
                let r = open[state.rng.int(open.count)]
                o.courtedBy = r.id
                o.courtedDay = day
                if isWatched(o) { news(LS("监视发现{0}在接触「{1}」", r.name, o.codename), .warn) }
            }
        }
        if let r = o.courtedBy, rival(r)?.relation != .rival || day - (o.courtedDay ?? day) > 35 {
            o.courtedBy = nil
            o.courtedDay = nil
        }
        // 到期没处理的背叛
        if let t = o.turningDay {
            if o.loyalty >= opDef.betrayBelow + 10 && o.courtedBy == nil { o.turningDay = nil }
            else if day >= t { return true }
            return false
        }
        var p = 0.0
        if o.loyalty < opDef.betrayBelow { p += (opDef.betrayBelow - o.loyalty) / 2500 }
        if o.courtedBy != nil && o.loyalty < 45 { p += 0.01 }
        if p > 0 && state.rng.chance(p) {
            if isWatched(o) {
                o.turningDay = day + 5
                news(LS("监视发现「{0}」准备离开，你还有 5 天", o.codename), .bad)
                return false
            }
            return true
        }
        return false
    }

    /// 被捕的人每天受审讯
    mutating func interrogationTick(_ o: inout Operative) {
        var down = 0.6
        if o.faith == "hush" { down *= 0.5 }
        o.loyalty = max(0, o.loyalty - down)
        guard o.talked != true else { return }
        if o.faith == "hush" && favor("hush") >= 60 { return }
        if o.loyalty < 30 && state.rng.chance(0.02) {
            o.talked = true
            let who = LS("「{0}」", o.codename)
            news(LS("{0}在审讯里开口了", who), .bad)
            betrayalDamage(o, joined: nil)
        }
    }

    // MARK: 背叛的后果

    /// 背叛：按这个人的分量决定伤害多大。返回投靠的对手（nil 是去找了警方）
    @discardableResult
    mutating func betrayalDamage(_ o: Operative, joined: String?) -> String? {
        let who = LS("「{0}」", o.codename)
        let ci = idx(o.country)
        let extra = Double(min(5, o.secrets ?? 0))
        if extra > 0 { addExposure(2 * extra) }
        switch o.specialty {
        case "cityOfficial", "governor", "minister":
            // 举报你的线路
            if let ci {
                bumpOversight(ci, .police, 1 + Double(tier(o)) / 2)
                bumpOversight(ci, .customs, 1 + Double(tier(o)) / 2)
                state.countries[ci].alert = min(100, state.countries[ci].alert + 25)
            }
            if let r = state.routes.filter({ $0.origin == o.country || $0.dest == o.country }).max(by: { $0.profit < $1.profit }) {
                state.routes.removeAll { $0.id == r.id }
                news(LS("{0}举报了你的线路：{1} → {2} 被查封", who, name(r.origin), name(r.dest)), .bad)
            } else {
                news(LS("{0}把你在{1}的生意交给了上面", who, name(o.country)), .bad)
            }
        case "techMogul":
            addExposure(25)
            news(LS("{0}把灯塔的数字足迹卖了出去，身份暴露度大涨", who), .bad)
        case "ceo":
            let take = min(max(0, state.cash) * 0.15, 80).rounded()
            state.cash -= take
            if let r = joined { boostRival(r, in: o.country, by: 0.15) }
            news(LS("{0}卷走了 {1}{2}", who, Money.format(take), joined.flatMap { rival($0)?.name }.map { LS("，带着客户投奔了{0}", $0) } ?? ""), .bad)
        case "president":
            if let ci {
                state.countries[ci].alert = 100
                for a in Agency.allCases { bumpOversight(ci, a, 2) }
                state.countries[ci].penetration = max(0, state.countries[ci].penetration - 0.2)
            }
            state.agent.allies.removeAll { $0 == o.country }
            state.enforcement = min(100, state.enforcement + 10 * difficulty.enforcementScale)
            news(LS("{0}翻脸了：{1}全国严打，你在那里的生意被连根拔起", who, name(o.country)), .bad)
        default:
            leakSafehouse(near: o.country, who: who)
            return nil
        }
        return joined
    }
}
