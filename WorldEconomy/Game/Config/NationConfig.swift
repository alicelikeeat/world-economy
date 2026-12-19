import Foundation

// MARK: - 1.9 建国：配置

struct NationMethodDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let desc: String
    let costShare: Double
    let minCost: Double
    let enforcement: Double
    let support: Double
    let legitimacy: Double
    let leverage: Double
    let radiusKm: Double
    var chance: Double? = nil
}

struct SeasteadSpot: Codable, Hashable {
    let name: String
    let lat: Double
    let lon: Double
    var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }
}

struct NationLawDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let cost: Double
    let desc: String
    let effects: [String: Double]
}

struct NationUnitDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let cost: Double
    let upkeep: Double
    let power: Double
    let desc: String
    let effects: [String: Double]
}

struct NationConflictDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let stake: Double
    let foePower: Double
    let text: String
}

struct RivalNationDef: Codable, Hashable {
    let minShare: Double
    let minCash: Double
    let maxHeat: Double
    let chance: Double
    let plotDays: Int
    let blockCost: Double
}

struct StateFaithDef: Codable, Hashable {
    let support: Double
    let loyalty: Double
    let favor: Double
    let opposeFavor: Double
    let changeSupport: Double
    let changeFavor: Double
}

struct NationDef: Codable, Hashable {
    let minPenetration: Double
    let minSafehouses: Int
    let netWorthShare: Double
    let recognizeWin: Int
    let names: [String]
    let methods: [NationMethodDef]
    let seasteads: [SeasteadSpot]
    let laws: [NationLawDef]
    let units: [NationUnitDef]
    let maxUnits: Int
    let conscriptMult: Double
    let conscriptSupport: Double
    let mercMult: Double
    let passportFee: Double
    let passportCooldown: Int
    let passportBlacklist: Int
    let lobbyCost: Double
    let lobbyCooldown: Int
    let conflictEvery: [Int]
    let conflicts: [NationConflictDef]
    let rival: RivalNationDef
    let stateFaith: StateFaithDef
    /// 1.18 国家经营
    var econ: NationEconDef? = nil

    func method(_ id: String) -> NationMethodDef { methods.first { $0.id == id } ?? methods[0] }
    func law(_ id: String) -> NationLawDef? { laws.first { $0.id == id } }
    func unit(_ id: String) -> NationUnitDef? { units.first { $0.id == id } }
    func conflict(_ id: String) -> NationConflictDef { conflicts.first { $0.id == id } ?? conflicts[0] }
}

// MARK: - 1.9 AI 强度

struct AILevelDef: Codable, Hashable, Identifiable {
    let level: Int
    let name: String
    let symbol: String
    let note: String
    let income: Double
    let growth: Double
    let expand: Double
    let action: Double
    let smart: Double      // 做出聪明选择的概率：挑大市场、打领头的、风头紧时收手
    let heat: Double
    let nation: Double
    let pilotSkip: Double  // 旁观时暗流 AI 发呆的概率
    var id: Int { level }
}

struct AILevelsDef: Codable, Hashable {
    let defaults: [String: Int]
    let levels: [AILevelDef]
    let rubberLeader: Double
    let rubberLast: Double
    let surge: Double

    func level(_ n: Int) -> AILevelDef { levels.first { $0.level == n } ?? levels[min(max(0, n - 1), levels.count - 1)] }
}

// MARK: - 1.18 国家经营

struct NationBudgetDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let desc: String
}

struct NationLevelDef: Codable, Hashable {
    let name: String
    let mult: Double
}

struct NationParkDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let desc: String
    let cost: Double
    let upkeep: Double
    let income: Double
    let maxLevel: Int
    let research: Double
    var law: String? = nil
}

struct NationEconDef: Codable, Hashable {
    let budget: [NationBudgetDef]
    let levels: [NationLevelDef]
    let budgetBase: Double
    let population: [String: Double]
    let residentTax: Double
    let popGrowth: Double
    let firmFee: Double
    let firmCap: Int
    let seigniorage: Double
    let researchPerDay: Double
    let parks: [NationParkDef]
    let maxParks: Int
    /// 按评级（0 = D … 9 = AAA）的年利率和最多能借几年的收入
    let rates: [Double]
    let debtCap: [Double]
    let defaultPenalty: Double
    let bondAmounts: [Double]
    let bondTerms: [Int]
    let pegReserves: Double
    let printInflation: Double
    let pegBreakInflation: Double
    let inflationDecay: Double
    let distressDays: Int
    let refoundCooldown: Int
    let voteCooldown: Int
    let reformCost: Double
    let aiTariff: [String: Double]
}
