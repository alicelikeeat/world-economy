import SwiftUI

// MARK: - 帝国面板：代理人、股市、商战、城市据点
// 1.5 新玩法都在这里。四个分页用一条玻璃分段条切换。

enum EmpireTab: String, CaseIterable, Identifiable {
    case operatives, faith, market, rivals, cities, bases, underworld, nation
    var id: String { rawValue }
    var title: String {
        switch self {
        case .operatives: return LS("代理人")
        case .faith: return LS("教团")
        case .market: return LS("股市")
        case .rivals: return LS("商战")
        case .cities: return LS("据点")
        case .bases: return LS("基地")
        case .underworld: return LS("江湖")
        case .nation: return LS("国家")
        }
    }
    var symbol: String {
        switch self {
        case .operatives: return "person.2.badge.key.fill"
        case .faith: return "water.waves"
        case .market: return "chart.line.uptrend.xyaxis"
        case .rivals: return "flag.2.crossed.fill"
        case .cities: return "building.2.fill"
        case .bases: return "house.lodge.fill"
        case .underworld: return "globe.asia.australia.fill"
        case .nation: return "flag.fill"
        }
    }
    var tint: Color {
        switch self {
        case .operatives: return GameColor.purple
        case .faith: return GameColor.sky
        case .market: return GameColor.mint
        case .rivals: return GameColor.coral
        case .cities: return GameColor.amber
        case .bases: return GameColor.amber
        case .underworld: return GameColor.sky
        case .nation: return GameColor.mint
        }
    }
}

struct EmpireSheet: View {
    @ObservedObject var game: GameController
    @State var tab: EmpireTab = .operatives
    @Namespace private var ns

    var body: some View {
        ScrollView {
            if let e = game.engine {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        SheetTitle(title: LS("帝国"), subtitle: e.state.isSpectator ? LS("旁观模式：每一页都能看，决定由 AI 替各集团做。想插手就用干预点。") : LS("人手、资本、对手和城市里的据点。"))
                        tabBar
                        switch tab {
                        case .operatives: OperativesPane(game: game, e: e)
                        case .faith: FaithPane(game: game, e: e)
                        case .market: MarketPane(game: game, e: e)
                        case .rivals: RivalsPane(game: game, e: e)
                        case .cities: CitiesPane(game: game, e: e)
                        case .bases: BasesPane(game: game, e: e)
                        case .underworld: UnderworldPane(game: game, e: e)
                        case .nation: NationPane(game: game, e: e)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(EmpireTab.allCases) { t in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { tab = t }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.symbol).font(.system(size: 15, weight: .semibold))
                        Text(LD(t.title)).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .glassText(tab == t ? t.tint : .white.opacity(0.75))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background {
                        if tab == t {
                            Capsule().fill(t.tint.opacity(0.16))
                                .overlay(Capsule().strokeBorder(t.tint.opacity(0.5), lineWidth: 0.7))
                                .matchedGeometryEffect(id: "tab", in: ns)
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
}

// MARK: 共用小件

extension View {
    func empireCard(tint: Color? = nil) -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22, tint: tint).glassEntrance()
    }
}

struct PaneHeader: View {
    let title: String
    let symbol: String
    let color: Color
    var trailing: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).glassText(color)
            Text(LD(title)).font(.headline).glassText()
            Spacer()
            if let trailing { Text(LD(trailing)).font(.caption.weight(.semibold)).monospacedDigit().glassText(.white.opacity(0.7)) }
        }
    }
}

struct MiniGlassButton: View {
    let title: String
    var enabled = true
    var tint: Color? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(LD(title)).font(.caption.weight(.semibold)).lineLimit(1).glassText(enabled ? .white : .white.opacity(0.45))
                .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: enabled ? tint : nil, interactive: true)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var color: Color = .white
    var body: some View {
        Group {
            if let symbol { Label(LD(text), systemImage: symbol) } else { Text(LD(text)) }
        }
        .font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75).glassText(color)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .gameCapsule()
    }
}

/// 玻璃小折线（股价）
struct GlassSparkline: View {
    let values: [Double]
    let color: Color
    var body: some View {
        GeometryReader { g in
            let v = values.suffix(90)
            let lo = v.min() ?? 0, hi = v.max() ?? 1
            let span = max(1e-9, hi - lo)
            let pts = v.enumerated().map { i, x in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(1, v.count - 1)),
                        y: g.size.height * (1 - CGFloat((x - lo) / span)))
            }
            ZStack {
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: CGPoint(x: f.x, y: g.size.height))
                    pts.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: pts.last?.x ?? 0, y: g.size.height))
                }
                .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let f = pts.first else { return }
                    p.move(to: f)
                    pts.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .shadow(color: color.opacity(0.6), radius: 3)
            }
        }
    }
}

// MARK: 代理人

