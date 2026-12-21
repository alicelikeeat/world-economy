import SwiftUI
import MapKit
import UIKit

// MARK: - 1.21 挑城市的两个弹窗（建安全屋、开设施），国家面板和国家透镜共用

struct CountryPickers: ViewModifier {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let country: CountryDef
    @Binding var picking: String?
    @Binding var pickFacility: Bool

    func body(content: Content) -> some View {
        let id = country.id
        return content
            .confirmationDialog(LS("建在哪座城市？"), isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }), titleVisibility: .visible) {
                if let kind = picking {
                    ForEach(engine.safehouseCities(id), id: \.name) { c in
                        if kind == "house" {
                            let n = engine.houses(inCity: c.name, country: id).count
                            Button("\(LD(c.name))\(c.capital ? LS("（首都）") : "") · \(Money.format(engine.safehouseCost(city: c.name, country: id)))\(LD(cityNote(c.name)))\(n > 0 ? LS(" · 已有 {0} 间", n) : "")") {
                                if let r = engine.canBuildSafehouse(id, city: c.name) { game.showToast(r) }
                                else { game.act { _ = $0.buildSafehouse(id, city: c.name) } }
                            }
                        } else {
                            Button("\(LD(c.name))\(c.capital ? LS("（首都）") : "") · \(Money.format(engine.facilityCost(kind, city: c.name, country: id)))\(LD(cityNote(c.name)))") {
                                if let r = engine.canBuildFacility(kind, country: id, city: c.name) { game.showToast(r) }
                                else { game.act { _ = $0.buildFacility(kind, country: id, city: c.name) } }
                            }
                        }
                    }
                    Button(LS("取消"), role: .cancel) {}
                }
            } message: {
                if picking == "house" { Text(LS("价格跟着城市房价走。同一座城的安全屋越多，包围圈越难合拢；同国内搬家又快又便宜。点地图上的城市还能看到更多城市。")) }
                else if let k = picking, let f = engine.cfg.business.facility(k) { Text(LS("{0}的价格跟着城市房价走，每天维护 {1}。{2}", f.name, Money.format(f.upkeep), f.text)) }
            }
            .confirmationDialog(LS("开哪种设施？"), isPresented: $pickFacility, titleVisibility: .visible) {
                ForEach(engine.cfg.business.facilities) { f in
                    Button(LS("{0} · {1}起{2}", f.name, Money.format(minFacilityCost(f.id)), f.needsPort == true && country.port == nil ? LS("（需要港口）") : "")) {
                        DispatchQueue.main.async { picking = f.id }
                    }
                }
                Button(LS("取消"), role: .cancel) {}
            } message: {
                Text(LD(engine.facilities(in: id).isEmpty ? LS("这个国家还没有设施。每座城市每种设施只能开一处。")
                     : LS("已有：") + engine.facilities(in: id).map { "\(LD($0.city))\(LD(engine.cfg.business.facility($0.kind)?.name ?? ""))" }.joined(separator: LS("、"))))
            }

    }

    private func minFacilityCost(_ kind: String) -> Double {
        let costs: [Double] = engine.safehouseCities(country.id).map { engine.facilityCost(kind, city: $0.name, country: country.id) }
        return costs.min() ?? engine.facilityCost(kind)
    }

    private func cityNote(_ name: String) -> String {
        guard let p = engine.city(name, in: country.id) else { return "" }
        var parts: [String] = []
        if let t = p.tags.first.flatMap({ engine.citiesDef?.tag($0) }) { parts.append(t.name) }
        if p.port { parts.append(LS("港口")) }
        parts.append(LS("房价{0}", p.rentName))
        return " · " + parts.joined(separator: LS("，"))
    }
}

// MARK: - 1.21 国家玻璃透镜
// 点一个国家：地图稍微变暗，屏幕中间一枚玻璃透镜把这个国家放大、描出国界，6 个数据气泡绕着透镜；
// 下面是国名大字、「往这里运货」和 4 个圆形动作。透镜里是打开那一刻拍的一张卫星图快照，不实时放大（实时放大会烫）。

@MainActor
final class LensSnapshots {
    static let shared = LensSnapshots()
    private var cache: [String: UIImage] = [:]
    private var order: [String] = []

    func cached(_ id: String) -> UIImage? { cache[id] }

    /// 这个国家在 2048×1024 的国家编号图上的范围（纬度、经度），算一次存起来
    private var boxes: [String: (lat0: Double, lat1: Double, lon0: Double, lon1: Double)] = [:]

