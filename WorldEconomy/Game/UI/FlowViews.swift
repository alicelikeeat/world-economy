import SwiftUI

// MARK: - 1.11：货物流动

enum FlowTab: String, CaseIterable, Identifiable {
    case batches, stock, markets, customs
    var id: String { rawValue }
    var title: String {
        switch self {
        case .batches: return LS("批次")
        case .stock: return LS("库存")
        case .markets: return LS("市场")
        case .customs: return LS("海关")
        }
    }
    var symbol: String {
        switch self {
        case .batches: return "shippingbox.fill"
        case .stock: return "archivebox.fill"
        case .markets: return "chart.bar.fill"
        case .customs: return "building.columns.fill"
        }
    }
    var tint: Color {
        switch self {
        case .batches: return GameColor.mint
        case .stock: return GameColor.amber
        case .markets: return GameColor.sky
        case .customs: return GameColor.purple
        }
    }
}

enum FlowStatus {
    static func name(_ s: String) -> String {
        switch s {
        case "sold": return LS("卖完")
        case "partial": return LS("部分进库存")
        case "seized": return LS("被扣")
        case "lost": return LS("丢了")
        case "dumped": return LS("已甩卖")
        case "moved": return LS("转运中")
        case "scrapped": return LS("已拆解")
        case "destroyed": return LS("已销毁")
        case "expired": return LS("过期")
        default: return s
        }
    }
    static func color(_ s: String) -> Color {
        switch s {
        case "sold": return GameColor.mint
        case "partial", "moved": return GameColor.amber
        case "seized", "lost", "expired": return GameColor.coral
        case "destroyed": return GameColor.purple
        default: return GameColor.sky
        }
    }
}

