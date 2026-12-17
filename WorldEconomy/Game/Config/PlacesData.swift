import Foundation

// MARK: - 世界各地的城市、港口和机场
// 数据来自 Natural Earth（公有领域），用 scripts/places/build_places.py 生成。
// 约 1500 座 30 万人以上的城市和首都、1000 多个港口、800 多个机场。

struct PlaceDef: Identifiable, Hashable {
    enum Kind: String, Hashable { case city, port, airport }
    let id: Int
    let kind: Kind
    let name: String
    let country: String
    let point: GeoPoint
    /// 重要程度 0…1（越大越先显示）
    let importance: Double
    let capital: Bool
    let populationK: Int

    var kindName: String {
        switch kind {
        case .city: return capital ? LS("首都") : LS("城市")
        case .port: return LS("港口")
        case .airport: return LS("机场")
        }
    }

    var symbol: String {
        switch kind {
        case .city: return capital ? "star.fill" : "building.2.fill"
        case .port: return "ferry"
        case .airport: return "airplane.departure"
        }
    }
}

final class PlacesData {
    static let shared = PlacesData()

    let all: [PlaceDef]
    let byCountry: [String: [PlaceDef]]

    private init() {
        var out: [PlaceDef] = []
        if let url = gameResourceURL("places", "json"),
           let data = try? Data(contentsOf: url),
           let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            func rows(_ k: String) -> [[Any]] { (raw[k] as? [[Any]]) ?? [] }
            func num(_ v: Any) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
            for r in rows("cities") where r.count >= 6 {
                let pop = Int(num(r[4]))
                let cap = num(r[5]) > 0
                let imp = min(1, log10(max(300, Double(pop))) / 4.6 + (cap ? 0.15 : 0))
                out.append(PlaceDef(id: out.count, kind: .city, name: r[0] as? String ?? "", country: r[1] as? String ?? "",
                                    point: GeoPoint(lat: num(r[2]), lon: num(r[3])), importance: imp, capital: cap, populationK: pop))
            }
            for r in rows("ports") where r.count >= 5 {
                let rank = num(r[4])
                out.append(PlaceDef(id: out.count, kind: .port, name: r[0] as? String ?? "", country: r[1] as? String ?? "",
                                    point: GeoPoint(lat: num(r[2]), lon: num(r[3])), importance: max(0.1, 0.85 - rank * 0.07), capital: false, populationK: 0))
            }
            for r in rows("airports") where r.count >= 5 {
                let rank = num(r[4])
                out.append(PlaceDef(id: out.count, kind: .airport, name: r[0] as? String ?? "", country: r[1] as? String ?? "",
                                    point: GeoPoint(lat: num(r[2]), lon: num(r[3])), importance: max(0.1, 0.85 - rank * 0.07), capital: false, populationK: 0))
            }
        }
        all = out
        byCountry = Dictionary(grouping: out, by: \.country)
    }

    func count(_ country: String, _ kind: PlaceDef.Kind) -> Int {
        byCountry[country]?.filter { $0.kind == kind }.count ?? 0
    }

    /// 某个国家最大的几座城市
    func topCities(_ country: String, limit: Int = 3) -> [PlaceDef] {
        (byCountry[country] ?? []).filter { $0.kind == .city }.sorted { $0.populationK > $1.populationK }.prefix(limit).map { $0 }
    }
}
