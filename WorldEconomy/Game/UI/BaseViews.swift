import SwiftUI

// MARK: - 1.12：基地和头目

/// 玻璃小条：属性、热度、忠诚
struct BaseBar: View {
    let label: String
    let value: Double      // 0…1
    let color: Color
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(LD(label)).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6).glassText(.white.opacity(0.75)).frame(width: L10n.shared.code == "zh" || L10n.shared.code == "ja" ? 30 : 52, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.08))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, g.size.width * CGFloat(min(1, max(0, value)))))
                        .shadow(color: color.opacity(0.55), radius: 3)
                        .overlay(alignment: .top) {
                            Capsule().fill(.white.opacity(0.35)).frame(height: 1).padding(.horizontal, 3).padding(.top, 1)
                        }
                }
            }
            .frame(height: 7)
            Text(LD(trailing ?? "\(Int((value * 100).rounded()))")).font(.caption2.weight(.semibold)).monospacedDigit()
                .glassText(.white.opacity(0.8)).frame(width: 34, alignment: .trailing)
        }
    }
}

/// 等级：五个小玻璃点
struct BaseLevelDots: View {
    let level: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { i in
                Circle().fill(i <= level ? GameColor.amber : .white.opacity(0.12))
                    .overlay(Circle().strokeBorder(.white.opacity(i <= level ? 0.5 : 0.2), lineWidth: 0.5))
                    .shadow(color: i <= level ? GameColor.amber.opacity(0.6) : .clear, radius: 2)
                    .frame(width: 7, height: 7)
            }
        }
    }
}

enum BaseText {
    static func loyaltyColor(_ v: Double) -> Color { v < 30 ? GameColor.coral : v < 50 ? GameColor.amber : GameColor.mint }
    static func heatColor(_ v: Double) -> Color { v >= 60 ? GameColor.coral : v >= 35 ? GameColor.amber : GameColor.mint }
}

// MARK: 帝国里的「基地」一页

struct BasesPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine

    var body: some View {
        VStack(spacing: 12) {
            intro
            ForEach(e.bases) { b in
                Button { game.requestedSheet = .base(b.id) } label: { BaseCardRow(e: e, b: b) }
                    .buttonStyle(GlassPressStyle())
            }
            convertible
            rivalCard
        }
    }

    private var intro: some View {
        let w = e.baseWorld
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("基地"), symbol: "house.lodge.fill", color: GameColor.amber, trailing: "\(e.bases.count) / \(e.baseCap)")
            Text(LS("安全屋可以改建成基地，最高 5 级。基地要有一个头目：从代理人里提拔，或者在当地找人。头目用基地的金库自己在本国和邻国铺生意、结交人脉，按分成把钱交给你。渗透过三成的国家多了，基地上限会涨。"))
                .font(.caption).glassText(.white.opacity(0.75))
            if w.arrested + w.defected + w.turfWon + w.turfLost > 0 {
                HStack(spacing: 6) {
                    Pill(text: LS("抢地盘 {0} 胜 {1} 负", w.turfWon, w.turfLost), symbol: "flag.2.crossed.fill", color: GameColor.sky)
                    if w.arrested > 0 { Pill(text: LS("被抓 {0}", w.arrested), symbol: "lock.fill", color: GameColor.coral) }
                    if w.defected > 0 { Pill(text: LS("叛变 {0}", w.defected), symbol: "figure.walk.departure", color: GameColor.coral) }
                }
            }
        }
        .empireCard(tint: GameColor.amber)
    }

    private var convertible: some View {
        let houses = e.state.safehouses.filter { e.base(house: $0.id) == nil }
        let cost = e.basesDef?.cost(toLevel: 1) ?? 0
        return Group {
            if !houses.isEmpty && e.basesDef != nil {
                VStack(alignment: .leading, spacing: 8) {
                    PaneHeader(title: LS("可以改建的安全屋"), symbol: "house.and.flag.fill", color: GameColor.purple, trailing: LS("每间 {0}", Money.format(cost)))
                    ForEach(houses.prefix(8)) { h in
                        HStack(spacing: 8) {
                            Text(LD(Flags.emoji(h.country))).font(.system(size: 18))
                                .frame(width: 28, height: 28).gameGlass(Circle(), tint: GameColor.purple)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(LD(e.houseName(h))).font(.caption.weight(.semibold)).glassText()
                                Text(LS("{0} · 渗透 {1}%", LD(e.name(h.country)), Int(((e.cstate(h.country)?.penetration ?? 0) * 100).rounded()))).font(.caption2).glassText(.white.opacity(0.65))
                            }
                            Spacer()
                            let reason = e.state.isSpectator ? LS("旁观模式") : e.canMakeBase(house: h.id)
                            MiniGlassButton(title: LS("改建"), enabled: reason == nil, tint: GameColor.amber) {
                                if let reason { game.showToast(reason); return }
                                game.act { _ = $0.makeBase(house: h.id) }
                                if let b = game.engine?.base(house: h.id) { game.requestedSheet = .base(b.id) }
                            }
                        }
                    }
                }
                .empireCard()
            }
        }
    }

    private var rivalCard: some View {
        let groups = Dictionary(grouping: e.rivalBases, by: \.rival)
        return Group {
            if !groups.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    PaneHeader(title: LS("对手的基地"), symbol: "shield.lefthalf.filled", color: GameColor.coral, trailing: LS("{0} 个", e.rivalBases.count))
                    Text(LS("AI 商会也会立基地，让它们在当地和邻国涨得更快。你的头目扩张到它们旁边时可能打起来。"))
                        .font(.caption2).glassText(.white.opacity(0.7))
                    ForEach(groups.keys.sorted(), id: \.self) { rid in
                        let r = e.rival(rid)
                        let c = RivalTint.color(r?.color ?? 0)
                        HStack(alignment: .top, spacing: 8) {
                            Text(LD(r?.short ?? rid)).font(.caption.weight(.bold)).glassText(c).frame(width: 52, alignment: .leading)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                                ForEach(groups[rid] ?? []) { rb in
                                    Text(LS("{0} {1} {2} 级", Flags.emoji(rb.country), rb.city, rb.level)).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                                        .glassText().padding(.horizontal, 8).padding(.vertical, 4).gameCapsule(tint: c)
                                }
                            }
                        }
                    }
                }
                .empireCard()
            }
        }
    }
}