struct FlowSheet: View {
    @ObservedObject var game: GameController
    @State var tab: FlowTab = .batches
    @State private var expanded: Int?
    @State private var moving: StockLot?
    @Namespace private var ns

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 10) {
                        SheetTitle(title: LS("货物流动"), subtitle: LS("每一批货从哪来、卖到哪、剩下多少"))
                        summary(e)
                        tabBar
                        switch tab {
                        case .batches: batches(e)
                        case .stock: stock(e)
                        case .markets: markets(e)
                        case .customs: customs(e)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
        .confirmationDialog(LS("转运到哪里？"), isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
            if let lot = moving, let e = game.engine {
                ForEach(e.transferTargets(lot.id), id: \.country) { t in
                    Button(LS("{0} · 运费 {1}", LD(e.name(t.country)), Money.format(t.fee))) {
                        var msg: String?
                        game.act { eng in
                            switch eng.transferStock(lot.id, to: t.country) {
                            case .success(let m): msg = m
                            case .failure(let err): msg = err.localizedDescription
                            }
                        }
                        if let m = msg { game.showToast(m) }
                        moving = nil
                    }
                }
            }
        } message: {
            Text(LS("运过去要 6 天，到了再慢慢卖。只列出还没饱和的地方。"))
        }
    }

    // MARK: 顶部汇总

    private func summary(_ e: GameEngine) -> some View {
        let f = e.flow
        let onWay = e.state.routes.filter { $0.outbound }.count
        return HStack(spacing: 0) {
            stat(LS("在路上"), LS("{0} 批", onWay), GameColor.mint)
            stat(LS("库存"), Money.format(e.stockValue()), f.stock.isEmpty ? .white : GameColor.amber)
            stat(LS("仓储费"), LS("{0}/天", Money.format(e.dailyStorageFees)), e.dailyStorageFees > 0 ? GameColor.coral : .white)
            stat(LS("回收"), Money.format(f.recovered), GameColor.sky)
        }
        .sheetCard()
    }

    private func stat(_ l: String, _ v: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text(LD(v)).font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).glassText(c)
            Text(LD(l)).font(.caption2).glassText(.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(FlowTab.allCases) { t in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { tab = t }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.symbol).font(.system(size: 15, weight: .semibold))
                        Text(LD(t.title)).font(.caption2.weight(.semibold)).lineLimit(1)
                    }
                    .glassText(tab == t ? t.tint : .white.opacity(0.75))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background {
                        if tab == t {
                            Capsule().fill(t.tint.opacity(0.16))
                                .overlay(Capsule().strokeBorder(t.tint.opacity(0.5), lineWidth: 0.7))
                                .matchedGeometryEffect(id: "flowtab", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(GlassPressStyle())
            }
        }
        .padding(4)
        .gameCapsule(interactive: true)
    }

    private func empty(_ s: String) -> some View {
        Text(LD(s)).font(.subheadline).glassText(.white.opacity(0.8)).sheetCard()
    }

    // MARK: 批次

    @ViewBuilder
    private func batches(_ e: GameEngine) -> some View {
        let list = Array(e.flow.batches.reversed().prefix(40))
        if list.isEmpty {
            empty(LS("还没有货送到。第一批货送达以后，这里会记下它的去向。"))
        }
        ForEach(list) { b in batchCard(e, b) }
    }

    private func batchCard(_ e: GameEngine, _ b: CargoBatch) -> some View {
        let g = e.cfg.good(b.good)
        let open = expanded == b.id
        let c = FlowStatus.color(b.status)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { expanded = open ? nil : b.id }
            } label: {
                HStack(spacing: 10) {
                    Text(LD(g?.emoji ?? "📦")).font(.system(size: 20))
                        .frame(width: 36, height: 36).gameGlass(Circle(), tint: b.smuggling ? GameColor.purple : GameColor.mode(b.mode))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(LD(g?.name ?? b.good)) · \(LD(e.name(b.origin))) → \(LD(b.city ?? LD(e.name(b.dest))))").font(.subheadline.weight(.semibold)).lineLimit(1).glassText()
                        Text(LS("第 {0} 天 · {1}{2} · 货值 {3}", b.day, b.mode.name, b.smuggling ? LS(" · 走私") : "", Money.format(b.value))).font(.caption).glassText(.white.opacity(0.7))
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(LD(FlowStatus.name(b.status))).font(.caption2.weight(.bold)).glassText(c)
                            .padding(.horizontal, 8).padding(.vertical, 3).gameCapsule(tint: c)
                        Text(LD(Money.format(b.earned))).font(.caption.weight(.semibold)).monospacedDigit().glassText(b.earned > 0 ? GameColor.mint : .white.opacity(0.6))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(GlassPressStyle())
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(b.trail.enumerated()), id: \.offset) { i, t in
                        HStack(alignment: .top, spacing: 8) {
                            Circle().fill(i == b.trail.count - 1 ? c : .white.opacity(0.5)).frame(width: 7, height: 7).padding(.top, 5)
                            Text(LD(t)).font(.caption).glassText(.white.opacity(0.85))
                        }
                    }
                    if b.value > 0 {
                        ProgressView(value: min(1, b.earned / b.value)).tint(c)
                        Text(LS("到手 {0}%", Int((min(1, b.earned / b.value) * 100).rounded()))).font(.caption2).glassText(.white.opacity(0.65))
                    }
                }
                .padding(.leading, 46)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .sheetCard(tint: b.smuggling ? GameColor.purple : nil)
    }

    // MARK: 库存

    @ViewBuilder
    private func stock(_ e: GameEngine) -> some View {
        let lots = e.flow.stock.sorted { ($0.expiresDay ?? Int.max) < ($1.expiresDay ?? Int.max) }
        if lots.isEmpty {
            empty(LS("没有积压的货。同一个国家送同一种货太多时，卖不掉的会进这里。"))
        } else {
            Text(LS("库存会慢慢卖掉，但每天要交仓储费，有的货会过期。自己在那个国家有货仓、码头或车队站，仓储费便宜很多，保质期也更长。"))
                .font(.caption).glassText(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
        }
        ForEach(lots) { lot in lotCard(e, lot) }
    }

    private func lotCard(_ e: GameEngine, _ lot: StockLot) -> some View {
        let g = e.cfg.good(lot.good)
        let own = e.hasOwnWarehouse(lot.country)
        let fee = lot.value * (own ? (e.flowDef?.feeOwnWarehouse ?? 0) : (e.flowDef?.feeRented ?? 0))
        let left = lot.expiresDay.map { $0 - e.state.dayInt }
        let spectator = e.state.isSpectator
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(LD(g?.emoji ?? "📦")).font(.system(size: 20)).frame(width: 36, height: 36).gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(LD(g?.name ?? lot.good)) · \(lot.city ?? LD(e.name(lot.country)))").font(.subheadline.weight(.semibold)).glassText()
                    Text(LS("{0} · {1} · 每天 {2}", LD(e.name(lot.country)), own ? LS("自己的仓库") : LS("租的仓库"), Money.format(fee))).font(.caption).glassText(.white.opacity(0.7))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(LD(Money.format(lot.value))).font(.subheadline.weight(.bold)).monospacedDigit().glassText(GameColor.amber)
                    if let t = lot.transitUntil, t > e.state.dayInt {
                        Text(LS("转运中，{0} 天到", t - e.state.dayInt)).font(.caption2).glassText(GameColor.sky)
                    } else if let l = left {
                        Text(LD(l <= 10 ? LS("{0} 天后过期", max(0, l)) : LS("还能放 {0} 天", l))).font(.caption2).glassText(l <= 10 ? GameColor.coral : .white.opacity(0.65))
                    } else {
                        Text(LS("不会过期")).font(.caption2).glassText(.white.opacity(0.65))
                    }
                }
            }
            if lot.transitUntil == nil || (lot.transitUntil ?? 0) <= e.state.dayInt {
                HStack(spacing: 6) {
                    ForEach(e.stockOptions(lot), id: \.self) { k in
                        Button { handle(k, lot) } label: {
                            Text(LD(label(k, lot, e))).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                                .glassText(tint(k)).frame(maxWidth: .infinity).frame(height: 32).contentShape(Capsule())
                        }
                        .buttonStyle(GlassPressStyle())
                        .gameCapsule(tint: tint(k), interactive: true)
                        .disabled(spectator)
                        .opacity(spectator ? 0.45 : 1)
                    }
                }
            }
        }
        .sheetCard(tint: lot.smuggling ? GameColor.purple : nil)
    }

    private func label(_ k: String, _ lot: StockLot, _ e: GameEngine) -> String {
        let f = e.flowDef
        switch k {
        case "dump": return LS("甩卖 {0}", Money.format(lot.value * (f?.dumpShare ?? 0.5)))
        case "transfer": return LS("转运")
        case "scrap": return LS("拆解 {0}", Money.format(lot.value * (f?.scrapShare ?? 0.3)))
        default: return LS("销毁")
        }
    }

    private func tint(_ k: String) -> Color {
        switch k {
        case "dump": return GameColor.amber
        case "transfer": return GameColor.sky
        case "scrap": return GameColor.mint
        default: return GameColor.coral
        }
    }

    private func handle(_ k: String, _ lot: StockLot) {
        switch k {
        case "transfer":
            if game.engine?.transferTargets(lot.id).isEmpty == true { game.showToast(LS("现在没有还卖得动这批货的地方")) } else { moving = lot }
        default:
            var msg: String?
            game.act { e in
                let r: Result<String, GameEngine.ActionError>
                switch k {
                case "dump": r = e.dumpStock(lot.id)
                case "scrap": r = e.scrapStock(lot.id)
                default: r = e.destroyStock(lot.id)
                }
                switch r {
                case .success(let m): msg = m
                case .failure(let err): msg = err.localizedDescription
                }
            }
            if let m = msg { game.showToast(m) }
        }
    }

    // MARK: 市场

    @ViewBuilder
    private func markets(_ e: GameEngine) -> some View {
        let rows = e.flow.glut.compactMap { (k, _) -> (String, String, Double)? in
            let p = k.split(separator: "|").map(String.init)
            guard p.count == 2 else { return nil }
            return (p[0], p[1], e.glutLevel(p[0], p[1]))
        }.sorted { $0.2 > $1.2 }
        Text(LS("同一个国家同一种货送得越多，市场越饱和。超过满格以后，到货只能卖掉一部分。换一种货，或者在那个国家多开几个城市的点，都能多卖一些。"))
            .font(.caption).glassText(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
        if rows.isEmpty { empty(LS("现在哪里都不饱和。")) }
        ForEach(Array(rows.prefix(30).enumerated()), id: \.offset) { _, r in
            let g = e.cfg.good(r.1)
            let c: Color = r.2 >= 1 ? GameColor.coral : r.2 >= 0.7 ? GameColor.amber : GameColor.mint
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(Flags.emoji(r.0)) \(LD(e.name(r.0))) · \(g?.emoji ?? "") \(LD(g?.name ?? r.1))").font(.subheadline.weight(.semibold)).lineLimit(1).glassText()
                    Spacer()
                    Text(LD(r.2 >= 1 ? LS("下批卖 {0}%", Int((e.sellShare(r.0, r.1) * 100).rounded())) : LS("还卖得动"))).font(.caption.weight(.semibold)).glassText(c)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.12))
                        Capsule().fill(c.gradient).frame(width: geo.size.width * min(1, r.2 / 1.6))
                        Rectangle().fill(.white.opacity(0.7)).frame(width: 1.5).offset(x: geo.size.width / 1.6)
                    }
                }
                .frame(height: 7)
            }
            .sheetCard()
        }
    }

    // MARK: 海关

    @ViewBuilder
    private func customs(_ e: GameEngine) -> some View {
        let pts = e.customsPoints
        Text(LS("货船和货机到港要排队过海关。一下子到太多批，去那里的车船会变慢；不过检查员忙不过来，走私货被查的概率也会低一点。"))
            .font(.caption).glassText(.white.opacity(0.75)).frame(maxWidth: .infinity, alignment: .leading)
        if pts.isEmpty { empty(LS("现在各个港口都不排队。")) }
        ForEach(pts, id: \.country) { p in
            let c: Color = p.jammed ? GameColor.coral : GameColor.purple
            HStack(spacing: 10) {
                Image(systemName: p.jammed ? "exclamationmark.triangle.fill" : "building.columns.fill").glassText(c)
                    .frame(width: 36, height: 36).gameGlass(Circle(), tint: c)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LS("{0} {1} 海关", Flags.emoji(p.country), p.city)).font(.subheadline.weight(.semibold)).glassText()
                    Text(LD(p.jammed ? LS("堵了：车船慢 {0}%，走私被查少 {1}%", Int(((1 - e.queueSpeed(p.country)) * 100).rounded()), Int(((1 - e.queueInspect(p.country)) * 100).rounded())) : LS("在排队，还没堵")))
                        .font(.caption).glassText(.white.opacity(0.7))
                }
                Spacer()
                Text(LD(String(format: LS("%.1f 批"), p.queue))).font(.subheadline.weight(.bold)).monospacedDigit().glassText(c)
            }
            .sheetCard(tint: p.jammed ? GameColor.coral : nil)
        }
    }
}
