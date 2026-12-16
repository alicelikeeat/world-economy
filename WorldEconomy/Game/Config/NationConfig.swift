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

    func method(_ id: String) -> NationMethodDef { methods.first { $0.id == id } ?? methods[0] }
    func law(_ id: String) -> NationLawDef? { laws.first { $0.id == id } }
    func unit(_ id: String) -> NationUnitDef? { units.first { $0.id == id } }
    func conflict(_ id: String) -> NationConflictDef { conflicts.first { $0.id == id } ?? conflicts[0] }
}