private struct OperativesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var sending: Operative?
    @State private var moving: Operative?
    @State private var purging: Operative?

    var body: some View {
        VStack(spacing: 12) {
            team
            recruitsCard
        }
        .confirmationDialog(moving.map { LS("把{0}换到哪里？", $0.codename) } ?? "", isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
            if let o = moving {
                ForEach(e.reassignTargets(o), id: \.self) { c in
                    Button(LD(e.name(c))) { game.act { $0.reassign(o.id, to: c) } }
                }
                Button(LS("取消"), role: .cancel) {}
            }
        } message: {
            Text(LS("换岗花 {0}，忠诚会掉一点，但对手的人就找不到他了。", Money.format(e.opDef.reassignCost ?? 2)))
        }
        .confirmationDialog(purging.map { LS("清除{0}？", $0.codename) } ?? "", isPresented: Binding(get: { purging != nil }, set: { if !$0 { purging = nil } }), titleVisibility: .visible) {
            if let o = purging {
                Button(LS("付 {0} 封口费，让他离开", Money.format(e.purgeCost(o))), role: .destructive) { game.act { $0.purge(o.id) } }
                Button(LS("取消"), role: .cancel) {}
            }
        } message: {
            Text(LS("给一笔封口费，让他永远离开这一行。分量越重的人动静越大，知道的秘密多的话，可能还会漏一点风声。"))
        }
        .confirmationDialog(sending.map { LS("派{0}去做什么？", $0.codename) } ?? "", isPresented: Binding(get: { sending != nil }, set: { if !$0 { sending = nil } }), titleVisibility: .visible) {
            if let o = sending {
                ForEach(e.missions(for: o)) { m in
                    let target = missionTarget(o, m.id)
                    let reason = e.canSend(o.id, m.id, target: target)
                    Button(LS("{0} · {1} · 成功率 {2}%{3}", m.name, LD(e.name(target)), Int(e.missionChance(o, m.id, target: target) * 100), reason.map { LS("（{0}）", $0) } ?? "")) {
                        if let reason { game.showToast(reason) } else { game.act { _ = $0.send(o.id, m.id, target: target, rival: rivalFor(o, m.id)) } }
                    }
                }
                Button(LS("取消"), role: .cancel) {}
            }
        } message: {
            if let o = sending { let s = e.opDef.specialty(o.specialty); Text(LS("{0}：{1}", s.name, s.text)) }
        }
    }

    private func missionTarget(_ o: Operative, _ kind: String) -> String {
        guard kind == "branch" else { return o.country }
        let nbs = [o.country] + (e.def(o.country)?.neighbors ?? [])
        return nbs.min { (e.cstate($0)?.penetration ?? 1) < (e.cstate($1)?.penetration ?? 1) } ?? o.country
    }

    private func rivalFor(_ o: Operative, _ kind: String) -> String? {
        guard kind == "sabotage" || kind == "intel" || kind == "infiltrate" else { return nil }
        return e.rivalsIn(o.country).first?.id ?? e.rivalsAlive.first?.id
    }

    private var team: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("你的人"), symbol: "person.2.fill", color: GameColor.purple, trailing: "\(e.activeOperatives.count)/\(e.opMaxCount)")
            Text(LS("街面上有律师、黑客、海关内线、金融高手、魅力特工和间谍；你在一个国家站得越稳，越能找到市政官员、省长、科技大亨、CEO、部长，甚至总统。忠诚只看得到大概，想看清就派人监视。对手会来挖人，背叛前通常有征兆：汇报变少、账目不对、和陌生人吃饭。"))
                .font(.caption).glassText(.white.opacity(0.75))
            if e.operatives.isEmpty {
                Text(LS("还没有雇人。下面是这个月能找到的人选。")).font(.caption).glassText(.white.opacity(0.6))
            }
            ForEach(e.operatives) { o in AnyView(row(o)) }
        }
        .empireCard(tint: GameColor.purple)
    }

    private func statusText(_ o: Operative) -> (String, Color) {
        switch o.status {
        case .idle: return (LS("待命 · {0}", LD(e.name(o.country))), GameColor.mint)
        case .mission:
            let m = o.mission.flatMap { e.opDef.mission($0.kind) }
            let left = max(0, (o.mission?.endsDay ?? 0) - e.state.dayInt)
            return (LS("{0}中 · 还有 {1} 天", m?.name ?? LS("任务"), left), GameColor.amber)
        case .arrested: return (LS("被捕 · {0}", LD(e.name(o.country))), GameColor.coral)
        case .defected: return (LS("已叛变"), GameColor.coral)
        }
    }

    private func row(_ o: Operative) -> some View {
        let s = e.opDef.specialty(o.specialty)
        let st = statusText(o)
        let loyal = o.loyalty >= 60 ? GameColor.mint : o.loyalty >= 35 ? GameColor.amber : GameColor.coral
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: s.symbol).font(.system(size: 14, weight: .bold)).glassText(GameColor.purple)
                    .frame(width: 34, height: 34).gameGlass(Circle(), tint: GameColor.purple)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(LD(o.codename)).font(.subheadline.weight(.bold)).glassText()
                        Text(LD(s.name)).font(.caption2.weight(.semibold)).glassText(s.level > 1 ? GameColor.amber : GameColor.purple)
                        if let f = e.faithDef(o.faith) {
                            Image(systemName: f.symbol).font(.caption2).glassText(FaithPane.color(f.color))
                        }
                        if o.doubleAgent == true { Image(systemName: "theatermasks").font(.caption2).glassText(GameColor.sky) }
                    }
                    Text(LD(st.0)).font(.caption2).glassText(st.1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(LS("身手 {0}", Int(o.skill * 100))).font(.caption2.weight(.semibold)).monospacedDigit().glassText()
                    Text(LS("日薪 {0}", Money.format(o.salary))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.65))
                }
            }
            let watched = e.isWatched(o)
            let band = LoyaltyBand.of(o.loyalty)
            HStack(spacing: 8) {
                Text(LS("忠诚")).font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: (watched ? o.loyalty : (o.loyalty / 10).rounded() * 10) / 100, color: loyal, height: 6)
                Text(LD(watched ? "\(Int(o.loyalty))" : band.name)).font(.caption2.weight(.bold)).monospacedDigit().glassText(loyal)
                    .frame(width: 34, alignment: .trailing)
            }
            if watched || (o.secrets ?? 0) > 0 || (o.ambition ?? 0) > 0.5 {
                HStack(spacing: 10) {
                    if watched { Label(LS("监视到第 {0} 天", o.watchedUntil ?? 0), systemImage: "eye.fill").glassText(GameColor.sky) }
                    if (o.secrets ?? 0) > 0 { Label(LS("共同秘密 {0}", o.secrets ?? 0), systemImage: "lock.fill").glassText(GameColor.purple) }
                    if (o.ambition ?? 0) > 0.5 { Label(LS("野心大"), systemImage: "flame.fill").glassText(GameColor.amber) }
                }
                .font(.caption2).lineLimit(1)
            }
            let signs = e.signs(o)
            if !signs.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(signs, id: \.self) { t in
                        Label(LD(t), systemImage: "exclamationmark.triangle.fill").font(.caption2).glassText(o.turningDay != nil ? GameColor.coral : GameColor.amber)
                    }
                }
            }
            if o.status == .idle || o.status == .mission {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if o.status == .idle { MiniGlassButton(title: LS("派任务"), tint: GameColor.amber) { sending = o } }
                        MiniGlassButton(title: LS("加薪 {0}", Money.format(e.raiseCost(o))), enabled: e.state.cash >= e.raiseCost(o), tint: GameColor.mint) {
                            game.act { _ = $0.raise(o.id) }
                        }
                        MiniGlassButton(title: LS("分红 {0}", Money.format(e.bonusCost(o))), enabled: e.canBonus(o) == nil, tint: GameColor.mint) {
                            if let r = e.canBonus(o) { game.showToast(r) } else { game.act { $0.bonus(o.id) } }
                        }
                        if !watched {
                            MiniGlassButton(title: LS("监视 {0}", Money.format(e.watchCost(o))), enabled: e.state.cash >= e.watchCost(o), tint: GameColor.sky) {
                                game.act { $0.watch(o.id) }
                            }
                        }
                        if s.canMove {
                            MiniGlassButton(title: LS("换岗"), enabled: e.canReassign(o) == nil) {
                                if let r = e.canReassign(o) { game.showToast(r) } else { moving = o }
                            }
                        }
                        MiniGlassButton(title: LS("清除"), tint: GameColor.coral) { purging = o }
                        MiniGlassButton(title: LS("解雇")) { game.act { $0.dismiss(o.id) } }
                    }
                }
            } else if o.status == .arrested {
                HStack(spacing: 6) {
                    if o.rescueTried != true {
                        MiniGlassButton(title: LS("营救 {0}", Money.format(e.rescueCost(o))), enabled: e.state.cash >= e.rescueCost(o), tint: GameColor.mint) {
                            game.act { $0.rescue(o.id) }
                        }
                    }
                    Spacer()
                    MiniGlassButton(title: LS("从名单划掉")) { game.act { $0.dismiss(o.id) } }
                }
            } else {
                HStack(spacing: 6) {
                    let r = e.canWinBack(o)
                    MiniGlassButton(title: LS("策反回来 {0} · {1}%", Money.format(e.winBackCost(o)), Int(e.winBackChance(o) * 100)), enabled: r == nil, tint: GameColor.sky) {
                        if let r { game.showToast(r) } else { game.act { $0.winBack(o.id) } }
                    }
                    Spacer()
                    MiniGlassButton(title: LS("从名单划掉")) { game.act { $0.dismiss(o.id) } }
                }
            }
        }
        .padding(10)
        .gamePanel(16)
    }

    private var recruitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("可招的人"), symbol: "person.badge.plus", color: GameColor.amber,
                       trailing: LS("{0} 天后换一批", max(0, e.opDef.refreshDays - (e.state.dayInt - (e.state.recruitsDay ?? 0)))))
            ForEach(e.recruits) { o in
                let s = e.opDef.specialty(o.specialty)
                let reason = e.canHire(o)
                HStack(spacing: 10) {
                    Image(systemName: s.symbol).font(.system(size: 13, weight: .bold)).glassText(GameColor.amber)
                        .frame(width: 30, height: 30).gameGlass(Circle(), tint: GameColor.amber)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text("\(LD(o.codename)) · \(LD(s.name))").font(.footnote.weight(.semibold)).glassText(s.level > 1 ? GameColor.amber : .white)
                            if let f = e.faithDef(o.faith) { Image(systemName: f.symbol).font(.caption2).glassText(FaithPane.color(f.color)) }
                            if (o.ambition ?? 0) > 0.5 { Image(systemName: "flame.fill").font(.caption2).glassText(GameColor.amber) }
                        }
                        Text(LS("{0} · 身手 {1} · 日薪 {2}", LD(e.name(o.country)), Int(o.skill * 100), Money.format(o.salary))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.7))
                    }
                    Spacer(minLength: 4)
                    MiniGlassButton(title: LS("雇 {0}", Money.format(e.hireCost(o))), enabled: reason == nil, tint: GameColor.amber) {
                        if let reason { game.showToast(reason) } else { game.act { _ = $0.hire(o.id) } }
                    }
                }
            }
            if e.recruits.isEmpty { Text(LS("这个月没找到合适的人。")).font(.caption).glassText(.white.opacity(0.6)) }
        }
        .empireCard(tint: GameColor.amber)
    }
}

