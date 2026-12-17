import Foundation

// MARK: - 1.6 扩展配置
// 分层关税（国、省、市）、过路费和运河费、腐败程度、护航、海盗、战区、地方势力、
// 政府合作、违禁品与全球通缉、外星贸易、开局选项和成就。都在 game_config.json 的 expansion 里。

struct TierTaxDef: Codable, Hashable {
    let provinceBase: Double
    let provinceSpread: Double
    let cityBase: Double
    let citySpread: Double
    let federalProvinceBonus: Double
    let federal: [String]
    let freePorts: [String]
    let roadFeePerTransit: Double
    let roadFeePer1000Km: Double
    let airportFee: Double
    let canalFees: [String: Double]
}

struct CorruptionDef: Codable, Hashable {
    let scores: [String: Double]
    let seizureCut: Double
    let informalFee: Double
    let bribeBase: Double
    let bribeDays: Int
    let bribeSeizure: Double
    let stingMax: Double
    let stingEnforcement: Double
    let stingAlert: Double
    let easeDiscount: Int
}

struct EscortDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let text: String
    let modes: [TransportMode]
    let costShare: Double
    let lossCut: Double
    let seizureCut: Double
    let alert: Double
}

struct PiracyDef: Codable, Hashable {
    let chokepoints: [String: Double]
    let regions: [String: Double]
    let lossShare: Double
}

struct WarZoneDef: Codable, Hashable {
    let minDay: Int
    let chancePerDay: Double
    let minDays: Int
    let maxDays: Int
    let priceMult: Double
    let lossChance: Double
    let seizureMult: Double
    let maxActive: Int
    let names: [String]
}

struct LocalPowerDef: Codable, Hashable {
    let cost: Double
    let days: Int
    let seizureCut: Double
    let lossCut: Double
    let chaseCut: Double
    let exposeChancePerDay: Double
    let exposeEnforcement: Double
    let exposeAlert: Double
    let names: [String]
}

struct GovDealDef: Codable, Hashable {
    let cost: Double
    let influence: Double
    let days: Int
    let taxCut: Double
    let spreadBoost: Double
    let maxSmuggleShare: Double
    let betrayChance: Double
    let betrayAlert: Double
    let agencies: [String]
}

struct ContrabandDef: Codable, Hashable {
    let goodID: String
    let seizureEnforcement: Double
    let wantedEnforcementPerDay: Double
    let economyHarm: Double
    let harmDays: Int
    let reputationLoss: Double
    let alertAll: Double
    let deliveryEnforcement: Double
    let wantedHuntFloor: Int
    let wantedShrinkMult: Double
    let liftAfterDays: Int
    let liftBelowEnforcement: Double
    let unlockInfluence: Double
}

struct AlienBoonDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let text: String
    let effect: String
    let value: Double
}

struct AlienDef: Codable, Hashable {
    let minDay: Int
    let chancePerDay: Double
    let stationName: String
    let lat: Double
    let lon: Double
    let shipCost: Double
    let shipDays: Int
    let minTrust: Double
    let boons: [AlienBoonDef]
    var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }
}

struct StartOptionDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let text: String
    let from: String
}

struct AchievementDef: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let category: String      // empire / shadow / economy / hero / legend
    let tier: String          // bronze / silver / gold
    var hidden: Bool? = nil
    let text: String
    var reward: String? = nil // start:<选项> / title

    var isHidden: Bool { hidden == true }

    static let categories = ["empire", "shadow", "economy", "hero", "legend"]
    static func categoryName(_ c: String) -> String {
        switch c {
        case "empire": return LS("帝国")
        case "shadow": return LS("暗影")
        case "economy": return LS("经济")
        case "hero": return LS("英雄")
        case "legend": return LS("传说")
        default: return c
        }
    }
    static func categorySymbol(_ c: String) -> String {
        switch c {
        case "empire": return "crown.fill"
        case "shadow": return "moon.stars.fill"
        case "economy": return "chart.line.uptrend.xyaxis"
        case "hero": return "heart.fill"
        case "legend": return "sparkles"
        default: return "star.fill"
        }
    }
    var tierName: String {
        switch tier {
        case "gold": return LS("金")
        case "silver": return LS("银")
        default: return LS("铜")
        }
    }
}

struct ExpansionConfig: Codable, Hashable {
    let tiers: TierTaxDef
    let corruption: CorruptionDef
    let escorts: [EscortDef]
    let piracy: PiracyDef
    let warZone: WarZoneDef
    let localPower: LocalPowerDef
    let govDeal: GovDealDef
    let contraband: ContrabandDef
    let alien: AlienDef
    let startOptions: [StartOptionDef]
    let achievements: [AchievementDef]

    func escort(_ id: String?) -> EscortDef? { id.flatMap { i in escorts.first { $0.id == i } } }
    func achievement(_ id: String) -> AchievementDef? { achievements.first { $0.id == id } }
    func startOption(_ id: String) -> StartOptionDef? { startOptions.first { $0.id == id } }
    func boon(_ id: String) -> AlienBoonDef? { alien.boons.first { $0.id == id } }
}
