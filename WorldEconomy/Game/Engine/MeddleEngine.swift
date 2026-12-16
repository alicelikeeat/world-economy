import Foundation

// MARK: - AI 旁观时适度介入（1.7）
// 旁观模式里玩家不能直接操控任何集团，但手里有少量「干预点」，随时间慢慢恢复。
// 花干预点可以：向某国举报一个集团、给一个集团送钱或送情报、在某国搞一次海关突袭、
// 让某国临时加税或减税。开局选介入程度：纯旁观 / 适度 / 较多。

/// 暗流自己的集团在干预目标里的 id
let meddleSelfID = "dc"

enum MeddleKind: String, Codable, CaseIterable, Identifiable {
    case report, fund, intel, raid, taxUp, taxDown
    var id: String { rawValue }

    var title: String {
        switch self {
        case .report: return "举报"
        case .fund: return "送一笔钱"
        case .intel: return "送情报"
        case .raid: return "海关突袭"
        case .taxUp: return "让一国加税"
        case .taxDown: return "让一国减税"
        }
    }

    var note: String {
        switch self {
        case .report: return "向一个国家举报某个集团：它在那里被查，份额掉一截"
        case .fund: return "悄悄给某个集团一笔钱，帮它撑过难关或加速扩张"
        case .intel: return "把一个国家的门路告诉某个集团，它在那里站稳脚跟"
        case .raid: return "让一个国家的海关突击检查，所有在那里的集团都受影响"
        case .taxUp: return "那个国家 60 天里进口关税加 8 个百分点"
        case .taxDown: return "那个国家 60 天里进口关税减 8 个百分点"
        }
    }

    var symbol: String {
        switch self {
        case .report: return "megaphone.fill"
        case .fund: return "banknote.fill"
        case .intel: return "doc.text.magnifyingglass"
        case .raid: return "shippingbox.and.arrow.backward.fill"
        case .taxUp: return "arrow.up.circle.fill"
        case .taxDown: return "arrow.down.circle.fill"
        }
    }

    var cost: Int {
        switch self {
        case .report, .intel, .taxUp, .taxDown: return 1
        case .fund, .raid: return 2
        }
    }

    /// 要不要选一个集团
    var needsGroup: Bool { self == .report || self == .fund || self == .intel }
    /// 要不要选一个国家
    var needsCountry: Bool { self != .fund }
}

/// 开局选的介入程度
enum MeddleLevel: Int, Codable, CaseIterable, Identifiable {
    case none = 0, light = 1, more = 2
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .none: return "纯旁观"
        case .light: return "适度"
        case .more: return "较多"
        }
    }
    var note: String {
        switch self {
        case .none: return "只看不插手"
        case .light: return "偶尔推一把"
        case .more: return "经常插手"
        }
    }
    var detail: String {
        switch self {
        case .none: return "只看不插手"
        case .light: return "最多 3 点，25 天回 1 点"
        case .more: return "最多 6 点，12 天回 1 点"
        }
    }
    var maxPoints: Double { [0, 3, 6][rawValue] }
    var startPoints: Double { [0, 2, 4][rawValue] }
    var daysPerPoint: Double { [0, 25, 12][rawValue] }

    /// 开局选项里的写法：meddle0 / meddle1 / meddle2
    var option: String { "meddle\(rawValue)" }
    static func from(options: [String]) -> MeddleLevel {
        for o in options where o.hasPrefix("meddle") {
            if let n = Int(o.dropFirst(6)), let l = MeddleLevel(rawValue: n) { return l }
        }
        return .light
    }
}

struct MeddleState: Codable, Hashable {
    var level: MeddleLevel
    var points: Double
    var used: Int = 0
    var log: [String] = []
}

extension GameEngine {

    var meddle: MeddleState? { state.meddle }
    var canMeddleAtAll: Bool { state.isSpectator && (state.meddle?.level ?? .none) != .none }

    mutating func setupMeddle(_ level: MeddleLevel) {
        state.meddle = MeddleState(level: level, points: level.startPoints)
    }

    /// 每天回一点点干预点
    mutating func meddleDaily() {
        guard state.isSpectator, var m = state.meddle, m.level != .none else { return }
        m.points = min(m.level.maxPoints, m.points + 1 / m.level.daysPerPoint)
        state.meddle = m
    }