// MARK: 教团

struct FaithPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var shrineFor: FaithDef?

    static func color(_ c: String) -> Color {
        switch c {
        case "mint": return GameColor.mint
        case "amber": return GameColor.amber
        case "purple": return GameColor.purple
        case "coral": return GameColor.coral
        default: return GameColor.sky
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                PaneHeader(title: LS("这个世界的信仰"), symbol: "sparkles", color: GameColor.sky)
                Text(LS("这些教团只存在于《暗流》的世界里。代理人可能信其中一个：同一个教团的人彼此信任，教团对你有好感，信众就更忠心。资助和建圣所能让教团更喜欢你，但两个合不来的教团会互相吃醋；冷落了教团的请求，它可能分裂，信众被对手拉走。"))
                    .font(.caption).glassText(.white.opacity(0.75))
                if let d = e.faithWorld.demand {
                    Label(LS("{0}，还有 {1} 天", e.demandText(d), max(0, d.endsDay - e.state.dayInt)), systemImage: "bell.badge.fill")
                        .font(.caption.weight(.semibold)).glassText(GameColor.amber)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading).gamePanel(14, tint: GameColor.amber.opacity(0.3))
                }
            }
            .empireCard(tint: GameColor.sky)
            ForEach(e.faiths) { f in AnyView(card(f)) }
        }
        .confirmationDialog(shrineFor.map { LS("给{0}在哪里建圣所？", $0.name) } ?? "", isPresented: Binding(get: { shrineFor != nil }, set: { if !$0 { shrineFor = nil } }), titleVisibility: .visible) {
            if let f = shrineFor {
                ForEach(shrineCountries(f), id: \.self) { c in
                    Button("\(LD(e.name(c)))\(memberCount(f, c) > 0 ? LS(" · 有 {0} 个信众", memberCount(f, c)) : "")") { game.act { $0.buildShrine(f.id, in: c) } }
                }
                Button(LS("取消"), role: .cancel) {}
            }
        } message: {
            Text(LS("圣所花 {0}。同一个国家里这个教团的信众每天更忠心一点。", Money.format(e.shrineCost)))
        }
    }

    private func memberCount(_ f: FaithDef, _ c: String) -> Int { e.members(f.id).filter { $0.country == c }.count }

    private func shrineCountries(_ f: FaithDef) -> [String] {
        let pool = Set(e.activeOperatives.map(\.country) + e.origins + e.state.safehouses.map(\.country))
        return pool.filter { e.canBuildShrine(f.id, in: $0) == nil }
            .sorted { memberCount(f, $0) > memberCount(f, $1) }.prefix(8).map { $0 }
    }

    private func card(_ f: FaithDef) -> some View {
        let c = FaithPane.color(f.color)
        let fav = e.favor(f.id)
        let mem = e.members(f.id)
        let shrines = e.faithWorld.shrines[f.id] ?? []
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: f.symbol).font(.system(size: 15, weight: .bold)).glassText(c)
                    .frame(width: 36, height: 36).gameGlass(Circle(), tint: c)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(LD(f.name)).font(.subheadline.weight(.bold)).glassText()
                        if e.inSchism(f.id) { Text(LS("分裂中")).font(.caption2.weight(.bold)).glassText(GameColor.coral) }
                    }
                    Text(LS("信众 {0} 人 · 圣所 {1} 处", mem.count, shrines.count)).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            Text(LS("「{0}」", f.creed)).font(.footnote.italic()).glassText(.white.opacity(0.9))
            Text(LD(f.festival)).font(.caption2).glassText(.white.opacity(0.7))
            Text(LD(f.holyPlace)).font(.caption2).glassText(.white.opacity(0.7))
            Label(LD(f.perk), systemImage: "person.fill.checkmark").font(.caption2).glassText(c)
            if let op = e.faithDef(f.opposes) { Label(LS("和{0}合不来", op.name), systemImage: "arrow.left.arrow.right").font(.caption2).glassText(GameColor.coral.opacity(0.9)) }
            HStack(spacing: 8) {
                Text(LS("好感")).font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: fav / 100, color: fav >= 60 ? GameColor.mint : fav >= 30 ? GameColor.amber : GameColor.coral, height: 6)
                Text("\(Int(fav))").font(.caption2.weight(.bold)).monospacedDigit().glassText().frame(width: 24, alignment: .trailing)
            }
            HStack(spacing: 6) {
                let r = e.canDonate(f.id)
                MiniGlassButton(title: LS("资助 {0}", Money.format(e.donationCost)), enabled: r == nil, tint: c) {
                    if let r { game.showToast(r) } else { game.act { $0.donate(f.id) } }
                }
                MiniGlassButton(title: LS("建圣所 {0}", Money.format(e.shrineCost)), enabled: !shrineCountries(f).isEmpty, tint: c) {
                    if shrineCountries(f).isEmpty { game.showToast(LS("没有能建的地方")) } else { shrineFor = f }
                }
                Spacer()
            }
        }
        .empireCard(tint: c.opacity(0.6))
    }
}

