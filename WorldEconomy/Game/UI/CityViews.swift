import SwiftUI

// MARK: - 1.10：城市标签和城市详情

/// 国旗 emoji（用国家代码拼出来）
enum Flags {
    private static let iso2: [String: String] = [
        "USA": "US", "CHN": "CN", "JPN": "JP", "DEU": "DE", "IND": "IN", "GBR": "GB", "FRA": "FR", "ITA": "IT", "BRA": "BR", "CAN": "CA",
        "RUS": "RU", "KOR": "KR", "AUS": "AU", "ESP": "ES", "MEX": "MX", "IDN": "ID", "NLD": "NL", "SAU": "SA", "TUR": "TR", "CHE": "CH",
        "POL": "PL", "THA": "TH", "BEL": "BE", "SWE": "SE", "VEN": "VE", "IRN": "IR", "NGA": "NG", "ARG": "AR", "AUT": "AT", "ARE": "AE",
        "NOR": "NO", "ISR": "IL", "IRL": "IE", "PHL": "PH", "SGP": "SG", "HKG": "HK", "MYS": "MY", "ZAF": "ZA", "DNK": "DK", "COL": "CO",
        "EGY": "EG", "BGD": "BD", "CHL": "CL", "PAK": "PK", "FIN": "FI", "VNM": "VN", "CZE": "CZ", "ROU": "RO", "PRT": "PT", "IRQ": "IQ",
        "PER": "PE", "GRC": "GR", "NZL": "NZ", "KAZ": "KZ", "QAT": "QA", "DZA": "DZ", "HUN": "HU", "UKR": "UA", "KWT": "KW", "MAR": "MA",
        "ECU": "EC", "SVK": "SK", "CUB": "CU", "SYR": "SY", "ETH": "ET", "KEN": "KE", "DOM": "DO", "AGO": "AO", "LKA": "LK", "GTM": "GT",
        "OMN": "OM", "MMR": "MM", "LUX": "LU", "BGR": "BG", "GHA": "GH", "PAN": "PA", "TZA": "TZ", "BLR": "BY", "CRI": "CR", "HRV": "HR",
        "CIV": "CI", "UZB": "UZ", "URY": "UY", "LTU": "LT", "SVN": "SI", "MAC": "MO", "LBY": "LY", "LBN": "LB", "SRB": "RS", "COD": "CD",
        "AZE": "AZ", "JOR": "JO", "BOL": "BO", "TKM": "TM", "CMR": "CM", "TUN": "TN", "BHR": "BH", "PRY": "PY", "UGA": "UG", "LVA": "LV",
        "EST": "EE", "NPL": "NP", "SDN": "SD", "KHM": "KH", "SLV": "SV", "HND": "HN", "CYP": "CY", "PNG": "PG", "TTO": "TT", "ISL": "IS",
        "SEN": "SN", "ZMB": "ZM", "YEM": "YE", "ZWE": "ZW", "BIH": "BA", "AFG": "AF", "BWA": "BW", "LAO": "LA", "GEO": "GE", "MLI": "ML",
        "GAB": "GA", "JAM": "JM", "BFA": "BF", "MOZ": "MZ", "ALB": "AL", "MLT": "MT", "BEN": "BJ", "HTI": "HT", "MDG": "MG", "MUS": "MU",
        "MNG": "MN", "ARM": "AM", "BRN": "BN", "NER": "NE", "MKD": "MK", "NIC": "NI", "NAM": "NA", "GIN": "GN", "COG": "CG", "TCD": "TD",
        "RWA": "RW", "KGZ": "KG", "TJK": "TJ", "MWI": "MW", "MRT": "MR", "FJI": "FJ", "TGO": "TG", "SOM": "SO", "SLE": "SL", "DJI": "DJ",
        "LBR": "LR", "BDI": "BI", "CAF": "CF", "ERI": "ER",
    ]

