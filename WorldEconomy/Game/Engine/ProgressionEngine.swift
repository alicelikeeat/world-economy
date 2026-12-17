import Foundation

// MARK: - 技能升级（1.8）
// 每个升级买下来是 1 级，大多数能一路升到 5 级，每级效果再加三成。
// 每条升级树另有「专精」，没有上限：每级让这条树的效果再强 3%，花费越来越高。

extension GameEngine {
    /// 开关一类的效果，不随等级放大
    static let flatKeys: Set<String> = ["unlockGood", "backupHQ", "noSmuggling", "landSpill", "airSeed", "license"]
    /// 负数越大越好的效果，合计有下限
    static let cappedKeys: Set<String> = ["seizure", "landSeizure", "tripCost", "alertGain", "oversightGain", "legalTariff", "opLoyalty"]

    func level(_ u: UpgradeDef) -> Int { has(u.id) ? (state.upgradeLevels?[u.id] ?? 1) : 0 }
    func maxLevel(_ u: UpgradeDef) -> Int {
        if let m = u.maxLevel { return m }
        return u.effects.keys.allSatisfy { GameEngine.flatKeys.contains($0) } ? 1 : 5
    }
    func masteryLevel(_ tree: String) -> Int { state.mastery?[tree] ?? 0 }

    func upgradeScale(_ u: UpgradeDef, _ key: String) -> Double {
        if GameEngine.flatKeys.contains(key) { return 1 }
        let lv = Double(max(1, state.upgradeLevels?[u.id] ?? 1))
        return (1 + 0.3 * (lv - 1)) * (1 + 0.03 * Double(masteryLevel(u.tree)))
    }

    /// 升到下一级要多少影响力
    func levelUpCost(_ u: UpgradeDef) -> Int {
        let next = Double(level(u) + 1)
        return Int((Double(u.cost) * (0.5 + 0.5 * next)).rounded(.up))
    }

    func canLevelUp(_ u: UpgradeDef) -> String? {
        if !has(u.id) { return LS("还没买") }
        if level(u) >= maxLevel(u) { return LS("已经满级") }
        if state.influence < Double(levelUpCost(u)) { return LS("影响力不够") }
        return nil
    }

    @discardableResult
    mutating func levelUp(_ id: String) -> Bool {
        guard let u = cfg.upgrade(id), canLevelUp(u) == nil else { return false }
        state.influence -= Double(levelUpCost(u))
        var lv = state.upgradeLevels ?? [:]
        lv[id] = level(u) + 1
        state.upgradeLevels = lv
        news(LS("升级：{0} 升到 {1} 级", u.name, lv[id] ?? 1), .good)
        return true
    }

    func ownedInTree(_ tree: String) -> Int { cfg.upgrades.filter { $0.tree == tree && has($0.id) }.count }
    func masteryCost(_ tree: String) -> Int { 6 + 3 * masteryLevel(tree) }

    func canMaster(_ tree: String) -> String? {
        if ownedInTree(tree) < 3 { return LS("这条树先买满 3 个升级") }
        if state.influence < Double(masteryCost(tree)) { return LS("影响力不够") }
        return nil
    }

    @discardableResult
    mutating func master(_ tree: String) -> Bool {
        guard canMaster(tree) == nil else { return false }
        state.influence -= Double(masteryCost(tree))
        var m = state.mastery ?? [:]
        m[tree] = masteryLevel(tree) + 1
        state.mastery = m
        news(LS("{0}专精升到 {1} 级", UpgradeDef.treeName(tree), m[tree] ?? 1), .good)
        return true
    }
}