// MARK: 股市

private struct MarketPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var amount: Double = 10

    var body: some View {
        VStack(spacing: 12) {
            summary
            launderCard
            ForEach(e.market.stocks.filter { !$0.delisted }) { s in AnyView(stockRow(s)) }
        }
    }

    private var summary: some View {
        let profit = e.market.positions.reduce(0) { $0 + e.positionProfit($1) }
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("持仓"), symbol: "briefcase.fill", color: GameColor.mint, trailing: LS("市值 {0}", Money.format(e.portfolioValue)))
            Text(LS("各国指数跟着真实的经济增速走，严查、关税战和你的走私会压低当地指数；对手集团也上了市。看好就买，看坏就做空（每天付借券费）。手续费 {0}%。", String(format: "%.1f", e.tradeFee * 100)))
                .font(.caption).glassText(.white.opacity(0.75))
            HStack {
                Text(LS("浮动盈亏")).font(.caption).glassText(.white.opacity(0.7))
                Spacer()
                Text(LD(Money.format(profit))).font(.subheadline.weight(.bold)).monospacedDigit().glassText(profit >= 0 ? GameColor.mint : GameColor.coral)
            }
            HStack(spacing: 6) {
                Text(LS("每笔")).font(.caption).glassText(.white.opacity(0.7))
                ForEach([5.0, 10, 25, 50], id: \.self) { v in
                    Button { amount = v } label: {
                        Text(LD(Money.format(v))).font(.caption.weight(.semibold)).glassText(amount == v ? GameColor.mint : .white.opacity(0.75))
                            .padding(.horizontal, 9).padding(.vertical, 5).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(tint: amount == v ? GameColor.mint : nil, interactive: true)
                }
            }
        }
        .empireCard(tint: GameColor.mint)
    }

    private var launderCard: some View {
        let cd = e.launderCooldownLeft
        let amt = min(40, max(5, (e.state.cash * 0.3).rounded()))
        let reason = e.canLaunder(amt)
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("借股市洗钱"), symbol: "drop.degreesign.fill", color: GameColor.sky)
            Text(LS("把走私来的钱在股市里过几手，损耗 {0}%（有待命的金融高手更低），全球执法压力会降一些，总部的税务监管也会松一点。每 {1} 天只能做一次。", Int(e.launderFee * 100), e.marketDef.launderCooldown))
                .font(.caption).glassText(.white.opacity(0.75))
            HStack {
                Text(LD(cd > 0 ? LS("还要等 {0} 天", cd) : LS("这次洗 {0}", Money.format(amt)))).font(.caption.weight(.semibold)).glassText(cd > 0 ? .white.opacity(0.6) : GameColor.sky)
                Spacer()
                MiniGlassButton(title: LS("洗钱"), enabled: reason == nil, tint: GameColor.sky) {
                    if let reason { game.showToast(reason) } else { game.act { _ = $0.launder(amt) }; game.showToast(LS("洗白了 {0}", Money.format(amt * (1 - e.launderFee)))) }
                }
            }
        }
        .empireCard(tint: GameColor.sky)
    }

    private func stockRow(_ s: Stock) -> some View {
        let first = s.history.suffix(30).first ?? s.price
        let chg = first > 0 ? (s.price - first) / first : 0
        let c = chg >= 0 ? GameColor.mint : GameColor.coral
        let pos = e.position(s.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        if s.rival { Image(systemName: "flag.2.crossed.fill").font(.caption2).glassText(GameColor.coral) }
                        Text(LD(s.name)).font(.footnote.weight(.bold)).lineLimit(1).glassText()
                    }
                    Text(LD(String(format: LS("%.2f  %@%.1f%%（30 天）"), s.price, chg >= 0 ? "+" : "", chg * 100))).font(.caption2).monospacedDigit().glassText(c)
                }
                Spacer(minLength: 6)
                GlassSparkline(values: s.history, color: c).frame(width: 90, height: 30)
            }
            HStack(spacing: 6) {
                if let p = pos {
                    let pr = e.positionProfit(p)
                    Pill(text: p.shares > 0 ? LS("多 {0}", Money.format(p.shares * s.price)) : LS("空 {0}", Money.format(-p.shares * s.price)),
                         symbol: p.shares > 0 ? "arrow.up.right" : "arrow.down.right", color: p.shares > 0 ? GameColor.mint : GameColor.coral)
                    Text(LD(Money.format(pr))).font(.caption2.weight(.bold)).monospacedDigit().glassText(pr >= 0 ? GameColor.mint : GameColor.coral)
                }
                Spacer()
                let buyR = e.canTrade(s.id, amount: amount)
                MiniGlassButton(title: LS("买入"), enabled: buyR == nil, tint: GameColor.mint) {
                    if let buyR { game.showToast(buyR) } else { game.act { _ = $0.buyStock(s.id, amount: amount) } }
                }
                let shortR = e.canShort(s.id, amount: amount)
                MiniGlassButton(title: LS("做空"), enabled: shortR == nil, tint: GameColor.coral) {
                    if let shortR { game.showToast(shortR) } else { game.act { _ = $0.shortStock(s.id, amount: amount) } }
                }
                if pos != nil {
                    MiniGlassButton(title: LS("平仓")) { game.act { _ = $0.closePosition(s.id) } }
                }
            }
        }
        .padding(10)
        .gamePanel(16)
    }
}

