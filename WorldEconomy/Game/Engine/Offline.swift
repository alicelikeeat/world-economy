import Foundation

// MARK: - 1.19 离线收益
// 游戏关着的时候不在后台算（省电、不发热）。AI 代管开着时离开，回来时按最近 30 天身家平均每天涨多少的一半，
// 一次补上离开这段时间的收益。离开 1 小时算 2 天，最多算 30 天，十分钟以内不算。

struct OfflineReport: Equatable {
    var minutes: Int
    var days: Double
    var amount: Double
}

enum OfflineRules {
    static let key = "darkcurrent.offlineEarnings"
    /// 默认开着
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    static let minSeconds = 600.0
    static let secondsPerDay = 1800.0
    static let maxDays = 30.0
    static let efficiency = 0.5
    /// 攒满要多久（秒）
    static var fullAfter: Double { maxDays * secondsPerDay }
}

extension GameEngine {

    /// 每天记一笔身家，只留 30 天
    mutating func markWorth() {
        var m = state.worthMarks ?? []
        m.append(netWorth)
        if m.count > 30 { m.removeFirst(m.count - 30) }
        state.worthMarks = m
    }

    /// 最近每天平均涨多少（跌了就算 0）
    var offlineDailyRate: Double {
        guard let m = state.worthMarks, m.count >= 5, let a = m.first, let b = m.last else { return 0 }
        return max(0, (b - a) / Double(m.count - 1))
    }

    var canEarnOffline: Bool { isAutoManaged && !state.isSpectator && !state.outcome.isOver }

    /// 回到游戏时结算；now 是现在的时间（秒，1970 年起）
    mutating func settleOffline(now: Double, enabled: Bool) -> OfflineReport? {
        guard let left = state.leftAt else { return nil }
        state.leftAt = nil
        let gone = now - left
        guard enabled, canEarnOffline, gone >= OfflineRules.minSeconds else { return nil }
        let days = min(OfflineRules.maxDays, gone / OfflineRules.secondsPerDay)
        let amount = (offlineDailyRate * days * OfflineRules.efficiency).rounded()
        guard amount >= 1 else { return nil }
        state.cash += amount
        state.totalRevenue += amount
        news(LS("你离开的这段时间，AI 代管替你赚了 {0}（按最近每天平均收益的一半、{1} 天估算）", Money.format(amount), Int(days.rounded())), .good)
        return OfflineReport(minutes: Int(gone / 60), days: days, amount: amount)
    }
}
