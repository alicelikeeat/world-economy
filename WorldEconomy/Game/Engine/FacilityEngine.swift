import Foundation

// MARK: - 城市设施：货仓、掩护公司、码头仓位、车队站
// 和安全屋一样落在具体城市里，每座城市每种设施最多一处。效果按国家累加，有上限。

struct Facility: Codable, Hashable, Identifiable {
    var id: Int
    var kind: String
    var country: String
    var city: String
    var point: GeoPoint
    var builtDay: Int
}

extension GameEngine {

    var facilities: [Facility] { state.facilities ?? [] }
    func facilities(in country: String) -> [Facility] { facilities.filter { $0.country == country } }

    /// 某国所有设施某项效果的总和（每项最多叠到 2 倍单个效果）
    func facilityEffect(_ country: String, _ key: String) -> Double {
        var sum = 0.0, one = 0.0
        for f in facilities where f.country == country {
            if let v = cfg.business.facility(f.kind)?.effects[key] { sum += v; one = v }
        }
        guard one != 0 else { return 0 }
        return one > 0 ? min(sum, one * 2) : max(sum, one * 2)
    }

    func facilityCost(_ kind: String) -> Double {
        let base = cfg.business.facility(kind)?.cost ?? 10
        let n = Double(facilities.filter { $0.kind == kind }.count)
        return (base * (1 + 0.2 * n)).rounded()
    }

    func canBuildFacility(_ kind: String, country: String, city: String) -> String? {
        guard let f = cfg.business.facility(kind) else { return "没有这种设施" }
        if f.needsPort == true && def(country)?.port == nil { return "这个国家没有港口" }
        if facilities.contains(where: { $0.kind == kind && $0.country == country && $0.city == city }) { return "\(city)已经有\(f.name)了" }
        let p = cstate(country)?.penetration ?? 0
        if country != state.hq && p < cfg.safehouse.minPenetration {
            return "渗透率到 \(Int(cfg.safehouse.minPenetration * 100))% 才能在这里落脚"
        }
        if (cstate(country)?.alert ?? 0) >= 80 { return "这里正在全面封锁" }
        if state.cash < facilityCost(kind) { return "资金不够" }
        return nil
    }

    @discardableResult
    mutating func buildFacility(_ kind: String, country: String, city: String) -> Bool {
        guard canBuildFacility(kind, country: country, city: city) == nil, let f = cfg.business.facility(kind) else { return false }
        state.cash -= facilityCost(kind)
        let base = safehouseCities(country).first { $0.name == city }?.point ?? def(country)?.labelPoint ?? GeoPoint(lat: 0, lon: 0)
        let ang = state.rng.double() * 6.28, km = 4 + state.rng.double() * 6
        let p = GeoPoint(lat: base.lat + km / 111 * sin(ang), lon: base.lon + km / (111 * max(0.2, cos(base.lat * .pi / 180))) * cos(ang))
        state.facilities = facilities + [Facility(id: state.nextID, kind: kind, country: country, city: city, point: p, builtDay: state.dayInt)]
        state.nextID += 1
        news("你在\(name(country))\(city)开了一处\(f.name)", .good)
        return true
    }

    mutating func removeFacility(_ id: Int) {
        state.facilities = facilities.filter { $0.id != id }
    }

    mutating func facilitiesDaily() {
        guard !facilities.isEmpty else { return }
        for f in facilities {
            guard let d = cfg.business.facility(f.kind) else { continue }
            state.cash -= d.upkeep
            state.cash += d.effects["passive"] ?? 0
        }
        // 全面封锁的国家，设施可能被查抄
        var lost: [Facility] = []
        for f in facilities {
            guard let c = cstate(f.country), c.alert >= 85 else { continue }
            if state.rng.chance(0.004 * difficulty.enforcementScale) { lost.append(f) }
        }
        for f in lost {
            removeFacility(f.id)
            news("\(name(f.country))查抄了你在\(f.city)的\(cfg.business.facility(f.kind)?.name ?? "设施")", .bad)
        }
    }
}