// MARK: 商战

struct RivalsPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine

    var body: some View {
        VStack(spacing: 12) {
            if e.state.isSpectator {
                AIStrengthCard(game: game, e: e)
                StandingsCard(e: e)
            } else {
                StandingsCard(e: e)
                AIStrengthCard(game: game, e: e)
            }
            ForEach(e.rivals.filter { $0.relation != .acquired && $0.relation != .destroyed }) { r in rivalCard(r) }
            let gone = e.rivals.filter { $0.relation == .acquired || $0.relation == .destroyed }
            if !gone.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    PaneHeader(title: LS("已经出局"), symbol: "xmark.seal.fill", color: .white.opacity(0.6))
                    ForEach(gone) { r in
                        Text("\(LD(r.name)) · \(r.relation == .acquired ? LS("被你收购") : LS("倒闭了"))").font(.caption).glassText(.white.opacity(0.6))
                    }
                }
                .empireCard()
            }
        }
    }

    static func color(_ k: Int) -> Color {
        [GameColor.coral, GameColor.sky, GameColor.amber, GameColor.purple, Color(red: 0.6, green: 0.9, blue: 0.4), Color.pink][k % 6]
    }

    private func rivalCard(_ r: RivalGroup) -> some View {
        let c = Self.color(r.color)
        let shared = e.sharedCountries(r)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(LD(r.short)).font(.system(size: 15, weight: .heavy)).glassText(c)
                    .frame(width: 38, height: 38).gameGlass(Circle(), tint: c)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(LD(r.name)).font(.subheadline.weight(.bold)).glassText()
                        if r.relation == .allied { Pill(text: LS("盟友"), symbol: "hands.clap.fill", color: GameColor.mint) }
                    }
                    Text(LS("总部 {0} · {1} · {2} 个分部", LD(e.name(r.hq)), Self.personality(r.personality), e.rivalShare(r))).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(LD(Money.format(e.rivalValuation(r)))).font(.caption.weight(.bold)).monospacedDigit().glassText()
                    Text(LS("估值")).font(.caption2).glassText(.white.opacity(0.6))
                }
            }
            HStack(spacing: 8) {
                Text(LS("敌意")).font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: min(1, r.grudge / 100), color: GameColor.coral, height: 6)
                Text(LS("被查")).font(.caption2).glassText(.white.opacity(0.7))
                GlassMeter(value: r.heat / 100, color: GameColor.amber, height: 6)
            }
            if let m = r.lastMove { Text(LS("最近：{0}", m)).font(.caption2).glassText(.white.opacity(0.75)) }
            Text(LD(shared.isEmpty ? LS("你们还没在同一个国家碰面。") : LS("在 {0}{1} 和你抢生意。", shared.prefix(4).map { LD(e.name($0)) }.joined(separator: LS("、")), shared.count > 4 ? LS(" 等 {0} 国", shared.count) : "")))
                .font(.caption2).glassText(shared.isEmpty ? .white.opacity(0.55) : GameColor.amber)
            HStack(spacing: 6) {
                action(LS("压价反击"), e.canCounter(r.id), GameColor.amber) { _ = $0.counter(r.id) }
                action(LS("举报"), e.canReport(r.id), GameColor.coral) { _ = $0.report(r.id) }
                action(LS("结盟 {0}", Money.format(e.allyCost(r))), e.canAlly(r.id), GameColor.mint) { _ = $0.ally(r.id) }
                action(LS("收购 {0}", Money.format(e.acquireCost(r))), e.canAcquire(r.id), GameColor.purple) { _ = $0.acquire(r.id) }
            }
        }
        .empireCard(tint: c)
    }

    private func action(_ t: String, _ reason: String?, _ tint: Color, _ f: @escaping (inout GameEngine) -> Void) -> some View {
        MiniGlassButton(title: t, enabled: reason == nil, tint: tint) {
            if let reason { game.showToast(reason) } else { game.act(f) }
        }
    }

    static func personality(_ p: String) -> String {
        switch p {
        case "aggressive": return LS("好斗")
        case "cautious": return LS("谨慎")
        default: return LS("爱扩张")
        }
    }
}

