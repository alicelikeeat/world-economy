import SwiftUI
import MapKit

// MARK: - 街头追击画面
// 包围圈收拢或安全屋被突袭时全屏打开：苹果地图的城市 3D 街景（离线时是示意图），
// 每个出口有主路和小路两条路线，主路可能有路障。倒计时结束还没选，就原地躲藏。

/// 出口在街景里的位置：远处的港口、机场只画出城的那个路口（方向不变，2～5 公里外）
private struct ChaseLeg: Identifiable {
    let id: String            // "\(exitID)-\(detour)"
    let exitID: Int
    let detour: Bool
    var coords: [CLLocationCoordinate2D]
}

struct ChaseView: View {
    @ObservedObject var game: GameController
    let chase: ChaseState
    let engine: GameEngine
    @AppStorage(GameMapView.modeKey) private var mapMode = "apple"
    @ObservedObject private var energy = EnergyMonitor.shared

    @State private var left: Double = 12
    @State private var selected: (exit: Int, detour: Bool)?
    @State private var legs: [String: ChaseLeg] = [:]
    @State private var camera: MapCameraPosition = .automatic
    @State private var pulse = false
    @Namespace private var ns

    private var def: ChaseDef { engine.cfg.business.chase }
    private var useAppleMap: Bool { mapMode == "apple" && energy.effective != .saver }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if useAppleMap { streetMap.ignoresSafeArea() } else { schematic.ignoresSafeArea() }
            LinearGradient(colors: [.black.opacity(0.55), .clear, .clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
            GlassGroup(spacing: 12) {
                VStack(spacing: 10) {
                    header
                    Spacer(minLength: 0)
                    if let r = chase.result { resultCard(r) } else { exitList }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: 560)
            }
        }
        .preferredColorScheme(.dark)
        .task(id: chase.startedDay) { await countdown() }
        .task(id: "legs-\(chase.startedDay)") { await buildLegs() }
        .onAppear {
            left = def.seconds
            camera = .camera(MapCamera(centerCoordinate: chase.center.coordinate, distance: 7_500, heading: 20, pitch: 62))
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true }
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: chase.reason == .ring ? "figure.run" : "light.beacon.max.fill")
                .font(.system(size: 16, weight: .bold)).glassText(GameColor.coral)
                .frame(width: 38, height: 38)
                .gameGlass(Circle(), tint: GameColor.coral)
            VStack(alignment: .leading, spacing: 1) {
                Text(chase.reason == .ring ? "街头追击" : "安全屋被突袭").font(.headline).glassText()
                Text("\(chase.city) · \(engine.name(chase.country))").font(.caption).glassText(.white.opacity(0.75))
            }
            Spacer(minLength: 6)
            if chase.result == nil {
                ZStack {
                    Circle().stroke(.white.opacity(0.15), lineWidth: 4)
                    Circle().trim(from: 0, to: max(0, left / def.seconds))
                        .stroke(left < 4 ? GameColor.coral : GameColor.amber, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int(left.rounded(.up)))").font(.system(.headline, design: .rounded).weight(.heavy)).monospacedDigit()
                        .glassText(left < 4 ? GameColor.coral : .white)
                }
                .frame(width: 42, height: 42)
                .padding(4)
                .gameGlass(Circle(), tint: left < 4 ? GameColor.coral : nil)
            }
        }
        .padding(.leading, 6).padding(.trailing, 6).padding(.vertical, 5)
        .gameCapsule(tint: GameColor.coral)
        .gameGlassID("chase-head", in: ns)
    }

    // MARK: 出口和路线

    private var exitList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("选一条路跑").font(.subheadline.weight(.bold)).glassText()
                Spacer()
                Text("不选就原地躲：\(pct(hideRisk))被抓").font(.caption2).glassText(.white.opacity(0.7))
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 8) {
                    ForEach(chase.exits) { x in exitRow(x) }
                }
            }
            .frame(maxHeight: 300)
            Button {
                guard let s = selected else { return }
                game.resolveChase(exitID: s.exit, detour: s.detour)
            } label: {
                Label(selected == nil ? "先挑一条路线" : "就走这条", systemImage: "figure.run")
                    .font(.headline).glassText(selected == nil ? .white.opacity(0.5) : .white)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(selected == nil)
            .gameCapsule(tint: selected == nil ? nil : GameColor.mint, interactive: true)
        }
        .padding(14)
        .gamePanel(26)
        .gameGlassID("chase-panel", in: ns)
    }

    private func exitRow(_ x: ChaseExit) -> some View {
        HStack(spacing: 10) {
            Image(systemName: Self.symbol(x.kind)).font(.system(size: 15, weight: .bold)).glassText(Self.color(x.kind))
                .frame(width: 34, height: 34)
                .gameGlass(Circle(), tint: Self.color(x.kind))
            VStack(alignment: .leading, spacing: 1) {
                Text(x.name).font(.footnote.weight(.bold)).lineLimit(1).glassText()
                Text(exitNote(x)).font(.caption2).lineLimit(1).glassText(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            ForEach(x.routes, id: \.detour) { r in routeChip(x, r) }
        }
        .padding(8)
        .gamePanel(18, tint: selected?.exit == x.id ? GameColor.mint : nil)
    }

    private func routeChip(_ x: ChaseExit, _ r: ChaseRoute) -> some View {
        let on = selected?.exit == x.id && selected?.detour == r.detour
        let c = r.risk >= 0.5 ? GameColor.coral : r.risk >= 0.3 ? GameColor.amber : GameColor.mint
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selected = (x.id, r.detour) }
            focus(on: x)
        } label: {
            VStack(spacing: 1) {
                HStack(spacing: 3) {
                    if r.blocked { Image(systemName: "exclamationmark.octagon.fill").font(.caption2).glassText(GameColor.coral) }
                    Text(r.detour ? "小路" : "主路").font(.caption2.weight(.bold)).glassText()
                }
                Text(pct(r.risk)).font(.caption.weight(.heavy)).monospacedDigit().glassText(c)
            }
            .frame(width: 58, height: 40)
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .gamePanel(12, tint: on ? c : nil, interactive: true)
    }

    private func exitNote(_ x: ChaseExit) -> String {
        let d = Geo.distanceKm(chase.center, x.point)
        let dist = d < 10 ? String(format: "%.1f 公里", d) : "\(Int(d)) 公里"
        switch x.kind {
        case "safehouse": return "躲进另一间安全屋 · \(dist)"
        case "metro": return "钻进地铁，留在这座城市"
        case "port": return "混上货船去\(x.dest.map(engine.name) ?? "海外") · \(dist)"
        case "airport": return "用备用护照飞去\(x.dest.map(engine.name) ?? "海外") · \(dist)"
        default: return "开上高速冲向\(x.dest.map(engine.name) ?? "边境") · \(dist)"
        }
    }

    private var hideRisk: Double {
        // 跟引擎里原地躲藏的算法一致的近似：最低路线风险和躲藏基础风险取大的
        let low = chase.exits.flatMap(\.routes).map(\.risk).min() ?? 0.5
        return min(0.95, max(def.hideRisk, low + 0.2))
    }

    private func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    // MARK: 结果

    private func resultCard(_ r: ChaseResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: r.escaped ? "checkmark.seal.fill" : "lock.fill").font(.title2)
                    .glassText(r.escaped ? GameColor.mint : GameColor.coral)
                    .frame(width: 46, height: 46)
                    .gameGlass(Circle(), tint: r.escaped ? GameColor.mint : GameColor.coral)
                Text(r.title).font(.title3.bold()).glassText()
            }
            Text(r.text).font(.subheadline).lineSpacing(3).glassText(.white.opacity(0.9))
            Button { game.endChase() } label: {
                Text(chase.captured ? "看结局" : "回到地图").font(.headline).glassText()
                    .frame(maxWidth: .infinity).frame(height: 48).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .gameCapsule(tint: r.escaped ? GameColor.mint : GameColor.coral, interactive: true)
        }
        .padding(18)
        .gamePanel(26, tint: r.escaped ? GameColor.mint : GameColor.coral)
        .gameGlassID("chase-panel", in: ns)
        .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    // MARK: 倒计时

    private func countdown() async {
        let step = 0.1
        while left > 0, chase.result == nil {
            try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
            if Task.isCancelled { return }
            // 切到后台或别的标签时，倒计时停住
            if game.suspended { continue }
            left = max(0, left - step)
        }
        if left <= 0, game.engine?.state.chase?.result == nil {
            if let s = selected { game.resolveChase(exitID: s.exit, detour: s.detour) }
            else { game.resolveChase(exitID: nil, detour: false) }
        }
    }

    // MARK: 街景

    /// 出口在街景里的「路口」：方向朝着真实目标，近的照实画，远的画在城边
    private func gatePoint(_ x: ChaseExit) -> CLLocationCoordinate2D {
        let d = Geo.distanceKm(chase.center, x.point)
        if d < 4.5 { return x.point.coordinate }
        let km = x.kind == "metro" ? 1.2 : min(4.5, 2.5 + Double(x.id % 3) * 0.8)
        let br = Geo.bearing(chase.center, x.point)
        let lat = chase.center.lat + km / 111 * cos(br)
        let lon = chase.center.lon + km / (111 * max(0.2, cos(chase.center.lat * .pi / 180))) * sin(br)
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private func focus(on x: ChaseExit) {
        guard useAppleMap else { return }
        let g = gatePoint(x)
        let mid = CLLocationCoordinate2D(latitude: (g.latitude + chase.center.lat) / 2, longitude: (g.longitude + chase.center.lon) / 2)
        let br = Geo.bearing(chase.center, GeoPoint(lat: g.latitude, lon: g.longitude)) * 180 / .pi
        withAnimation(.easeInOut(duration: 0.8)) {
            camera = .camera(MapCamera(centerCoordinate: mid, distance: 5_500, heading: br, pitch: 64))
        }
    }

    /// 用苹果地图的路线规划画出真实街道（拿不到就画一条拐弯的折线）
    private func buildLegs() async {
        var out: [String: ChaseLeg] = [:]
        for x in chase.exits {
            let g = gatePoint(x)
            for r in x.routes {
                let id = "\(x.id)-\(r.detour)"
                var coords = fallback(to: g, bend: r.detour ? 0.35 : 0.08)
                if useAppleMap {
                    let req = MKDirections.Request()
                    req.source = MKMapItem(placemark: MKPlacemark(coordinate: chase.center.coordinate))
                    req.destination = MKMapItem(placemark: MKPlacemark(coordinate: g))
                    req.transportType = r.detour ? .walking : .automobile
                    if let resp = try? await MKDirections(request: req).calculate(), let route = resp.routes.first {
                        let n = route.polyline.pointCount
                        var cs = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: n)
                        route.polyline.getCoordinates(&cs, range: NSRange(location: 0, length: n))
                        if n > 1 { coords = cs }
                    }
                }
                out[id] = ChaseLeg(id: id, exitID: x.id, detour: r.detour, coords: coords)
                if Task.isCancelled { return }
            }
        }
        legs = out
    }

    private func fallback(to g: CLLocationCoordinate2D, bend: Double) -> [CLLocationCoordinate2D] {
        let a = chase.center.coordinate
        let dx = g.longitude - a.longitude, dy = g.latitude - a.latitude
        let m1 = CLLocationCoordinate2D(latitude: a.latitude + dy * 0.45 - dx * bend, longitude: a.longitude + dx * 0.45 + dy * bend)
        return [a, CLLocationCoordinate2D(latitude: a.latitude, longitude: m1.longitude), m1,
                CLLocationCoordinate2D(latitude: g.latitude, longitude: m1.longitude), g]
    }

    private func isSelected(_ l: ChaseLeg) -> Bool { selected?.exit == l.exitID && selected?.detour == l.detour }

    private func roadblock(_ l: ChaseLeg) -> CLLocationCoordinate2D? {
        guard !l.detour, let x = chase.exits.first(where: { $0.id == l.exitID }),
              x.routes.first(where: { !$0.detour })?.blocked == true, l.coords.count > 1 else { return nil }
        return l.coords[l.coords.count / 2]
    }

    private var streetMap: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom, .rotate, .pitch]) {
            ForEach(Array(legs.values).sorted { $0.id < $1.id }) { l in
                MapPolyline(coordinates: l.coords)
                    .stroke(isSelected(l) ? GameColor.mint : (l.detour ? GameColor.sky.opacity(0.55) : GameColor.amber.opacity(0.6)),
                            style: StrokeStyle(lineWidth: isSelected(l) ? 7 : 3.5, lineCap: .round, lineJoin: .round, dash: l.detour ? [6, 6] : []))
                if let b = roadblock(l) {
                    Annotation("路障", coordinate: b) {
                        Image(systemName: "exclamationmark.octagon.fill").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white).padding(6)
                            .background(Circle().fill(GameColor.coral))
                            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1))
                            .shadow(color: GameColor.coral, radius: pulse ? 8 : 2)
                    }
                }
            }
            ForEach(chase.exits) { x in
                Annotation(x.name, coordinate: gatePoint(x)) {
                    Image(systemName: Self.symbol(x.kind)).font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white).frame(width: 30, height: 30)
                        .background(Circle().fill(Self.color(x.kind).opacity(0.9)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1.2))
                        .shadow(color: Self.color(x.kind), radius: 6)
                        .onTapGesture {
                            let best = x.routes.min { $0.risk < $1.risk }
                            selected = (x.id, best?.detour ?? false)
                            focus(on: x)
                        }
                }
            }
            Annotation("灯塔", coordinate: chase.center.coordinate) {
                ZStack {
                    Circle().fill(GameColor.amber.opacity(0.25)).frame(width: pulse ? 64 : 34, height: pulse ? 64 : 34)
                    Image(systemName: "figure.run").font(.system(size: 14, weight: .heavy)).foregroundStyle(.black)
                        .frame(width: 30, height: 30).background(Circle().fill(GameColor.amber))
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                }
            }
            // 追捕者从四周压过来：一圈警灯
            ForEach(0..<6, id: \.self) { i in
                let ang = Double(i) / 6 * 2 * .pi + 0.4
                let km = 1.6 + Double(i % 2) * 0.7
                Annotation("", coordinate: CLLocationCoordinate2D(latitude: chase.center.lat + km / 111 * cos(ang),
                                                                  longitude: chase.center.lon + km / (111 * max(0.2, cos(chase.center.lat * .pi / 180))) * sin(ang))) {
                    Circle().fill(i % 2 == 0 ? Color.red : Color.blue).frame(width: 9, height: 9)
                        .shadow(color: i % 2 == 0 ? .red : .blue, radius: pulse ? 9 : 3)
                        .opacity(pulse == (i % 2 == 0) ? 1 : 0.4)
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls { }
    }

    // MARK: 离线示意图

    private var schematic: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height * 0.42)
            let scale = min(size.width, size.height) * 0.11   // 每公里多少点
            // 街道网格
            var grid = Path()
            let step = scale * 0.6
            var x = c.x.truncatingRemainder(dividingBy: step)
            while x < size.width { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)); x += step }
            var y = c.y.truncatingRemainder(dividingBy: step)
            while y < size.height { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)); y += step }
            ctx.stroke(grid, with: .color(.white.opacity(0.07)), lineWidth: 1)
            func pt(_ g: CLLocationCoordinate2D) -> CGPoint {
                let dx = (g.longitude - chase.center.lon) * 111 * max(0.2, cos(chase.center.lat * .pi / 180))
                let dy = (g.latitude - chase.center.lat) * 111
                return CGPoint(x: c.x + dx * scale, y: c.y - dy * scale)
            }
            for l in legs.values {
                var p = Path()
                for (i, g) in l.coords.enumerated() { i == 0 ? p.move(to: pt(g)) : p.addLine(to: pt(g)) }
                let sel = isSelected(l)
                ctx.stroke(p, with: .color(sel ? GameColor.mint : (l.detour ? GameColor.sky.opacity(0.5) : GameColor.amber.opacity(0.55))),
                           style: StrokeStyle(lineWidth: sel ? 6 : 3, lineCap: .round, lineJoin: .round, dash: l.detour ? [6, 6] : []))
                if let b = roadblock(l) {
                    let q = pt(b)
                    ctx.fill(Path(ellipseIn: CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)), with: .color(GameColor.coral))
                    var xm = Path(); xm.move(to: CGPoint(x: q.x - 4, y: q.y - 4)); xm.addLine(to: CGPoint(x: q.x + 4, y: q.y + 4))
                    xm.move(to: CGPoint(x: q.x + 4, y: q.y - 4)); xm.addLine(to: CGPoint(x: q.x - 4, y: q.y + 4))
                    ctx.stroke(xm, with: .color(.white), lineWidth: 2)
                }
            }
            for xe in chase.exits {
                let q = pt(gatePoint(xe))
                ctx.fill(Path(ellipseIn: CGRect(x: q.x - 13, y: q.y - 13, width: 26, height: 26)), with: .color(Self.color(xe.kind).opacity(0.85)))
                ctx.draw(Text(Image(systemName: Self.symbol(xe.kind))).font(.system(size: 12, weight: .bold)).foregroundColor(.black), at: q)
                ctx.draw(Text(xe.name).font(.caption2.weight(.semibold)).foregroundColor(.white.opacity(0.85)), at: CGPoint(x: q.x, y: q.y + 22))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30)), with: .color(GameColor.amber))
            ctx.draw(Text(Image(systemName: "figure.run")).font(.system(size: 14, weight: .heavy)).foregroundColor(.black), at: c)
        }
        .background(Color(red: 0.04, green: 0.05, blue: 0.09))
    }

    // MARK: 样式

    static func symbol(_ kind: String) -> String {
        switch kind {
        case "metro": return "tram.fill"
        case "port": return "ferry.fill"
        case "airport": return "airplane"
        case "safehouse": return "house.fill"
        default: return "car.fill"
        }
    }

    static func color(_ kind: String) -> Color {
        switch kind {
        case "metro": return GameColor.sky
        case "port": return GameColor.mint
        case "airport": return GameColor.amber
        case "safehouse": return GameColor.purple
        default: return Color(red: 0.6, green: 0.9, blue: 0.4)
        }
    }
}