enum RivalTint {
    static func color(_ i: Int) -> Color {
        [GameColor.coral, GameColor.sky, GameColor.amber, GameColor.purple, Color(red: 0.6, green: 0.9, blue: 0.4), .pink][abs(i) % 6]
    }
}

/// 列表里的一张基地卡
struct BaseCardRow: View {
    let e: GameEngine
    let b: Base

    var body: some View {
        let d = e.basesDef
        let inc = e.baseIncome(b)
        let share = d?.cut(b.cut).share ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(LD(Flags.emoji(b.country))).font(.system(size: 24))
                    .frame(width: 42, height: 42).gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(LD(e.baseName(b))).font(.subheadline.weight(.bold)).glassText()
                        BaseLevelDots(level: b.level)
                    }
                    Text(LD(b.boss.map { LS("头目「{0}」 · {1}", $0.name, d?.stance(b.stance).name ?? "") } ?? LS("还没有头目")))
                        .font(.caption).glassText(b.boss == nil ? GameColor.coral : .white.opacity(0.75))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(LS("+{0}/天", Money.format(inc * share))).font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.mint)
                    Text(LS("金库 {0}", Money.format(b.treasury))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.65))
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).glassText(.white.opacity(0.4))
            }
            if let boss = b.boss {
                BaseBar(label: LS("忠诚"), value: boss.loyalty / 100, color: BaseText.loyaltyColor(boss.loyalty), trailing: "\(Int(boss.loyalty))")
                BaseBar(label: LS("热度"), value: b.heat / 100, color: BaseText.heatColor(b.heat), trailing: "\(Int(b.heat))")
            }
        }
        .empireCard(tint: b.boss == nil ? GameColor.coral.opacity(0.4) : nil)
        .contentShape(Rectangle())
    }
}

// MARK: 基地详情

struct BaseSheet: View {
    @ObservedObject var game: GameController
    let id: Int
    @State private var confirmDismiss = false
    @Namespace private var ns