/// 排行榜：你的集团和对手（旁观模式的主角）
struct StandingsCard: View {
    let e: GameEngine
    var compact = false

    var body: some View {
        let rows = e.standings
        let top = max(1, rows.map(\.value).max() ?? 1)
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            if !compact {
                PaneHeader(title: LS("势力排行"), symbol: "trophy.fill", color: GameColor.amber,
                           trailing: LS("目标 {0} 个分部", e.difficulty.targetCountries))
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                let g = e.rivals.first { $0.name == r.name }
                let c = r.me ? GameColor.amber : RivalsPane.color(g?.color ?? i)
                let lv: AILevelDef? = r.me ? (e.state.isSpectator ? e.pilotLevelDef : nil) : g.flatMap { e.rivalLevelDef($0) }
                let trend = r.me ? e.state.pilotTrend : g?.trend
                HStack(spacing: 8) {
                    Text("\(i + 1)").font(.caption.weight(.heavy)).monospacedDigit().glassText(c).frame(width: 14)
                    Text(LD(r.name)).font(.caption.weight(.semibold)).lineLimit(1).glassText(r.alive ? .white : .white.opacity(0.4))
                        .frame(width: compact ? 74 : 96, alignment: .leading)
                    if let lv, r.alive {
                        Image(systemName: lv.symbol).font(.system(size: 10, weight: .bold)).glassText(AIStrengthCard.color(lv.level)).frame(width: 14)
                    }
                    if let trend, r.alive, abs(trend) >= 0.05 {
                        Image(systemName: trend > 0 ? "arrow.up.right" : "arrow.down.right").font(.system(size: 9, weight: .heavy))
                            .glassText(trend > 0 ? GameColor.mint : GameColor.coral)
                    }
                    GlassMeter(value: r.value / top, color: r.alive ? c : .gray, height: compact ? 5 : 7)
                    Text("\(r.countries)").font(.caption2.weight(.bold)).monospacedDigit().glassText(.white.opacity(0.8)).frame(width: 20, alignment: .trailing)
                }
            }
        }
        .padding(compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gamePanel(compact ? 18 : 22, tint: compact ? nil : GameColor.amber)
    }
}

// MARK: 城市据点

