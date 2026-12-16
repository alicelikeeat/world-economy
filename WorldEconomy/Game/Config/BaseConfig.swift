import Foundation

// MARK: - 1.12 基地和头目的配置

struct BaseContactKind: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let text: String
}

struct BaseStanceDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let text: String
    /// 隔几天行动一次
    let actEvery: Int
    /// 每次行动加多少热度，每天降多少
    let heatPerAct: Double
    let heatDecay: Double
    /// 收入倍数
    let income: Double
}

struct BaseCutDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    /// 你拿走的分成
    let share: Double
    /// 每天对头目忠诚的影响
    let loyalty: Double
}

struct BasesDef: Codable, Hashable {
    /// 基地数量上限：起步几个，渗透过三成的国家每多几个加一个，最多几个
    let cap: Int
    let capPerCountries: Int
    let capMax: Int
    /// 升到第 1…5 级要花的钱（第 1 级是从安全屋改建）
    let upgradeCost: [Double]
    /// 每级最多几个人脉
    let contacts: [Int]
    /// 每级金库上限
    let treasuryCap: [Double]
    /// 每级每天的基础收入（百万美元），再乘头目的经营能力和当地渗透
    let incomePerLevel: Double
    let stances: [BaseStanceDef]
    let cuts: [BaseCutDef]
    let contactKinds: [BaseContactKind]
    let expandCost: Double
    let expandPen: Double
    let contactCost: Double
    let candidateCost: Double
    let candidateCount: Int
    /// 热度超过这个数就可能被抓，每多一点热度每天的概率
    let arrestHeat: Double
    let arrestRate: Double
    /// 忠诚低于这个数可能叛变
    let defectLoyalty: Double
    let turfChance: Double
    let bonusCost: Double
    let bonusLoyalty: Double
    let bonusCooldown: Int
    /// AI 商会：最多几个基地，隔几天建一个，每级每天让份额涨多少
    let rivalMax: Int
    let rivalEvery: Int
    let rivalGrowth: Double
    let bossNames: [String]

    func stance(_ id: String) -> BaseStanceDef { stances.first { $0.id == id } ?? stances[0] }
    func cut(_ id: String) -> BaseCutDef { cuts.first { $0.id == id } ?? cuts[0] }
    func contact(_ id: String) -> BaseContactKind? { contactKinds.first { $0.id == id } }
    func cost(toLevel l: Int) -> Double { upgradeCost[max(0, min(upgradeCost.count - 1, l - 1))] }
    func maxContacts(_ l: Int) -> Int { contacts[max(0, min(contacts.count - 1, l - 1))] }
    func cap(_ l: Int) -> Double { treasuryCap[max(0, min(treasuryCap.count - 1, l - 1))] }
}