    func box(_ c: CountryDef, world: WorldData) -> (lat0: Double, lat1: Double, lon0: Double, lon1: Double) {
        if let b = boxes[c.id] { return b }
        let w = world.idMapWidth, h = world.idMapHeight
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        // 国家编号图上的像素值就是国家的编号（CountryDef.index）
        let v: UInt8 = world.byIndex[c.index] != nil ? UInt8(clamping: c.index) : 0
        if v > 0 {
            world.idMap.withUnsafeBufferPointer { p in
                for y in 0..<h {
                    let row = y * w
                    for x in 0..<w where p[row + x] == v {
                        if x < x0 { x0 = x }; if x > x1 { x1 = x }
                        if y < y0 { y0 = y }; if y > y1 { y1 = y }
                    }
                }
            }
        }
        var b: (lat0: Double, lat1: Double, lon0: Double, lon1: Double)
        if x1 < 0 || x1 - x0 > w / 2 {
            // 找不到，或者跨了日期变更线（俄罗斯、美国、斐济）：就以标签点为中心取一块
            let p = c.labelPoint
            b = (p.lat - 12, p.lat + 12, p.lon - 18, p.lon + 18)
        } else {
            b = (90 - Double(y1 + 1) / Double(h) * 180, 90 - Double(y0) / Double(h) * 180,
                 Double(x0) / Double(w) * 360 - 180, Double(x1 + 1) / Double(w) * 360 - 180)
        }
        boxes[c.id] = b
        return b
    }

    /// 拍一张这个国家的卫星图，描出国界（只拍一次，最多留 12 张）
    func load(_ c: CountryDef, world: WorldData, side: CGFloat) async -> UIImage? {
        if let img = cache[c.id] { return img }
        let b = box(c, world: world)
        let cLat = (b.lat0 + b.lat1) / 2, cLon = (b.lon0 + b.lon1) / 2
        let span = min(70, max(5, max(b.lat1 - b.lat0, (b.lon1 - b.lon0) * cos(cLat * .pi / 180)) * 1.35))
        let opts = MKMapSnapshotter.Options()
        opts.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: cLat, longitude: cLon),
                                         span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span / max(0.25, cos(cLat * .pi / 180))))
        opts.size = CGSize(width: side, height: side)
        opts.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
        opts.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        let snap = try? await MKMapSnapshotter(options: opts).start()
        let base: UIImage? = snap?.image
        // 国界：在快照上按国家编号图描出这个国家的范围
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let id = c.id
        let img = r.image { ctx in
            if let base { base.draw(in: CGRect(x: 0, y: 0, width: side, height: side)) }
            else {
                let g = CGGradient(colorsSpace: nil, colors: [UIColor(red: 0.06, green: 0.12, blue: 0.24, alpha: 1).cgColor,
                                                              UIColor(red: 0.01, green: 0.03, blue: 0.08, alpha: 1).cgColor] as CFArray, locations: nil)!
                ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: side / 2, y: side / 2), startRadius: 0,
                                                 endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side * 0.7, options: [])
            }
            let n = 72
            let cell = side / CGFloat(n)
            let mint = UIColor(red: 0.37, green: 0.95, blue: 0.76, alpha: 1)
            var inside = [[Bool]](repeating: [Bool](repeating: false, count: n), count: n)
            for j in 0..<n {
                for i in 0..<n {
                    let pt = CGPoint(x: (CGFloat(i) + 0.5) * cell, y: (CGFloat(j) + 0.5) * cell)
                    let coord: CLLocationCoordinate2D
                    if let snap { coord = Self.coordinate(snap, pt, side: side, region: opts.region) }
                    else { coord = Self.linear(pt, side: side, region: opts.region) }
                    inside[j][i] = world.countryAt(GeoPoint(lat: coord.latitude, lon: coord.longitude))?.id == id
                }
            }
            ctx.cgContext.setFillColor(mint.withAlphaComponent(0.20).cgColor)
            for j in 0..<n { for i in 0..<n where inside[j][i] { ctx.cgContext.fill(CGRect(x: CGFloat(i) * cell, y: CGFloat(j) * cell, width: cell + 0.5, height: cell + 0.5)) } }
            ctx.cgContext.setFillColor(mint.withAlphaComponent(0.95).cgColor)
            for j in 0..<n {
                for i in 0..<n where inside[j][i] {
                    let edge = i == 0 || j == 0 || i == n - 1 || j == n - 1 || !inside[j][i - 1] || !inside[j][i + 1] || !inside[j - 1][i] || !inside[j + 1][i]
                    if edge { ctx.cgContext.fillEllipse(in: CGRect(x: CGFloat(i) * cell, y: CGFloat(j) * cell, width: cell, height: cell)) }
                }
            }
        }
        cache[c.id] = img
        order.append(c.id)
        if order.count > 12 { cache[order.removeFirst()] = nil }
        return img
    }

    private static func linear(_ p: CGPoint, side: CGFloat, region: MKCoordinateRegion) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: region.center.latitude + (0.5 - Double(p.y / side)) * region.span.latitudeDelta,
                               longitude: region.center.longitude + (Double(p.x / side) - 0.5) * region.span.longitudeDelta)
    }

    /// 快照里的点换成经纬度（快照只给经纬度 → 点，这里用二分反过来找，墨卡托投影下纬度不是线性的）
    private static func coordinate(_ s: MKMapSnapshotter.Snapshot, _ p: CGPoint, side: CGFloat, region: MKCoordinateRegion) -> CLLocationCoordinate2D {
        let lon = region.center.longitude + (Double(p.x / side) - 0.5) * region.span.longitudeDelta
        var lo = region.center.latitude - region.span.latitudeDelta, hi = region.center.latitude + region.span.latitudeDelta
        lo = max(-85, lo); hi = min(85, hi)
        for _ in 0..<18 {
            let mid = (lo + hi) / 2
            let y = s.point(for: CLLocationCoordinate2D(latitude: mid, longitude: lon)).y
            if y > p.y { lo = mid } else { hi = mid }
        }
        return CLLocationCoordinate2D(latitude: (lo + hi) / 2, longitude: lon)
    }
}