private struct CitiesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine

    private var groups: [(key: String, country: String, city: String, houses: [Safehouse], facilities: [Facility])] {
        var keys: [String: (String, String)] = [:]
        for h in e.state.safehouses { let c = h.city ?? LD(e.name(h.country)); keys["\(h.country)|\(c)"] = (h.country, c) }
        for f in e.facilities { keys["\(f.country)|\(LD(f.city))"] = (f.country, f.city) }
        return keys.map { k, v in
            (k, v.0, v.1, e.state.safehouses.filter { $0.country == v.0 && ($0.city ?? e.name($0.country)) == v.1 },
             e.facilities.filter { $0.country == v.0 && $0.city == v.1 })
        }
        .sorted { ($0.houses.count + $0.facilities.count, $1.key) > ($1.houses.count + $1.facilities.count, $0.key) }
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                PaneHeader(title: LS("据点"), symbol: "building.2.fill", color: GameColor.amber,
                           trailing: LS("安全屋 {0} · 设施 {1}", e.state.safehouses.count, e.facilities.count))
                Text(LS("每座城市都能放好几间安全屋，还能开货仓、掩护公司、码头仓位和车队站。同一座城的安全屋越多，包围圈越难合拢；同国内搬家又快又便宜。在地图上点一个国家，就能挑城市新建。"))
                    .font(.caption).glassText(.white.opacity(0.75))
                ForEach(e.cfg.business.facilities) { f in
                    HStack(spacing: 8) {
                        Image(systemName: f.symbol).font(.caption.weight(.bold)).glassText(GameColor.amber).frame(width: 18)
                        Text(LS("{0}：{1}", f.name, f.text)).font(.caption2).glassText(.white.opacity(0.8))
                    }
                }
            }
            .empireCard(tint: GameColor.amber)
            ForEach(groups, id: \.key) { g in cityCard(g.country, g.city, g.houses, g.facilities) }
        }
    }

    private func cityCard(_ country: String, _ city: String, _ houses: [Safehouse], _ facs: [Facility]) -> some View {
        let alert = e.cstate(country)?.alert ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(LD(city)).font(.subheadline.weight(.bold)).glassText()
                Text(LD(e.name(country))).font(.caption2).glassText(.white.opacity(0.65))
                Spacer()
                if OfflinePackManager.shared.has(country: country, city: city) {
                    Pill(text: LS("离线地图"), symbol: "map.fill", color: GameColor.mint)
                }
                Pill(text: LS("警觉 {0}", Int(alert)), color: GameColor.alert(alert))
            }
            CitySnapshotThumb(country: country, city: city, height: 96)
            ForEach(houses) { h in
                let here = e.state.agent.houseID == h.id
                HStack(spacing: 8) {
                    Image(systemName: here ? "light.beacon.max.fill" : "house.fill").font(.caption.weight(.bold))
                        .glassText(here ? GameColor.amber : GameColor.purple)
                        .frame(width: 26, height: 26).gameGlass(Circle(), tint: here ? GameColor.amber : GameColor.purple)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(LD(e.houseName(h))).font(.caption.weight(.semibold)).glassText()
                        Text(LD(here ? LS("灯塔在这里 · 藏款 {0}", Money.format(h.stash)) : LS("藏款 {0}", Money.format(h.stash)))).font(.caption2).glassText(.white.opacity(0.65))
                    }
                    Spacer()
                    MiniGlassButton(title: LS("藏钱"), enabled: e.state.cash > 1) {
                        game.act { $0.stash(house: h.id, amount: max(1, ($0.state.cash * 0.25).rounded())) }
                    }
                    if h.stash > 0 { MiniGlassButton(title: LS("取出")) { game.act { $0.stash(house: h.id, amount: -h.stash) } } }
                    if !here {
                        let reason = e.canMove(toHouse: h.id)
                        MiniGlassButton(title: LS("转移"), enabled: reason == nil, tint: GameColor.purple) {
                            if let reason { game.showToast(reason) } else { game.act { _ = $0.moveAgent(toHouse: h.id) } }
                        }
                    }
                }
            }
            if !facs.isEmpty {
                HStack(spacing: 6) {
                    ForEach(facs) { f in
                        let d = e.cfg.business.facility(f.kind)
                        Pill(text: LD(d?.name ?? f.kind), symbol: d?.symbol, color: GameColor.amber)
                    }
                }
            }
        }
        .empireCard()
    }
}


// MARK: 江湖：通缉、战区、势力、合作、外星站

