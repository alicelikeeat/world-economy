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
        let tag = cityTagEffect(country, key)
        guard one != 0 else { return tag }
        return (one > 0 ? min(sum, one * 2) : max(sum, one * 2)) + tag
    }

    func facilityCost(_ kind: String) -> Double {
        let base = cfg.business.facility(kind)?.cost ?? 10
        let n = Double(facilities.filter { $0.kind == kind }.count)
        return (base * (1 + 0.2 * n)).rounded()
    }

    /// 1.10：价格跟着城市房价走
    func facilityCost(_ kind: String, city: String, country: String) -> Double {
        (facilityCost(kind) * rentMult(city, country)).rounded()
    }

    func canBuildFacility(_ kind: String, country: String, city: String) -> String? {
        guard let f = cfg.business.facility(kind) else { return LS("没有这种设施") }
        if f.needsPort == true {
            if def(country)?.port == nil { return LS("这个国家没有港口") }
            if let p = self.city(city, in: country), !p.port { return LS("{0}不靠港口", city) }
        }
        if kind == "estate", let p = self.city(city, in: country), p.size < (citiesDef?.estateMinSize ?? 3) {
            return LS("{0}太小，盖不了楼盘", city)
        }
        if facilities.contains(where: { $0.kind == kind && $0.country == country && $0.city == city }) { return LS("{0}已经有{1}了", city, f.name) }
        let p = cstate(country)?.penetration ?? 0
        if country != state.hq && p < cfg.safehouse.minPenetration {
            return LS("渗透率到 {0}% 才能在这里落脚", Int(cfg.safehouse.minPenetration * 100))
        }
        if (cstate(country)?.alert ?? 0) >= 80 { return LS("这里正在全面封锁") }
        if state.cash < facilityCost(kind, city: city, country: country) { return LS("资金不够") }
        return nil
    }

    @discardableResult
    mutating func buildFacility(_ kind: String, country: String, city: String) -> Bool {
        guard canBuildFacility(kind, country: country, city: city) == nil, let f = cfg.business.facility(kind) else { return false }
        state.cash -= facilityCost(kind, city: city, country: country)
        let listed: GeoPoint? = safehouseCities(country).first(where: { $0.name == city })?.point
        let anyCity: GeoPoint? = (PlacesData.shared.byCountry[country] ?? []).first(where: { $0.kind == .city && $0.name == city })?.point
        let base: GeoPoint = listed ?? anyCity ?? def(country)?.labelPoint ?? GeoPoint(lat: 0, lon: 0)
        // 1.10：同城的建筑分开摆，每样都有自己的标记
        let sameCity = facilities.filter { $0.country == country && $0.city == city }.count + houses(inCity: city, country: country).count
        let ang = Double(sameCity) * 1.257 + state.rng.double() * 0.5, km = 3 + Double(sameCity % 3) * 2.2 + state.rng.double() * 1.5
        let p = GeoPoint(lat: base.lat + km / 111 * sin(ang), lon: base.lon + km / (111 * max(0.2, cos(base.lat * .pi / 180))) * cos(ang))
        state.facilities = facilities + [Facility(id: state.nextID, kind: kind, country: country, city: city, point: p, builtDay: state.dayInt)]
        state.nextID += 1
        news(LS("你在{0}{1}开了一处{2}", name(country), city, f.name), .good)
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
            let mult = f.kind == "estate" ? estateIncomeMult(f.city, f.country) : 1
            state.cash += (d.effects["passive"] ?? 0) * mult
        }
        // 全面封锁的国家，设施可能被查抄
        var lost: [Facility] = []
        for f in facilities {
            guard let c = cstate(f.country), c.alert >= 85 else { continue }
            // 1.10：警力强的城市更容易被抄，腐败的城市能打点过去
            let p = self.city(f.city, in: f.country)
            let cityRisk = p.map { max(0.4, 0.6 + $0.police * 0.8 - $0.corruption * 0.4) } ?? 1
            if state.rng.chance(0.004 * difficulty.enforcementScale * cityRisk) { lost.append(f) }
        }
        for f in lost {
            removeFacility(f.id)
            news(LS("{0}查抄了你在{1}的{2}", name(f.country), f.city, cfg.business.facility(f.kind)?.name ?? LS("设施")), .bad)
        }
    }
}