    static func emoji(_ iso3: String) -> String {
        guard let two = iso2[iso3] else { return "🏳️" }
        var s = ""
        for u in two.unicodeScalars {
            if let f = UnicodeScalar(127397 + u.value) { s.unicodeScalars.append(f) }
        }
        return s
    }
}

/// 地图上点中的地方：一座城市，或者港口、机场、你的建筑
struct PlaceRef: Hashable {
    let name: String
    let country: String
    /// 城市、港口、机场的叫法；你的建筑写所在城市
    var kindName: String? = nil
    /// 港口和机场属于哪座城市（详情页按这座城市算）
    var city: String? = nil

    var cityName: String { city ?? name }

    /// 港口、机场找离它最近的城市
    static func from(_ p: PlaceDef) -> PlaceRef {
        if p.kind == .city { return PlaceRef(name: p.name, country: p.country, kindName: p.capital ? LS("首都") : nil) }
        let near = (PlacesData.shared.byCountry[p.country] ?? []).filter { $0.kind == .city }
            .min { a, b in dist(a.point, p.point) < dist(b.point, p.point) }
        return PlaceRef(name: p.name, country: p.country, kindName: p.kindName, city: near?.name)
    }

    private static func dist(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let dx = (a.lon - b.lon) * cos(a.lat * .pi / 180), dy = a.lat - b.lat
        return dx * dx + dy * dy
    }
}

/// 左上角的城市标签：国旗、城市名、国家、你在这里的建筑
struct CityTag: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let place: PlaceRef
    let open: (GameSheet) -> Void

    var body: some View {
        let e = engine
        let city = place.cityName
        let prof = e.city(city, in: place.country)
        let built = e.buildings(inCity: city, country: place.country)
        let nation = e.myNation.flatMap { $0.host == place.country ? $0 : nil }
        HStack(spacing: 10) {
            Button { open(.city(city, place.country)) } label: {
                HStack(spacing: 10) {
                    Text(LD(Flags.emoji(place.country))).font(.system(size: 26))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(LD(place.name)).font(.headline).lineLimit(1).glassText()
                            if let k = place.kindName {
                                Text(LD(k)).font(.caption2.weight(.bold)).glassText(GameColor.amber)
                                    .padding(.horizontal, 6).padding(.vertical, 2).gameCapsule(tint: GameColor.amber)
                            }
                        }
                        HStack(spacing: 5) {
                            Text(LD(subtitle(e, prof))).font(.caption2).lineLimit(1).glassText(.white.opacity(0.72))
                            if let n = nation {
                                Image(systemName: "flag.fill").font(.caption2.weight(.bold)).glassText(GameColor.mint)
                                Text(LD(n.name)).font(.caption2.weight(.semibold)).lineLimit(1).glassText(GameColor.mint)
                            }
                        }
                        if !built.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(Array(built.prefix(7).enumerated()), id: \.offset) { _, b in
                                    Image(systemName: b.symbol).font(.system(size: 10, weight: .bold))
                                        .glassText(CityColors.building(b.symbol))
                                        .frame(width: 20, height: 20)
                                        .gameGlass(Circle(), tint: CityColors.building(b.symbol))
                                }
                                if built.count > 7 { Text("+\(built.count - 7)").font(.caption2.weight(.bold)).glassText(.white.opacity(0.7)) }
                            }
                            .padding(.top, 2)
                        }
                    }
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).glassText(.white.opacity(0.55))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressStyle())
            GlassIconButton(symbol: "xmark", size: 26) { game.selectedPlace = nil }
        }
        .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 8)
        .gamePanel(22, tint: GameColor.sky.opacity(0.35), interactive: true)
        .frame(maxWidth: 360, alignment: .leading)
    }

    private func subtitle(_ e: GameEngine, _ p: CityProfile?) -> String {
        var parts = [LD(e.name(place.country))]
        if place.city != nil { parts.append(LS("靠近{0}", place.cityName)) }
        else if let p { parts.append(p.sizeName) }
        if let p, let tag = p.tags.first.flatMap({ e.citiesDef?.tag($0) }) { parts.append(tag.name) }
        return parts.joined(separator: " · ")
    }
}