private struct UnderworldPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var askContraband = false

    var body: some View {
        VStack(spacing: 12) {
            if e.ex.wanted { wantedCard }
            arrangements
            warCard
            contrabandCard
            alienCard
        }
        .confirmationDialog(LS("碰违禁品？"), isPresented: $askContraband, titleVisibility: .visible) {
            Button(LS("我想清楚了（影响力 {0}）", Int(e.exDef.contraband.unlockInfluence)), role: .destructive) {
                game.act { _ = $0.unlockContraband() }
            }
            Button(LS("算了"), role: .cancel) {}
        } message: {
            Text(LS("违禁品只能走私。每送到一批，当地经济和你的声望都会受损。只要被查到一次，就会被全球通缉，很可能输掉这一局。"))
        }
    }

    private var wantedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("红色通缉"), symbol: "exclamationmark.octagon.fill", color: GameColor.coral, trailing: LS("第 {0} 天", e.wantedDays))
            Text(LS("全世界的警察都在找你。执法压力每天都在涨，追捕至少是二级，包围圈收得比平时快得多。"))
                .font(.caption).glassText(.white.opacity(0.85))
            Text(LS("想撤销通缉：先停掉所有违禁品航线，然后伪造一次死亡；或者撑过 {0} 天，并把执法压力压到 {1} 以下。", e.exDef.contraband.liftAfterDays, Int(e.exDef.contraband.liftBelowEnforcement)))
                .font(.caption2).glassText(GameColor.coral.opacity(0.9))
        }
        .empireCard(tint: GameColor.coral)
    }

    private var arrangements: some View {
        let day = e.state.dayInt
        let powers = e.ex.powers.filter { $0.value.endsDay > day }.sorted { $0.key < $1.key }
        let deals = e.ex.deals.filter { $0.value.endsDay > day }.sorted { $0.key < $1.key }
        let bribes = e.ex.bribes.filter { $0.value > day }.sorted { $0.key < $1.key }
        let none = powers.isEmpty && deals.isEmpty && bribes.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("关系网"), symbol: "point.3.connected.trianglepath.dotted", color: GameColor.sky, trailing: LS("{0} 处", powers.count + deals.count + bribes.count))
            if none {
                Text(LS("还没有打点任何关系。在地图上点一个国家，可以打点海关、请地方势力保护，或者和政府部门签合作。腐败越重的国家，打点越便宜，但也更容易踩到钓鱼执法。"))
                    .font(.caption).glassText(.white.opacity(0.75))
            }
            ForEach(deals, id: \.key) { kv in line("building.columns.fill", "\(LD(kv.value.name)) · \(LD(e.name(kv.key)))", LS("合规货物关税减半"), kv.value.endsDay - day, GameColor.mint) }
            ForEach(powers, id: \.key) { kv in line("shield.lefthalf.filled", "\(LD(kv.value.name)) · \(LD(e.name(kv.key)))", LS("少被查扣、少被劫、追捕时有人掩护"), kv.value.endsDay - day, GameColor.amber) }
            ForEach(bribes, id: \.key) { kv in line("banknote.fill", LS("{0} 海关", LD(e.name(kv.key))), LS("这里的海关睁一只眼闭一只眼"), kv.value - day, GameColor.purple) }
        }
        .empireCard(tint: GameColor.sky)
    }

    private func line(_ symbol: String, _ title: String, _ text: String, _ left: Int, _ c: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).glassText(c)
                .frame(width: 30, height: 30).gameGlass(Circle(), tint: c)
            VStack(alignment: .leading, spacing: 1) {
                Text(LD(title)).font(.subheadline.weight(.semibold)).lineLimit(1).glassText()
                Text(LD(text)).font(.caption2).glassText(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            Text(LS("{0} 天", left)).font(.caption.weight(.semibold)).monospacedDigit().glassText(left < 20 ? GameColor.amber : .white.opacity(0.8))
        }
    }

    private var warCard: some View {
        let day = e.state.dayInt
        let w = e.exDef.warZone
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("战区"), symbol: "flame.fill", color: GameColor.coral, trailing: LS("{0} 处", e.ex.wars.count))
            Text(LS("战火里物资奇缺，货送到能卖 {0} 倍价钱，但每趟有 {1}% 的机会被炮火吞掉。请护航或地方势力能降低损失。", String(format: "%.1f", w.priceMult), Int(w.lossChance * 100)))
                .font(.caption).glassText(.white.opacity(0.75))
            if e.ex.wars.isEmpty {
                Text(LS("现在世界还算太平。")).font(.caption2).glassText(.white.opacity(0.6))
            }
            ForEach(e.ex.wars, id: \.id) { z in
                line("flame.fill", "\(LD(z.title)) · \(LD(e.name(z.country)))", LS("去这里的航线按战区算"), max(0, z.endsDay - day), GameColor.coral)
            }
        }
        .empireCard(tint: e.ex.wars.isEmpty ? nil : GameColor.coral)
    }

    private var contrabandCard: some View {
        let cid = e.exDef.contraband.goodID
        let n = e.state.routes.filter { $0.goodID == cid }.count
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("违禁品"), symbol: "exclamationmark.triangle.fill", color: GameColor.coral, trailing: e.contrabandUnlocked ? LS("{0} 条航线", n) : LS("未碰"))
            Text(LS("利润是普通货物的好几倍，代价也一样。被查到一次就是全球通缉；送到的每一批都会拖垮当地社区和经济，你的民间声望会下降。成就墙上有为这条路准备的勋章，但很少有人活着拿到。"))
                .font(.caption).glassText(.white.opacity(0.8))
            if !e.contrabandUnlocked {
                let reason = e.canUnlockContraband()
                MiniGlassButton(title: reason ?? LS("了解代价并解锁"), enabled: reason == nil, tint: GameColor.coral) {
                    if let reason { game.showToast(reason) } else { askContraband = true }
                }
            }
        }
        .empireCard(tint: GameColor.coral.opacity(0.6))
    }

    private var alienCard: some View {
        let a = e.exDef.alien
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: e.ex.alienContact ? a.stationName : LS("未知信号"), symbol: "sparkles", color: GameColor.mint,
                       trailing: e.ex.alienContact ? LS("交易 {0} 次", e.ex.alienTrades) : nil)
            if e.ex.alienContact {
                Text(LS("南太平洋深处的这个站点愿意和你做生意。发一船货过去，{0} 天后会带回一样这颗星球上没有的东西，或者三倍的钱。", a.shipDays))
                    .font(.caption).glassText(.white.opacity(0.8))
                if let left = e.alienShipLeft {
                    Text(LS("货船还在路上，{0} 天后回来", left)).font(.caption.weight(.semibold)).glassText(GameColor.mint)
                } else {
                    let reason = e.canShipAlien()
                    MiniGlassButton(title: reason ?? LS("发一船货 · {0}", Money.format(a.shipCost)), enabled: reason == nil, tint: GameColor.mint) {
                        if let reason { game.showToast(reason) } else { game.act { _ = $0.shipAlien() } }
                    }
                }
                ForEach(e.ex.boons, id: \.self) { id in
                    if let b = e.exDef.boon(id) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "sparkle").glassText(GameColor.mint)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(LD(b.name)).font(.caption.weight(.semibold)).glassText()
                                Text(LD(b.text)).font(.caption2).glassText(.white.opacity(0.7))
                            }
                        }
                    }
                }
            } else {
                Text(LS("偶尔有船员说，在南太平洋最偏僻的海域听到过奇怪的信号。也许生意做大了，它会自己找上门。"))
                    .font(.caption).glassText(.white.opacity(0.7))
            }
        }
        .empireCard(tint: e.ex.alienContact ? GameColor.mint : nil)
    }
}
