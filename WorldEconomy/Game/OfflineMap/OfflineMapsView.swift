import SwiftUI

// MARK: - 离线地图设置页
// 两部分：苹果地图的街区快照（自动缓存），和按城市下载的开源离线地图。

struct OfflineMapsView: View {
    /// 正在进行的对局（有的话，优先列出安全屋所在的城市）
    var engine: GameEngine? = nil
    var game: GameController? = nil
    /// 放在别的导航栈里（设置页推进来）时不再套一层
    var embedded = false

    @ObservedObject private var packs = OfflinePackManager.shared
    @ObservedObject private var cache = MapSnapshotCache.shared
    @ObservedObject private var net = NetworkStatus.shared
    @State private var auto = MapSnapshotCache.shared.autoCache
    @State private var search = ""
    @State private var pick: PlaceDef?
    @State private var radius: PackRadius = .district
    @State private var note: String?
    @State private var confirmClear = false

    var body: some View {
        if embedded { content } else { NavigationStack { content }.preferredColorScheme(.dark) }
    }

    private var content: some View {
            ScrollView {
                GlassGroup(spacing: 12) {
                    VStack(spacing: 12) {
                        intro
                        snapshotCard
                        downloadCard
                        packsCard
                        creditCard
                    }
                    .padding(16).padding(.bottom, 20)
                }
            }
            .background(StarfieldBackground().ignoresSafeArea())
            .navigationTitle(LS("离线地图"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { packs.start() }
            .confirmationDialog(LS("清空所有街区快照？"), isPresented: $confirmClear, titleVisibility: .visible) {
                Button(LS("清空"), role: .destructive) { cache.clear() }
            } message: { Text(LS("联网时会按需要重新拍。")) }
    }

    // MARK: 说明

    private var intro: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: net.online ? "wifi" : "wifi.slash").font(.headline)
                .glassText(net.online ? GameColor.mint : GameColor.amber)
                .frame(width: 40, height: 40).gameGlass(Circle(), tint: net.online ? GameColor.mint : GameColor.amber)
            VStack(alignment: .leading, spacing: 4) {
                Text(LD(net.online ? LS("现在在线：用苹果 3D 地图") : LS("现在离线：用手机里存好的地图"))).font(.subheadline.weight(.bold)).glassText()
                Text(LS("苹果不让别的 app 下载它的离线地图，所以这里有两种办法：联网时自动拍下你据点所在街区和常走航线的苹果地图；或者按城市下载开源地图，断网也能随意缩放。断网时游戏会自动切换。"))
                    .font(.caption).glassText(.white.opacity(0.78)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .sheetCard()
    }

    // MARK: 快照

    private var snapshotCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(LS("苹果地图街区快照"), systemImage: "camera.viewfinder").font(.headline).glassText(GameColor.sky)
                Spacer()
                Text(LS("{0} 张 · {1}", cache.entries.count, mb(Double(cache.totalBytes)))).font(.caption.weight(.semibold)).monospacedDigit().glassText(.white.opacity(0.75))
            }
            Toggle(isOn: Binding(get: { auto }, set: { auto = $0; cache.autoCache = $0 })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("联网时自动缓存")).font(.subheadline.weight(.semibold)).glassText()
                    Text(LS("安全屋所在的街区和送货最多的航线，省电模式下不拍")).font(.caption2).glassText(.white.opacity(0.7))
                }
            }
            .tint(GameColor.sky)
            if let w = cache.working {
                HStack(spacing: 8) {
                    ProgressView().tint(GameColor.sky)
                    Text(LS("正在拍：{0}", w)).font(.caption).glassText(.white.opacity(0.8))
                }
            }
            if !cache.cities.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(cache.cities.prefix(12)) { e in
                            VStack(alignment: .leading, spacing: 4) {
                                CitySnapshotThumb(country: e.country, city: e.title, height: 84).frame(width: 120)
                                Text(LD(e.title)).font(.caption2.weight(.semibold)).lineLimit(1).glassText()
                            }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                if let e = engine {
                    Button {
                        Task { await cache.refresh(for: e, limit: 12, force: true) }
                    } label: {
                        Label(LS("现在缓存我的据点"), systemImage: "arrow.down.circle").font(.footnote.weight(.semibold)).glassText()
                            .frame(maxWidth: .infinity).padding(.vertical, 10).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .disabled(!net.online || cache.working != nil)
                    .gameCapsule(tint: GameColor.sky, interactive: true)
                }
                if !cache.entries.isEmpty {
                    Button { confirmClear = true } label: {
                        Label(LS("清空"), systemImage: "trash").font(.footnote.weight(.semibold)).glassText(GameColor.coral)
                            .padding(.horizontal, 16).padding(.vertical, 10).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(interactive: true)
                }
            }
        }
        .sheetCard(tint: GameColor.sky)
    }

    // MARK: 下载

    private var suggestions: [PlaceDef] {
        let q = search.trimmingCharacters(in: .whitespaces)
        let cities = PlacesData.shared.all.filter { $0.kind == .city }
        if !q.isEmpty {
            return Array(cities.filter { $0.name.localizedCaseInsensitiveContains(q) || WorldData.shared.country($0.country)?.name.contains(q) == true }
                .sorted { $0.importance > $1.importance }.prefix(12))
        }
        // 先列出安全屋所在的城市
        var out: [PlaceDef] = []
        if let e = engine {
            for h in e.state.safehouses {
                guard let p = h.point else { continue }
                if let c = cities.filter({ $0.country == h.country }).min(by: { Geo.distanceKm($0.point, p) < Geo.distanceKm($1.point, p) }),
                   !out.contains(where: { $0.id == c.id }) { out.append(c) }
            }
        }
        if out.isEmpty {
            out = Array(cities.filter(\.capital).sorted { $0.importance > $1.importance }.prefix(8))
        }
        return Array(out.prefix(10))
    }

    private var downloadCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(LS("下载开源离线地图"), systemImage: "square.and.arrow.down.on.square").font(.headline).glassText(GameColor.mint)
            Text(LS("按城市下载 OpenStreetMap 街道图。每次下载不超过 3000 块地图、50 MB，一次下一个城市。"))
                .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            TextField(LS("搜索城市"), text: $search)
                .textFieldStyle(.plain).padding(.horizontal, 12).padding(.vertical, 9).gameCapsule()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(suggestions) { p in
                        let on = pick?.id == p.id
                        Button { pick = p; note = nil } label: {
                            VStack(spacing: 1) {
                                Text(LD(p.name)).font(.caption.weight(.bold)).lineLimit(1)
                                Text(LD(WorldData.shared.country(p.country)?.name ?? p.country)).font(.system(size: 9)).lineLimit(1)
                            }
                            .glassText(on ? GameColor.mint : .white)
                            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: on ? GameColor.mint : nil, interactive: true)
                    }
                }
            }
            GlassGroup(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(PackRadius.allCases) { r in
                        Button { radius = r } label: {
                            Text(LD(r.name)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                .glassText(radius == r ? GameColor.mint : .white.opacity(0.85))
                                .frame(maxWidth: .infinity).padding(.vertical, 8).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: radius == r ? GameColor.mint : nil, interactive: true)
                    }
                }
            }
            if let p = pick {
                let est = OfflineMapSource.estimate(center: p.point, radiusKm: radius.rawValue)
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(LD(p.name)) · \(LD(radius.name))").font(.subheadline.weight(.semibold)).glassText()
                        Text(LS("约 {0} 块地图 · 约 {1}", est.tiles, mb(est.megabytes * 1_048_576))).font(.caption2).monospacedDigit()
                            .glassText(est.allowed ? .white.opacity(0.75) : GameColor.coral)
                    }
                    Spacer()
                    Button {
                        note = packs.download(city: p.name, country: p.country, center: p.point, radius: radius)
                        if note == nil { note = LS("开始下载{0}", p.name); pick = nil }
                    } label: {
                        Label(LS("下载"), systemImage: "arrow.down").font(.subheadline.weight(.bold)).glassText()
                            .padding(.horizontal, 16).padding(.vertical, 9).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .disabled(!est.allowed || !net.online)
                    .gameCapsule(tint: GameColor.mint, interactive: true)
                }
            }
            if let note { Text(LD(note)).font(.caption).glassText(GameColor.amber) }
        }
        .sheetCard(tint: GameColor.mint)
    }

    // MARK: 已下载

    private var packsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(LS("已下载的城市"), systemImage: "map").font(.headline).glassText()
                Spacer()
                Text(LD(mb(Double(packs.totalBytes)))).font(.caption.weight(.semibold)).monospacedDigit().glassText(.white.opacity(0.75))
            }
            if packs.list.isEmpty {
                Text(LD(packs.ready || packs.demo != nil ? LS("还没有。挑一座城市下载，断网追击时就能看到真实街道。") : LS("正在读取…")))
                    .font(.caption).glassText(.white.opacity(0.7))
            }
            ForEach(packs.list) { p in AnyView(packRow(p)) }
        }
        .sheetCard()
    }

    private func packRow(_ p: PackInfo) -> some View {
        let (txt, color): (String, Color) = {
            switch p.status {
            case .complete: return (LS("已下载，离线可用"), GameColor.mint)
            case .downloading: return (LS("下载中 {0}%", Int(p.progress * 100)), GameColor.sky)
            case .paused: return (LS("已暂停 {0}%", Int(p.progress * 100)), GameColor.amber)
            case .failed: return (p.error ?? LS("下载出错"), GameColor.coral)
            case .tooBig: return (LS("超过 50 MB，已停下"), GameColor.coral)
            }
        }()
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: p.status == .complete ? "checkmark.seal.fill" : "map.fill").font(.subheadline.weight(.bold))
                    .glassText(color).frame(width: 34, height: 34).gameGlass(Circle(), tint: color)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(LD(p.context.city)) · \(WorldData.shared.country(p.context.country)?.name ?? p.context.country)").font(.subheadline.weight(.semibold)).glassText()
                    Text(LS("半径 {0} 公里 · {1} · {2}", Int(p.context.radiusKm), mb(Double(p.bytes)), txt)).font(.caption2).monospacedDigit().glassText(.white.opacity(0.75))
                }
                Spacer()
                if p.status == .downloading {
                    smallButton("pause.fill") { packs.pause(p.id) }
                } else if p.status == .paused || p.status == .failed {
                    smallButton("play.fill") { note = packs.resume(p.id) }
                }
                smallButton("trash", tint: GameColor.coral) { packs.delete(p.id) }
            }
            if p.status == .downloading || p.status == .paused {
                ProgressView(value: p.progress).tint(color)
            }
        }
        .padding(.vertical, 4)
    }

    private func smallButton(_ symbol: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.caption.weight(.bold)).glassText(tint)
                .frame(width: 32, height: 32).contentShape(Circle())
        }
        .buttonStyle(GlassPressStyle())
        .gameGlass(Circle(), interactive: true)
    }

    // MARK: 署名

    private var creditCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LS("地图来源")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.8))
            Text(LS("在线：Apple 地图。离线快照：Apple 地图。开源离线地图：{0}。{1}", OfflineMapSource.attribution, OfflineMapSource.license))
                .font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
        }
        .sheetCard()
    }

    private func mb(_ bytes: Double) -> String {
        let m = bytes / 1_048_576
        return m < 10 ? String(format: "%.1f MB", m) : "\(Int(m.rounded())) MB"
    }
}