    /// 干预前的检查：返回不能干预的原因
    func canMeddle(_ k: MeddleKind, group: String?, country: String?) -> String? {
        guard state.isSpectator else { return "只有 AI 旁观模式能干预" }
        guard let m = state.meddle, m.level != .none else { return "这局选的是纯旁观" }
        if state.outcome.isOver { return "这局已经结束了" }
        if m.points + 0.0001 < Double(k.cost) { return "干预点不够（要 \(k.cost) 点）" }
        if k.needsGroup {
            guard let g = group else { return "先选一个集团" }
            if g != meddleSelfID && !rivalsAlive.contains(where: { $0.id == g }) { return "这个集团已经不在了" }
        }
        if k.needsCountry {
            guard let c = country, idx(c) != nil else { return "先选一个国家" }
            if k == .report, let g = group {
                if g == meddleSelfID {
                    if let i = idx(c), state.countries[i].penetration < 0.02 { return "暗流在\(name(c))还没有生意" }
                } else if (rival(g)?.presence[c] ?? 0) < 0.02 {
                    return "\(rival(g)?.short ?? "它")在\(name(c))还没有生意"
                }
            }
        }
        return nil
    }

    func groupName(_ g: String) -> String { g == meddleSelfID ? "暗流" : (rival(g)?.name ?? g) }

    @discardableResult
    mutating func applyMeddle(_ k: MeddleKind, group: String?, country: String?) -> Bool {
        guard canMeddle(k, group: group, country: country) == nil, var m = state.meddle else { return false }
        m.points -= Double(k.cost)
        m.used += 1
        let c = country ?? ""
        let ci = idx(c)
        let cn = name(c)
        var line = ""

        switch k {
        case .report:
            guard let g = group, let ci else { return false }
            if g == meddleSelfID {
                state.countries[ci].alert = min(100, state.countries[ci].alert + 15)
                state.countries[ci].penetration = max(0, state.countries[ci].penetration - 0.04)
                bumpOversight(ci, .police, 0.8)
            } else {
                rivalUpdate(g) { r in
                    r.heat = min(100, r.heat + 18)
                    r.presence[c] = max(0, (r.presence[c] ?? 0) - 0.10)
                    r.lastMove = "在\(cn)被人举报"
                }
                shockStock(g, -0.05)
            }
            line = "你匿名向\(name(c))举报了\(groupName(g))"

        case .fund:
            guard let g = group else { return false }
            if g == meddleSelfID {
                let amt = max(15, (netWorth * 0.08).rounded())
                state.cash += amt
                line = "你悄悄给暗流送去 \(Money.format(amt))"
            } else if let r = rival(g) {
                let amt = max(15, (rivalValuation(r) * 0.12).rounded())
                rivalUpdate(g) { $0.cash += amt; $0.lastMove = "收到一笔来路不明的钱" }
                line = "你悄悄给\(r.name)送去 \(Money.format(amt))"
            }

        case .intel:
            guard let g = group, let ci else { return false }
            if g == meddleSelfID {
                state.countries[ci].penetration = min(1, state.countries[ci].penetration + 0.06)
                state.countries[ci].alert = max(0, state.countries[ci].alert - 5)
            } else {
                boostRival(g, in: c, by: 0.08)
                rivalUpdate(g) { $0.lastMove = "摸清了\(cn)的门路" }
            }
            line = "你把\(name(c))的门路告诉了\(groupName(g))"

        case .raid:
            guard let ci else { return false }
            bumpOversight(ci, .customs, 1.5)
            state.countries[ci].alert = min(100, state.countries[ci].alert + 10)
            if state.countries[ci].penetration > 0.02 {
                state.countries[ci].penetration = max(0, state.countries[ci].penetration - 0.03)
            }
            for r in rivalsIn(c) {
                rivalUpdate(r.id) { x in
                    x.heat = min(100, x.heat + 8)
                    x.presence[c] = (x.presence[c] ?? 0) * 0.85
                }
            }
            line = "\(name(c))海关突然大查，所有在那里的集团都挨了一刀"

        case .taxUp, .taxDown:
            let up = k == .taxUp
            state.effects.append(ActiveEffect(id: state.nextID, kind: "tariffHike", endsDay: state.day + 60, target: c,
                                              value: up ? 8 : -8, title: "\(name(c))\(up ? "临时加税" : "临时减税")"))
            state.nextID += 1
            for r in rivalsIn(c) {
                rivalUpdate(r.id) { x in
                    let p = x.presence[c] ?? 0
                    x.presence[c] = up ? p * 0.95 : min(1, p + 0.02)
                }
            }
            line = "\(name(c))\(up ? "宣布加征" : "宣布下调")进口关税 8 个百分点，60 天"
        }

        m.log.append("第 \(state.dayInt) 天：\(line)")
        if m.log.count > 30 { m.log.removeFirst(m.log.count - 30) }
        state.meddle = m
        news("【你的干预】\(line)", .info)
        return true
    }
}