struct CountryLens: View {
    @ObservedObject var game: GameController
    let engine: GameEngine
    let country: CountryDef
    let open: (GameSheet) -> Void
    @State private var image: UIImage?
    @State private var shown = false
    @State private var full = false
    @State private var picking: String?
    @State private var pickFacility = false

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            ZStack {
                // 点透镜外面就收起
                Color.black.opacity(0.38).ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { game.selectedCountry = nil }
                if full {
                    AnyView(VStack {
                        Spacer(minLength: 0)
                        CountryPanel(game: game, engine: engine, country: country, open: open)
                            .padding(.horizontal, 12).padding(.bottom, 8)
                    })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if wide {
                    AnyView(HStack(spacing: 24) {
                        AnyView(lensBlock(side: min(geo.size.height * 0.55, 260)))
                        AnyView(infoBlock).frame(maxWidth: 420)
                    }.padding(.horizontal, 24))
                } else {
                    AnyView(VStack(spacing: 18) {
                        Spacer(minLength: 8)
                        AnyView(lensBlock(side: min(geo.size.width * 0.56, 250)))
                        Spacer(minLength: 8)
                        AnyView(infoBlock)
                    }
                    .padding(.horizontal, 18).padding(.bottom, 10))
                }
            }
        }
        .modifier(CountryPickers(game: game, engine: engine, country: country, picking: $picking, pickFacility: $pickFacility))
        .task(id: country.id) {
            shown = false
            image = LensSnapshots.shared.cached(country.id)
            if GlassMotion.rich { withAnimation(GlassMotion.spring) { shown = true } } else { shown = true }
            if image == nil {
                let img = await LensSnapshots.shared.load(country, world: engine.world, side: 360)
                withAnimation(.easeOut(duration: 0.25)) { image = img }
            }
        }
    }

    // MARK: 透镜和 6 个气泡

    private func lensBlock(side: CGFloat) -> some View {
        let r = side / 2
        let ring = r + 58
        let items = bubbles
        return ZStack {
            AnyView(lens(side: side))
            ForEach(Array(items.enumerated()), id: \.offset) { i, b in
                let ang = (-150.0 + Double(i) * 60.0) * .pi / 180
                AnyView(bubble(b))
                    .offset(x: CGFloat(cos(ang)) * ring * (shown ? 1 : 0.6), y: CGFloat(sin(ang)) * ring * (shown ? 1 : 0.6))
                    .opacity(shown ? 1 : 0)
            }
        }
        .frame(width: side + 150, height: side + 150)
    }

    private func lens(side: CGFloat) -> some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                RadialGradient(colors: [Color(red: 0.06, green: 0.12, blue: 0.24), Color(red: 0.01, green: 0.03, blue: 0.08)], center: .center, startRadius: 0, endRadius: side * 0.7)
                ProgressView().tint(.white.opacity(0.7))
            }
            // 透镜的厚边：外圈亮、往里淡
            Circle().strokeBorder(RadialGradient(colors: [.white.opacity(0), .white.opacity(0.55)], center: .center, startRadius: side * 0.38, endRadius: side * 0.5), lineWidth: side * 0.08)
            Circle().trim(from: 0.55, to: 0.85).stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 3, lineCap: .round)).padding(5).blur(radius: 1)
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
        .scaleEffect(shown ? 1 : 0.7)
        .opacity(shown ? 1 : 0)
        .onTapGesture { full = false }
    }

    private struct Bubble { let label: String; let value: String; let color: Color; let progress: Double? }

    private var bubbles: [Bubble] {
        let cs = engine.cstate(country.id) ?? CountryState()
        let rival = engine.rivalsIn(country.id).max { ($0.presence[country.id] ?? 0) < ($1.presence[country.id] ?? 0) }
        return [
            Bubble(label: LS("渗透"), value: "\(Int(cs.penetration * 100))%", color: GameColor.mint, progress: cs.penetration),
            Bubble(label: LS("警觉"), value: "\(Int(cs.alert))", color: GameColor.alert(cs.alert), progress: cs.alert / 100),
            Bubble(label: LS("国税"), value: String(format: "%.1f%%", engine.tariff(from: engine.state.hq, to: country.id)), color: .white, progress: nil),
            Bubble(label: LS("港口"), value: LD(country.port?.name ?? LS("内陆")), color: GameColor.sky, progress: nil),
            Bubble(label: LS("腐败"), value: "\(Int(engine.corruption(country.id) * 100))", color: GameColor.purple, progress: engine.corruption(country.id)),
            Bubble(label: LS("对手"), value: rival.map { "\(LD($0.short)) \(Int(($0.presence[country.id] ?? 0) * 100))%" } ?? LS("没有"), color: rival == nil ? .white : GameColor.coral, progress: nil)
        ]
    }

    private func bubble(_ b: Bubble) -> some View {
        VStack(spacing: 1) {
            Text(LD(b.label)).font(.system(size: 10, weight: .medium)).glassText(.white.opacity(0.75))
            Text(LD(b.value)).font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.55).glassText(b.color)
        }
        .padding(6)
        .frame(width: 66, height: 66)
        .overlay {
            if let p = b.progress {
                Circle().trim(from: 0, to: max(0.02, min(1, p))).rotation(.degrees(-90))
                    .stroke(b.color, style: StrokeStyle(lineWidth: 3, lineCap: .round)).padding(3)
            }
        }
        .gameGlass(Circle(), tint: b.color == .white ? nil : b.color.opacity(0.6))
    }

    // MARK: 国名和动作

    private var infoBlock: some View {
        let cs = engine.cstate(country.id) ?? CountryState()
        let isHQ = country.id == engine.state.hq
        let branch = engine.isBranch(country.id)
        let here = engine.agent.location == country.id
        let status = isHQ ? LS("总部") : branch ? LS("分部") : cs.penetration > 0 ? LS("已进入") : LS("未进入")
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LD(country.name)).font(.system(size: 40, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5).glassText()
                    Text("\(country.regionName) · \(status)\(here ? LS(" · 灯塔在这里") : "")").font(.subheadline).glassText(.white.opacity(0.75))
                }
                Spacer(minLength: 4)
                GlassIconButton(symbol: "xmark", size: 34) { game.selectedCountry = nil }
            }
            Button {
                if isHQ && engine.origins.count == 1 { open(.newRoute(origin: country.id, dest: nil)) }
                else { open(.newRoute(origin: nil, dest: country.id)) }
            } label: {
                Label(isHQ && engine.origins.count == 1 ? LS("从这里出发") : LS("往这里运货"), systemImage: isHQ ? "arrow.up.forward.circle.fill" : "arrow.down.forward.circle.fill")
                    .font(.headline.weight(.bold)).glassText()
                    .frame(maxWidth: .infinity).padding(.vertical, 15).contentShape(Capsule())
            }
            .buttonStyle(GlassPressStyle())
            .gameCapsule(tint: GameColor.mint, interactive: true)
            .shadow(color: GameColor.mint.opacity(0.35), radius: 14)
            HStack(spacing: 10) {
                AnyView(round(LS("暗中资助"), "heart.circle.fill", GameColor.mint, reason: engine.canHelp(country.id)) {
                    let id = country.id
                    game.act { _ = $0.help(id) }
                })
                AnyView(round(LS("安全屋"), "house.fill", GameColor.purple, reason: engine.canBuildSafehouse(country.id)) { picking = "house" })
                AnyView(round(LS("城市设施"), "building.2.fill", GameColor.amber, reason: nil) { pickFacility = true })
                AnyView(round(LS("更多"), "ellipsis", GameColor.sky, reason: nil) { withAnimation(GlassMotion.spring) { full = true } })
            }
        }
    }

    private func round(_ title: String, _ symbol: String, _ tint: Color, reason: String?, action: @escaping () -> Void) -> some View {
        Button {
            if let reason { game.showToast(reason) } else { action() }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 20, weight: .bold))
                Text(LD(title)).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .glassText(reason == nil ? tint : .white.opacity(0.45))
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(GlassPressStyle())
        .gameGlass(RoundedRectangle(cornerRadius: 22, style: .continuous), tint: reason == nil ? tint.opacity(0.5) : nil, interactive: true)
    }
}