    var body: some View {
        ScrollView {
            if let e = game.engine, let b = e.base(id), let d = e.basesDef {
                GlassGroup(spacing: 10) {
                    VStack(spacing: 12) {
                        header(e, b, d)
                        if let boss = b.boss {
                            bossCard(e, b, boss)
                            stanceCard(e, b, d)
                            moneyCard(e, b, d)
                            riskCard(e, b, d, boss)
                            contactsCard(e, b, d)
                            reachCard(e, b)
                        } else {
                            hireCard(e, b, d)
                        }
                        logCard(b)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            } else {
                Text(LS("这个基地已经没了")).font(.headline).glassText().padding(.top, 60)
            }
        }
        .confirmationDialog(LS("换掉头目？"), isPresented: $confirmDismiss, titleVisibility: .visible) {
            Button(LS("换掉"), role: .destructive) { game.act { $0.dismissBoss(id) } }
        } message: {
            Text(LS("忠诚低的头目被换掉时，可能会到处乱说。"))
        }
    }

    private var locked: Bool { game.engine?.state.isSpectator == true }

    private func guarded(_ reason: String?, _ f: @escaping (inout GameEngine) -> Void) {
        if locked { game.showToast(LS("旁观模式里只能看")); return }
        if let reason { game.showToast(reason); return }
        game.act(f)
    }

    // MARK: 头部

    private func header(_ e: GameEngine, _ b: Base, _ d: BasesDef) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                Text(LD(Flags.emoji(b.country))).font(.system(size: 40))
                    .frame(width: 62, height: 62).gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 4) {
                    Text(LD(e.baseName(b))).font(.title2.bold()).glassText()
                    Text(LS("{0} · 第 {1} 天建立", LD(e.name(b.country)), b.founded)).font(.footnote).glassText(.white.opacity(0.75))
                    HStack(spacing: 8) {
                        BaseLevelDots(level: b.level)
                        Text(LS("{0} 级", b.level)).font(.caption.weight(.bold)).glassText(GameColor.amber)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 18)
            if b.level < 5 {
                let reason = e.canUpgradeBase(b.id)
                Button { guarded(reason) { _ = $0.upgradeBase(b.id) } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up.circle.fill").font(.title3).glassText(reason == nil ? GameColor.amber : .white.opacity(0.45))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(LS("升到 {0} 级", b.level + 1)).font(.subheadline.weight(.semibold)).glassText()
                            Text(LD(upgradeText(b.level + 1, d))).font(.caption2).glassText(.white.opacity(0.65))
                        }
                        Spacer()
                        Text(LD(Money.format(d.cost(toLevel: b.level + 1)))).font(.subheadline.weight(.bold)).monospacedDigit()
                            .glassText(reason == nil ? GameColor.amber : .white.opacity(0.45))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
                }
                .buttonStyle(GlassPressStyle())
                .gamePanel(18, tint: reason == nil ? GameColor.amber.opacity(0.2) : nil, interactive: true)
            }
        }
    }

    private func upgradeText(_ l: Int, _ d: BasesDef) -> String {
        var t = LS("人脉上限 {0}，金库 {1}，收入更多", d.maxContacts(l), Money.format(d.cap(l)))
        if l == 2 { t += LS("，能去邻国扩张") }
        return t
    }

    // MARK: 头目

    private func bossCard(_ e: GameEngine, _ b: Base, _ boss: BaseBoss) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.checkmark").font(.title2).glassText(GameColor.amber)
                    .frame(width: 44, height: 44).gameGlass(Circle(), tint: GameColor.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LS("头目「{0}」", boss.name)).font(.headline).glassText()
                    Text(LS("{0} · 第 {1} 天上任{2}", boss.origin == "promoted" ? LS("代理人提拔") : LS("当地找的人"), boss.since, boss.faith.flatMap { e.faithDef($0)?.name }.map { LS(" · 信{0}", $0) } ?? ""))
                        .font(.caption).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            BaseBar(label: LS("经营"), value: boss.business, color: GameColor.mint)
            BaseBar(label: LS("隐蔽"), value: boss.stealth, color: GameColor.sky)
            BaseBar(label: LS("人脉"), value: boss.network, color: GameColor.purple)
            BaseBar(label: LS("野心"), value: boss.ambition, color: GameColor.coral)
            BaseBar(label: LS("忠诚"), value: boss.loyalty / 100, color: BaseText.loyaltyColor(boss.loyalty), trailing: "\(Int(boss.loyalty))")
            if boss.loyalty < 35 {
                Label(LS("忠诚太低，可能带着基地投奔对手。少拿点分成或者发个红包。"), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).glassText(GameColor.coral)
            }
            HStack(spacing: 8) {
                let bonus = e.canBonus(b.id)
                MiniGlassButton(title: LS("发红包 {0}", Money.format(e.basesDef?.bonusCost ?? 0)), enabled: bonus == nil && !locked, tint: GameColor.mint) {
                    guarded(bonus) { $0.bonusBoss(b.id) }
                }
                MiniGlassButton(title: LS("换人"), enabled: !locked, tint: GameColor.coral) {
                    if locked { game.showToast(LS("旁观模式里只能看")) } else { confirmDismiss = true }
                }
            }
        }
        .sheetCard(tint: GameColor.amber.opacity(0.15))
    }

    // MARK: 立场和分成

    private func stanceCard(_ e: GameEngine, _ b: Base, _ d: BasesDef) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("做法"), symbol: "dial.medium.fill", color: GameColor.sky)
            HStack(spacing: 4) {
                ForEach(d.stances) { s in
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { guarded(nil) { $0.setBaseStance(b.id, s.id) } }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: s.symbol).font(.system(size: 16, weight: .semibold))
                            Text(LD(s.name)).font(.caption.weight(.semibold))
                        }
                        .glassText(b.stance == s.id ? GameColor.sky : .white.opacity(0.7))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background {
                            if b.stance == s.id {
                                Capsule().fill(GameColor.sky.opacity(0.16))
                                    .overlay(Capsule().strokeBorder(GameColor.sky.opacity(0.5), lineWidth: 0.7))
                                    .matchedGeometryEffect(id: "stance", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                }
            }
            .padding(4).gameCapsule(interactive: true)
            Text(LD(d.stance(b.stance).text)).font(.caption).glassText(.white.opacity(0.75))
            Divider().overlay(.white.opacity(0.15))
            HStack(spacing: 8) {
                Text(LS("你的分成")).font(.caption.weight(.semibold)).glassText(.white.opacity(0.75))
                Spacer()
                ForEach(d.cuts) { c in
                    Button { guarded(nil) { $0.setBaseCut(b.id, c.id) } } label: {
                        Text("\(LD(c.name)) \(Int(c.share * 100))%").font(.caption.weight(.semibold)).lineLimit(1)
                            .glassText(b.cut == c.id ? GameColor.amber : .white.opacity(0.7))
                            .padding(.horizontal, 10).padding(.vertical, 6).contentShape(Capsule())
                    }
                    .buttonStyle(GlassPressStyle())
                    .gameCapsule(tint: b.cut == c.id ? GameColor.amber : nil, interactive: true)
                }
            }
            Text(LS("拿得越多，头目越不高兴；少拿一点，他会更死心塌地。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard()
    }

    // MARK: 钱

    private func moneyCard(_ e: GameEngine, _ b: Base, _ d: BasesDef) -> some View {
        let inc = e.baseIncome(b)
        let share = d.cut(b.cut).share
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                stat(LS("每天进账"), Money.format(inc), .white)
                stat(LS("交给你"), Money.format(inc * share), GameColor.mint)
                stat(LS("一共交了"), Money.format(b.paid), GameColor.sky)
            }
            BaseBar(label: LS("金库"), value: b.treasury / max(1, d.cap(b.level)), color: GameColor.amber, trailing: Money.format(b.treasury))
            Text(LS("金库给头目扩张和结交人脉用，满了多出来的都交给你。")).font(.caption2).glassText(.white.opacity(0.6))
            HStack(spacing: 8) {
                MiniGlassButton(title: LS("放 {0} 进去", Money.format(20)), enabled: !locked && e.state.cash >= 20, tint: GameColor.amber) {
                    guarded(e.state.cash < 20 ? LS("资金不够") : nil) { $0.fundBase(b.id, 20) }
                }
                MiniGlassButton(title: LS("取出八成"), enabled: !locked && b.treasury > 1) {
                    guarded(b.treasury > 1 ? nil : LS("金库是空的")) { $0.withdrawBase(b.id) }
                }
            }
        }
        .sheetCard(tint: GameColor.mint.opacity(0.12))
    }

    private func stat(_ l: String, _ v: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text(LD(v)).font(.subheadline.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).glassText(c)
            Text(LD(l)).font(.caption2).glassText(.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 风险

    private func riskCard(_ e: GameEngine, _ b: Base, _ d: BasesDef, _ boss: BaseBoss) -> some View {
        let arrest = e.baseArrestChance(b)
        let turf = e.turfTarget(b)
        return VStack(alignment: .leading, spacing: 9) {
            PaneHeader(title: LS("风险"), symbol: "exclamationmark.shield.fill", color: GameColor.coral)
            BaseBar(label: LS("热度"), value: b.heat / 100, color: BaseText.heatColor(b.heat), trailing: "\(Int(b.heat))")
            Text(LD(arrest > 0 ? LS("热度超过 {0}，头目每天有 {1}% 的机会被抓，人脉可能跟着暴露。换成「潜伏」能降下来。", Int(d.arrestHeat), String(format: "%.1f", arrest * 100))
                 : LS("热度还低，警方没盯上这里。超过 {0} 才有被抓的风险。", Int(d.arrestHeat))))
                .font(.caption).glassText(arrest > 0 ? GameColor.coral : .white.opacity(0.75))
            if let t = turf, let r = e.rival(t.rival) {
                HStack(spacing: 8) {
                    Image(systemName: "flag.2.crossed.fill").font(.caption.weight(.bold)).glassText(RivalTint.color(r.color))
                    Text(LS("{0}在{1}有地盘", r.name, LD(e.name(t.country)))).font(.caption).glassText(.white.opacity(0.8))
                    Spacer()
                    let reason = e.canTurf(b.id)
                    MiniGlassButton(title: LS("去抢"), enabled: reason == nil && !locked, tint: GameColor.coral) {
                        guarded(reason) { $0.orderTurf(b.id) }
                    }
                }
                Text(LS("从金库花 {0}。赢了对手退一步，输了金库少三成、热度上涨。", Money.format(20))).font(.caption2).glassText(.white.opacity(0.6))
            }
        }
        .sheetCard(tint: GameColor.coral.opacity(0.1))
    }

    // MARK: 人脉

    private func contactsCard(_ e: GameEngine, _ b: Base, _ d: BasesDef) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("人脉"), symbol: "person.3.sequence.fill", color: GameColor.purple, trailing: "\(b.contacts.count) / \(d.maxContacts(b.level))")
            if b.contacts.isEmpty {
                Text(LS("头目会自己结交官员、警队和海关内线、银行家这些人，每位花金库 {0}。", Money.format(d.contactCost))).font(.caption).glassText(.white.opacity(0.7))
            }
            ForEach(b.contacts) { c in
                let k = d.contact(c.kind)
                HStack(spacing: 10) {
                    Image(systemName: k?.symbol ?? "person.fill").font(.caption.weight(.bold)).glassText(GameColor.purple)
                        .frame(width: 30, height: 30).gameGlass(Circle(), tint: GameColor.purple)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(LD(c.name)) · \(Flags.emoji(c.country)) \(LD(e.name(c.country)))").font(.caption.weight(.semibold)).lineLimit(1).glassText()
                        Text(LD(k?.text ?? "")).font(.caption2).lineLimit(1).glassText(.white.opacity(0.6))
                    }
                    Spacer(minLength: 4)
                    Text("\(Int((c.strength * 100).rounded()))").font(.caption.weight(.bold)).monospacedDigit().glassText(GameColor.purple)
                }
            }
        }
        .sheetCard(tint: GameColor.purple.opacity(0.12))
    }

    private func reachCard(_ e: GameEngine, _ b: Base) -> some View {
        let reach = e.baseReach(b)
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("地盘"), symbol: "map.fill", color: GameColor.mint, trailing: b.level < 2 ? LS("2 级起能去邻国") : LS("本国和 {0} 个邻国", reach.count - 1))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(reach, id: \.self) { c in
                    let gain = b.expanded[c] ?? 0
                    let pen = e.cstate(c)?.penetration ?? 0
                    HStack(spacing: 5) {
                        Text(LD(Flags.emoji(c)))
                        Text(LD(e.name(c))).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 2)
                        Text(LD(gain > 0 ? "+\(Int((gain * 100).rounded()))%" : "\(Int((pen * 100).rounded()))%")).monospacedDigit()
                            .glassText(gain > 0 ? GameColor.mint : .white.opacity(0.6))
                    }
                    .font(.caption2.weight(.semibold)).glassText()
                    .padding(.horizontal, 9).padding(.vertical, 5).gameCapsule(tint: gain > 0 ? GameColor.mint : nil)
                }
            }
            Text(LS("绿色是头目铺开的渗透，灰色是那里现在的渗透。")).font(.caption2).glassText(.white.opacity(0.6))
        }
        .sheetCard()
    }

    // MARK: 没有头目

    private func hireCard(_ e: GameEngine, _ b: Base, _ d: BasesDef) -> some View {
        let ops = e.promotable(for: b)
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("挑一个头目"), symbol: "person.badge.plus", color: GameColor.amber)
            Text(LS("没有头目，基地什么也不做。提拔代理人不花钱，但他就不再做代理人的事了；当地找人要 {0}。", Money.format(d.candidateCost)))
                .font(.caption).glassText(.white.opacity(0.75))
            if !ops.isEmpty {
                Text(LS("从代理人里提拔")).font(.caption.weight(.bold)).glassText(GameColor.purple)
                ForEach(ops.prefix(4)) { o in
                    let boss = e.bossFrom(o)
                    candidate(e, boss, subtitle: "\(LD(e.opDef.specialty(o.specialty).name)) · \(LD(e.name(o.country)))", button: LS("提拔")) {
                        guarded(nil) { _ = $0.promoteBoss(b.id, operative: o.id) }
                    }
                }
            }
            Text(LS("当地的人选")).font(.caption.weight(.bold)).glassText(GameColor.amber)
            ForEach(Array((b.candidates ?? []).enumerated()), id: \.offset) { i, c in
                candidate(e, c, subtitle: c.faith.flatMap { e.faithDef($0)?.name }.map { LS("信{0}", $0) } ?? LS("不信教"), button: LS("请他")) {
                    guarded(e.canHireBoss(b.id)) { _ = $0.hireBoss(b.id, candidate: i) }
                }
            }
            if (b.candidates ?? []).isEmpty {
                MiniGlassButton(title: LS("打听人选"), enabled: !locked) { guarded(nil) { $0.refreshCandidates(b.id) } }
            }
        }
        .sheetCard(tint: GameColor.amber.opacity(0.15))
    }

    private func candidate(_ e: GameEngine, _ c: BaseBoss, subtitle: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(LS("「{0}」", c.name)).font(.subheadline.weight(.bold)).glassText()
                Text(LD(subtitle)).font(.caption2).glassText(.white.opacity(0.65))
                Spacer()
                MiniGlassButton(title: button, enabled: !locked, tint: GameColor.amber, action: action)
            }
            BaseBar(label: LS("经营"), value: c.business, color: GameColor.mint)
            BaseBar(label: LS("隐蔽"), value: c.stealth, color: GameColor.sky)
            BaseBar(label: LS("人脉"), value: c.network, color: GameColor.purple)
            BaseBar(label: LS("野心"), value: c.ambition, color: GameColor.coral)
            BaseBar(label: LS("忠诚"), value: c.loyalty / 100, color: BaseText.loyaltyColor(c.loyalty), trailing: "\(Int(c.loyalty))")
        }
        .padding(12).gamePanel(16)
    }

    // MARK: 记录

    private func logCard(_ b: Base) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("最近"), symbol: "clock.arrow.circlepath", color: .white)
            ForEach(Array(b.log.suffix(8).reversed().enumerated()), id: \.offset) { _, l in
                Text(LD(l)).font(.caption).glassText(.white.opacity(0.75))
            }
        }
        .sheetCard()
    }
}