/// 建筑的颜色（标签和地图共用）
enum CityColors {
    static func building(_ symbol: String) -> Color {
        switch symbol {
        case "house.fill": return GameColor.purple
        case "building.fill": return GameColor.coral
        case "ferry.fill", "sailboat.fill", "anchor": return GameColor.sky
        case "building.2.fill", "briefcase.fill", "building.columns.fill": return GameColor.mint
        default: return GameColor.amber
        }
    }
}

/// 城市详情：条件、特色、想要的货、你在这里的建筑、在这里能建什么
struct CitySheet: View {
    @ObservedObject var game: GameController
    let city: String
    let country: String

    var body: some View {
        ScrollView {
            if let e = game.engine, let p = e.city(city, in: country) {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        header(e, p)
                        conditions(p)
                        if !p.tags.isEmpty { tagsCard(e, p) }
                        goodsCard(e, p)
                        buildingsCard(e)
                        buildCard(e, p)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
    }

    private func header(_ e: GameEngine, _ p: CityProfile) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(LD(Flags.emoji(country))).font(.system(size: 40))
                .frame(width: 62, height: 62)
                .gameGlass(Circle(), tint: GameColor.sky)
            VStack(alignment: .leading, spacing: 4) {
                Text(LD(city)).font(.title2.bold()).glassText()
                Text("\(LD(e.name(country))) · \(p.sizeName)\(p.capital ? LS(" · 首都") : "")").font(.footnote).glassText(.white.opacity(0.75))
                HStack(spacing: 6) {
                    if p.port { pill(LS("港口"), "ferry.fill", GameColor.sky) }
                    if p.airport { pill(LS("机场"), "airplane", GameColor.mint) }
                    pill(LS("人口 {0}", population(p.populationK)), "person.3.fill", .white)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 18)
    }

    private func population(_ k: Int) -> String {
        let c = L10n.shared.code
        if c == "en" || c == "es" {   // 英文、西班牙文用 K / M
            return k >= 1000 ? String(format: "%.1fM", Double(k) / 1000) : "\(k)K"
        }
        return k >= 10 ? LS("{0} 万", k / 10) : LS("{0} 千", k)
    }

    private func conditions(_ p: CityProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("城市条件"), symbol: "building.2.fill", color: GameColor.sky)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                meter(LS("富裕"), p.wealth, GameColor.mint)
                meter(LS("警力"), p.police, GameColor.coral)
                meter(LS("腐败"), p.corruption, GameColor.amber)
                meter(LS("地下势力"), p.underworld, GameColor.purple)
            }
            HStack(spacing: 6) {
                Image(systemName: "house.lodge.fill").font(.caption.weight(.bold)).glassText(GameColor.amber)
                Text(LS("房价{0}，这里买安全屋、开设施的价格是平均的 {1}%", p.rentName, Int((pow(p.rent, game.engine?.citiesDef?.rentCostPower ?? 0.5) * 100).rounded())))
                    .font(.caption).glassText(.white.opacity(0.8))
            }
            Text(LS("警力高，设施更容易被查抄；腐败高，打点更管用；地下势力大，走私货更好出手。"))
                .font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: GameColor.sky.opacity(0.2))
    }

    private func meter(_ title: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(LD(title)).font(.caption.weight(.semibold)).glassText(.white.opacity(0.85))
                Spacer()
                Text(LD(CityProfile.level(v))).font(.caption.weight(.bold)).glassText(c)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(c.opacity(0.85)).frame(width: max(4, g.size.width * min(1, max(0, v))))
                }
            }
            .frame(height: 5)
        }
        .padding(10)
        .gamePanel(14, tint: c.opacity(0.15))
    }

    private func tagsCard(_ e: GameEngine, _ p: CityProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("城市特色"), symbol: "sparkles", color: GameColor.amber)
            ForEach(p.tags, id: \.self) { id in
                if let t = e.citiesDef?.tag(id) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: t.symbol).font(.subheadline.weight(.bold)).glassText(GameColor.amber)
                            .frame(width: 34, height: 34).gameGlass(Circle(), tint: GameColor.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LD(t.name)).font(.subheadline.weight(.semibold)).glassText()
                            Text(LD(t.text)).font(.caption).lineSpacing(2).glassText(.white.opacity(0.75))
                        }
                    }
                }
            }
            Text(LS("在有特色的城市里有建筑，整个国家都沾光。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard(tint: GameColor.amber.opacity(0.18))
    }

    private func goodsCard(_ e: GameEngine, _ p: CityProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("货"), symbol: "shippingbox.fill", color: GameColor.mint)
            goodsRow(LS("想要"), p.demand, e, GameColor.mint)
            goodsRow(LS("特产"), p.supply, e, GameColor.sky)
            Text(LS("你在这里有建筑时，送来这里想要的货，收入多 {0}%。", Int(((e.citiesDef?.demandBonus ?? 0) * 100).rounded())))
                .font(.caption2).glassText(.white.opacity(0.6))
            // 1.11：这座城市仓库里的库存、这个国家饱和的货
            let lots = e.flow.stock.filter { $0.country == country && $0.city == city }
            if !lots.isEmpty {
                Label(LS("仓库里压着 {0} 批货，价值 {1}。在「航线 › 货物流动」里处理。", lots.count, Money.format(lots.reduce(0) { $0 + $1.value })), systemImage: "archivebox.fill")
                    .font(.caption).glassText(GameColor.amber)
            }
            let hot = e.cfg.playableGoods.filter { e.glutLevel(country, $0.id) >= 0.7 }
            if !hot.isEmpty {
                Label(LS("{0}快饱和的货：{1}", LD(e.name(country)), hot.map { LD($0.name) }.joined(separator: LS("、"))), systemImage: "chart.bar.fill")
                    .font(.caption).glassText(GameColor.coral)
            }
        }
        .sheetCard(tint: GameColor.mint.opacity(0.15))
    }

    private func goodsRow(_ title: String, _ ids: [String], _ e: GameEngine, _ c: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(LD(title)).font(.caption.weight(.bold)).glassText(c).frame(width: 34, alignment: .leading).padding(.top, 6)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(ids, id: \.self) { id in
                    let g = e.cfg.good(id)
                    Text("\(g?.emoji ?? "") \(LD(g?.name ?? id))").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).glassText()
                        .padding(.horizontal, 9).padding(.vertical, 5).gameCapsule(tint: c)
                }
            }
        }
    }

    private func buildingsCard(_ e: GameEngine) -> some View {
        let houses = e.houses(inCity: city, country: country)
        let facs = e.facilities.filter { $0.country == country && $0.city == city }
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("你在这里的建筑"), symbol: "mappin.and.ellipse", color: GameColor.purple, trailing: LS("{0} 处", houses.count + facs.count))
            if houses.isEmpty && facs.isEmpty {
                Text(LS("还没有。每样建筑都会在地图上有自己的标记。")).font(.caption).glassText(.white.opacity(0.7))
            }
            ForEach(houses) { h in
                if let b = e.base(house: h.id) {
                    Button { game.requestedSheet = .base(b.id) } label: {
                        HStack(spacing: 0) {
                            row("house.lodge.fill", LS("基地 {0} 级", b.level), b.boss.map { LS("头目「{0}」", $0.name) } ?? LS("还没有头目"))
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).glassText(.white.opacity(0.4)).padding(.leading, 6)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GlassPressStyle())
                } else {
                    row("house.fill", h.label ?? LS("安全屋"), e.agent.houseID == h.id ? LS("灯塔在这里") : LS("第 {0} 天买下", h.builtDay))
                }
            }
            ForEach(facs) { f in
                let d = e.cfg.business.facility(f.kind)
                row(d?.symbol ?? "building.fill", d?.name ?? f.kind, f.kind == "estate"
                    ? LS("每天收租 {0}", Money.format((d?.effects["passive"] ?? 0) * e.estateIncomeMult(city, country)))
                    : LS("第 {0} 天开张", f.builtDay))
            }
        }
        .sheetCard(tint: GameColor.purple.opacity(0.18))
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.caption.weight(.bold)).glassText(CityColors.building(symbol))
                .frame(width: 30, height: 30).gameGlass(Circle(), tint: CityColors.building(symbol))
            Text(LD(title)).font(.subheadline.weight(.semibold)).glassText()
            Spacer(minLength: 4)
            Text(LD(detail)).font(.caption).glassText(.white.opacity(0.7))
        }
    }

    private func buildCard(_ e: GameEngine, _ p: CityProfile) -> some View {
        let spectator = e.state.isSpectator
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("在{0}建", city), symbol: "hammer.fill", color: GameColor.amber, trailing: LS("现金 {0}", Money.format(e.state.cash)))
            if spectator {
                Text(LS("旁观模式里只能看，不能建")).font(.caption).glassText(GameColor.amber)
            }
            buildButton(LS("安全屋"), "house.badge.plus", e.safehouseCost(city: city, country: country),
                        reason: spectator ? LS("旁观模式") : e.canBuildSafehouse(country, city: city)) {
                game.act { _ = $0.buildSafehouse(country, city: city) }
                game.showToast(LS("在{0}买下了一间安全屋", city))
            }
            // 1.12：把这座城的安全屋改建成基地
            if let d = e.basesDef {
                ForEach(e.houses(inCity: city, country: country).filter { e.base(house: $0.id) == nil }.prefix(1)) { h in
                    buildButton(LS("改建成基地"), "house.lodge.fill", d.cost(toLevel: 1),
                                reason: spectator ? LS("旁观模式") : e.canMakeBase(house: h.id)) {
                        game.act { _ = $0.makeBase(house: h.id) }
                        if let b = game.engine?.base(house: h.id) { game.requestedSheet = .base(b.id) }
                    }
                }
            }
            ForEach(e.cfg.business.facilities) { f in
                buildButton(f.name, f.symbol, e.facilityCost(f.id, city: city, country: country),
                            reason: spectator ? LS("旁观模式") : e.canBuildFacility(f.id, country: country, city: city)) {
                    game.act { _ = $0.buildFacility(f.id, country: country, city: city) }
                    game.showToast(LS("在{0}开了{1}", city, f.name))
                }
            }
        }
        .sheetCard(tint: GameColor.amber.opacity(0.15))
    }

    private func buildButton(_ title: String, _ symbol: String, _ cost: Double, reason: String?, action: @escaping () -> Void) -> some View {
        Button {
            if let reason { game.showToast(reason) } else { action() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.subheadline.weight(.bold)).glassText(reason == nil ? CityColors.building(symbol) : .white.opacity(0.45))
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LD(title)).font(.subheadline.weight(.semibold)).glassText(reason == nil ? .white : .white.opacity(0.55))
                    if let reason { Text(LD(reason)).font(.caption2).lineLimit(1).glassText(.white.opacity(0.5)) }
                }
                Spacer(minLength: 4)
                Text(LD(Money.format(cost))).font(.subheadline.weight(.bold)).monospacedDigit().glassText(reason == nil ? GameColor.amber : .white.opacity(0.45))
            }
            .padding(.horizontal, 12).padding(.vertical, 9).contentShape(Rectangle())
        }
        .buttonStyle(GlassPressStyle())
        .gamePanel(16, tint: reason == nil ? GameColor.amber.opacity(0.2) : nil, interactive: true)
    }

    private func pill(_ t: String, _ s: String, _ c: Color) -> some View {
        Label(LD(t), systemImage: s).font(.caption2.weight(.semibold)).lineLimit(1).glassText(c)
            .padding(.horizontal, 8).padding(.vertical, 4).gameCapsule(tint: c == .white ? nil : c)
    }
}
