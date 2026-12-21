import SwiftUI

// MARK: - 1.9 国家面板
// 建国前：条件、三种建国方式、国名。建国后：国库、法律、护照、军队、外交、对手的国家和国教。
// 旁观模式里一样能看，按钮会提示用干预点。

struct NationPane: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var host: String?
    @State private var nameIndex = 0
    @State private var foundMethod: NationMethodDef?
    @State private var lobbyOpen = false
    @State private var rescueOpen = false
    @State private var raidOpen = false
    @State private var ministerOpen = false
    @State private var faithOpen = false
    @State private var moneyOpen = false
    @State private var tab: NationTab = NationPane.demoTab ?? .overview
    /// 截图用：直接打开某一页
    static var demoTab: NationTab?

    private var d: NationDef? { e.nationDef }

    var body: some View {
        VStack(spacing: 12) {
            if d == nil {
                Text(LS("这个版本没有建国。")).font(.callout).glassText(.white.opacity(0.8)).empireCard()
            } else if let n = e.myNation {
                // 1.18：国家经营分成几页，每页的卡片分开包，界面结构不会太深
                AnyView(NationTabBar(tab: $tab))
                if n.econ?.distress != nil { AnyView(NationDistressCard(game: game, e: e)) }
                // 1.20：换页时新的一页从下面轻轻浮上来（跟着页签的弹簧动画）
                nationPage(n)
                    .id(tab)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal: .opacity))
            } else {
                beforeFounding
            }
            AnyView(rivalNationsCard)
            if e.myNation == nil, (e.nationWorld.holdings ?? []).isEmpty == false || e.nationWorld.cooldownUntil != nil {
                AnyView(NationAfterCard(e: e))
            }
        }
    }

    private func nationPage(_ n: Nation) -> AnyView {
        AnyView(VStack(spacing: 12) {
            switch tab {
            case .budget:
                AnyView(NationBudgetCard(game: game, e: e))
            case .industry:
                AnyView(NationParksCard(game: game, e: e))
                AnyView(NationPeopleCard(e: e))
                AnyView(lawsCard(n))
            case .debt:
                AnyView(NationDebtCard(game: game, e: e))
                AnyView(NationCurrencyCard(game: game, e: e))
            case .diplomacy:
                AnyView(diplomacyCard(n))
                AnyView(faithCard(n))
            case .security:
                AnyView(militaryCard(n))
            default:
                AnyView(overview(n))
                AnyView(NationLedgerCard(e: e))
                AnyView(treasuryCard(n))
            }
        })
    }

    // MARK: 建国前

    private var chosenHost: String { host.flatMap { h in e.nationHosts.contains(h) ? h : nil } ?? e.nationCandidate }
    private var chosenName: String {
        guard let names = d?.names, !names.isEmpty else { return LS("暗流自由邦") }
        let used = Set(e.rivalNations.map(\.name))
        let free = names.filter { !used.contains($0) }
        let pool = free.isEmpty ? names : free
        return pool[nameIndex % pool.count]
    }

    private var beforeFounding: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                PaneHeader(title: LS("建立自己的国家"), symbol: "flag.fill", color: GameColor.mint)
                Text(LS("渗透够深、安全屋够多、身家够厚的时候，暗流可以从地下走到台前。国家按公司的方式经营：预算、产业园、国债、法律、护照和安保合同；经营不好会破产清算，没有任何伤亡。拿到足够多国家的承认，也是一种赢法。"))
                    .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                ForEach(e.nationChecks(chosenHost), id: \.self) { c in
                    Label(LD(c.text), systemImage: c.ok ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.caption.weight(.semibold)).glassText(c.ok ? GameColor.mint : .white.opacity(0.65))
                }
                if e.nationHosts.count > 1 {
                    Text(LS("在哪里建")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6)).padding(.top, 2)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(e.nationHosts, id: \.self) { h in
                                MiniGlassButton(title: LD(e.name(h)), tint: h == chosenHost ? GameColor.mint : nil) { host = h }
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Text(LS("国名")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                    Text(LD(chosenName)).font(.subheadline.weight(.bold)).glassText(GameColor.mint)
                    Spacer()
                    MiniGlassButton(title: LS("换一个")) { nameIndex += 1 }
                }
            }
            .empireCard(tint: GameColor.mint.opacity(0.5))

            ForEach(d?.methods ?? []) { m in methodCard(m) }
        }
        .confirmationDialog(foundMethod.map { LS("用「{0}」建立{1}？", $0.name, chosenName) } ?? "", isPresented: Binding(get: { foundMethod != nil }, set: { if !$0 { foundMethod = nil } }), titleVisibility: .visible) {
            if let m = foundMethod {
                Button(LS("建国，花 {0}", Money.format(e.nationCost(m)))) {
                    var err: String?
                    let h = chosenHost, nm = chosenName
                    game.act { err = $0.foundNation(m.id, host: h, name: nm) }
                    if let err { game.showToast(err) }
                    foundMethod = nil
                }
                Button(LS("再想想"), role: .cancel) { foundMethod = nil }
            }
        } message: {
            if let m = foundMethod {
                Text(LD(m.id == "proxy" ? LS("代理人大约 {0}% 能上台；失败的话代理人被捕，钱只回来一半。", Int(e.proxyChance(chosenHost) * 100)) : LS("全球执法压力会上升一些。")))
            }
        }
    }

    private func methodCard(_ m: NationMethodDef) -> some View {
        let block = e.canFoundNation(m.id, host: chosenHost)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: m.symbol).font(.system(size: 15, weight: .bold)).glassText(GameColor.mint)
                    .frame(width: 36, height: 36).gameGlass(Circle(), tint: GameColor.mint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LD(m.name)).font(.subheadline.weight(.bold)).glassText()
                    Text(LS("花 {0} · 民心起点 {1} · 领土半径 {2} 公里", Money.format(e.nationCost(m)), Int(m.support), Int(m.radiusKm))).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            Text(LD(m.desc)).font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            if m.id == "proxy" {
                if let o = e.proxyFigure(chosenHost) {
                    Label(LS("靠「{0}」夺权，大约 {1}% 能成", o.codename, Int(e.proxyChance(chosenHost) * 100)), systemImage: "person.badge.key.fill").font(.caption2.weight(.semibold)).glassText(GameColor.amber)
                } else {
                    Label(LS("要在{0}有一个三级以上的代理人", LD(e.name(chosenHost))), systemImage: "person.badge.key").font(.caption2).glassText(.white.opacity(0.6))
                }
            }
            if m.id == "seastead", let s = e.nearestSeastead(chosenHost) {
                Label(LS("离{0}最近的公海礁盘：{1}", LD(e.name(chosenHost)), s.name), systemImage: "water.waves").font(.caption2).glassText(GameColor.sky)
            }
            HStack {
                if let block { Text(LD(block)).font(.caption2).glassText(GameColor.coral.opacity(0.9)).lineLimit(2) }
                Spacer()
                MiniGlassButton(title: LS("用这个方式建国"), enabled: block == nil, tint: GameColor.mint) {
                    if let block { game.showToast(block) } else { foundMethod = m }
                }
            }
        }
        .empireCard()
    }

    // MARK: 建国后

    private func methodName(_ id: String) -> String { d?.method(id).name ?? id }

    private func overview(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "flag.fill").font(.system(size: 17, weight: .bold)).glassText(GameColor.mint)
                    .frame(width: 40, height: 40).gameGlass(Circle(), tint: GameColor.mint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LD(n.name)).font(.headline).glassText()
                    Text(LS("{0} · 首都 {1} · 第 {2} 天建国", methodName(n.method), n.capitalName, n.foundedDay)).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            meter(LS("民心"), n.support, color: n.support >= 50 ? GameColor.mint : n.support >= 30 ? GameColor.amber : GameColor.coral,
                  note: LS("往 {0} 走", Int(e.supportTarget)))
            meter(LS("正统"), n.legitimacy, color: GameColor.sky, note: nil)
            meter(LS("筹码"), n.leverage, color: GameColor.purple, note: nil)
            HStack(spacing: 6) {
                Pill(text: LS("承认 {0}/{1}", n.recognized.count, d?.recognizeWin ?? 12), symbol: "hand.raised.fill", color: GameColor.mint)
                if !n.sanctions.isEmpty { Pill(text: LS("制裁 {0}", n.sanctions.count), symbol: "xmark.octagon.fill", color: GameColor.coral) }
                Pill(text: LS("安保实力 {0}", Int(e.nationPower)), symbol: "shield.lefthalf.filled", color: GameColor.amber)
                if n.conflicts > 0 { Pill(text: LS("冲突 {0}/{1} 胜", n.conflictsWon, n.conflicts), color: .white) }
            }
            if n.support < 30 {
                Label(LS("民心太低，居民会要求投票解散国家（就是破产清算）"), systemImage: "exclamationmark.triangle.fill").font(.caption2.weight(.semibold)).glassText(GameColor.coral)
            }
            Text(LS("地图上，{0}的领土画成以首都为中心、半径 {1} 公里的圆圈和旗帜。", n.name, Int(n.radiusKm)))
                .font(.caption2).glassText(.white.opacity(0.6))
        }
        .empireCard(tint: GameColor.mint.opacity(0.5))
    }

    private func meter(_ title: String, _ v: Double, color: Color, note: String?) -> some View {
        HStack(spacing: 8) {
            Text(LD(title)).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.75)).frame(width: 30, alignment: .leading)
            GlassMeter(value: v / 100, color: color, height: 7)
            Text("\(Int(v))").font(.caption2.weight(.bold)).monospacedDigit().glassText().frame(width: 24, alignment: .trailing)
            if let note { Text(LD(note)).font(.system(size: 9)).glassText(.white.opacity(0.55)).frame(width: 46, alignment: .leading) }
        }
    }

    private func treasuryCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("国库"), symbol: "building.columns.fill", color: GameColor.amber, trailing: Money.format(n.treasury))
            HStack(spacing: 12) {
                stat(LS("每天收入"), "+\(Money.format(n.incomeToday))", GameColor.mint)
                stat(LS("每天支出"), "-\(Money.format(n.upkeepToday))", GameColor.coral)
                stat(LS("过境航线"), LS("{0} 条", e.nationRoutes), .white)
            }
            HStack(spacing: 8) {
                Text(LS("关税")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.7))
                MiniGlassButton(title: "−", enabled: n.tariff > 0) { game.act { $0.setNationTariff(max(0, n.tariff - 0.01)) } }
                Text("\(Int((n.tariff * 100).rounded()))%").font(.subheadline.weight(.bold)).monospacedDigit().glassText(GameColor.amber).frame(width: 40)
                MiniGlassButton(title: "+", enabled: n.tariff < 0.3) { game.act { $0.setNationTariff(min(0.3, n.tariff + 0.01)) } }
                Spacer()
                Text(LD(n.tariff > 0.05 ? LS("太高会伤民心") : LS("低税养人气"))).font(.caption2).glassText(.white.opacity(0.6))
            }
            HStack(spacing: 6) {
                MiniGlassButton(title: LS("调 {0} 到公司", Money.format(20)), enabled: e.canWithdraw(20) == nil, tint: GameColor.amber) {
                    if let r = e.canWithdraw(20) { game.showToast(r) } else { game.act { $0.withdrawTreasury(20) } }
                }
                MiniGlassButton(title: LS("存 {0} 进国库", Money.format(20)), enabled: e.canDeposit(20) == nil) {
                    if let r = e.canDeposit(20) { game.showToast(r) } else { game.act { $0.depositTreasury(20) } }
                }
            }
            Text(LS("从国库往公司调钱会引来一点执法注意。国库见底时，评级还行会自动借短期债；借不到就付不出安保合同，拖久了会违约。"))
                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            GlassDivider()
            HStack(spacing: 10) {
                Image(systemName: "person.text.rectangle.fill").font(.subheadline.weight(.bold)).glassText(GameColor.sky)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("外交护照")).font(.footnote.weight(.semibold)).glassText()
                    Text(LS("给灯塔发一本真护照：身份暴露度降 30，追捕的人跟丢。发多了会进黑名单。已发 {0} 本", n.passports)).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
                let r = e.canIssuePassport()
                MiniGlassButton(title: r == nil ? LS("发一本") : LS("{0} 天后", e.passportCooldownLeft), enabled: r == nil, tint: GameColor.sky) {
                    if let r { game.showToast(r) } else { game.act { $0.issuePassport() } }
                }
            }
        }
        .empireCard(tint: GameColor.amber.opacity(0.5))
    }

    private func stat(_ t: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LD(t)).font(.caption2).glassText(.white.opacity(0.6))
            Text(LD(v)).font(.footnote.weight(.bold)).monospacedDigit().glassText(c)
        }
    }

    private func lawsCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("法律"), symbol: "text.book.closed.fill", color: GameColor.sky, trailing: LS("{0} 条生效", n.laws.count))
            ForEach(d?.laws ?? []) { l in
                let on = n.laws.contains(l.id)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: l.symbol).font(.subheadline.weight(.bold)).glassText(on ? GameColor.sky : .white.opacity(0.6)).frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(LD(l.name)).font(.footnote.weight(.semibold)).glassText()
                            if on { Pill(text: LS("生效中"), color: GameColor.sky) }
                        }
                        Text(LD(l.desc)).font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    let r = e.canEnact(l.id)
                    MiniGlassButton(title: on ? LS("废除") : (l.cost > 0 ? LS("颁布 {0}", Money.format(l.cost)) : LS("颁布")), enabled: on || r == nil, tint: on ? nil : GameColor.sky) {
                        if !on, let r { game.showToast(r) } else { game.act { $0.toggleLaw(l.id) } }
                    }
                }
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.4))
    }

    private func militaryCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("安保合同"), symbol: "shield.lefthalf.filled", color: GameColor.coral, trailing: LS("{0}/{1} 份 · 安保实力 {2}", e.totalUnits, d?.maxUnits ?? 8, Int(e.nationPower)))
            Text(LS("安保只用来威慑、护航和守边界，没有任何伤亡。自建团队便宜，但每份都让民心低一点；外包给安保公司贵 50%，付不起钱合同就到期。灯塔从不上前线。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            ForEach(d?.units ?? []) { u in
                let mine = n.units[u.id] ?? 0, merc = n.mercs[u.id] ?? 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: u.symbol).font(.subheadline.weight(.bold)).glassText(GameColor.coral).frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(LD(u.name))\(mine + merc > 0 ? " × \(mine + merc)" : "")").font(.footnote.weight(.semibold)).glassText()
                            Text(LS("安保实力 {0} · 每天 {1}{2}", Int(u.power), Money.format(u.upkeep), merc > 0 ? LS(" · 其中 {0} 份外包", merc) : "")).font(.caption2).glassText(.white.opacity(0.65))
                        }
                        Spacer()
                    }
                    Text(LD(u.desc)).font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        let r1 = e.canRecruit(u.id, merc: false), r2 = e.canRecruit(u.id, merc: true)
                        MiniGlassButton(title: LS("自建 {0}", Money.format(e.recruitCost(u, merc: false))), enabled: r1 == nil, tint: GameColor.coral) {
                            if let r1 { game.showToast(r1) } else { game.act { $0.recruit(u.id, merc: false) } }
                        }
                        MiniGlassButton(title: LS("外包 {0}", Money.format(e.recruitCost(u, merc: true))), enabled: r2 == nil) {
                            if let r2 { game.showToast(r2) } else { game.act { $0.recruit(u.id, merc: true) } }
                        }
                        if mine + merc > 0 { MiniGlassButton(title: LS("解约一份")) { game.act { $0.disband(u.id) } } }
                        Spacer()
                    }
                }
                GlassDivider()
            }
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.checkmark").font(.subheadline.weight(.bold)).glassText(GameColor.amber)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("安保部长")).font(.footnote.weight(.semibold)).glassText()
                    Text(LD(e.defenseMinister.map { LS("「{0}」· 每级让安保实力 +10%，居民也不容易闹到投票", $0.codename) } ?? LS("没人。可以让二级以上的代理人兼任"))).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
                MiniGlassButton(title: e.defenseMinister == nil ? LS("任命") : LS("换人"), enabled: !e.ministerCandidates.isEmpty) {
                    if e.ministerCandidates.isEmpty { game.showToast(LS("没有二级以上的代理人")) } else { ministerOpen = true }
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "bolt.shield.fill").font(.subheadline.weight(.bold)).glassText(GameColor.purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(LS("快速应对")).font(.footnote.weight(.semibold)).glassText()
                    Text(LS("要有快速应对小组。每次 {0}，之后休整 20 天", Money.format(e.specialOpCost))).font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            HStack(spacing: 6) {
                let r = e.canSpecialOp()
                MiniGlassButton(title: LS("接回被扣的人"), enabled: r == nil && !e.arrestedOperatives.isEmpty, tint: GameColor.purple) {
                    if let r { game.showToast(r) } else if e.arrestedOperatives.isEmpty { game.showToast(LS("现在没有人被捕")) } else { rescueOpen = true }
                }
                MiniGlassButton(title: LS("查封对手仓库"), enabled: r == nil && !e.rivalsAlive.isEmpty, tint: GameColor.purple) {
                    if let r { game.showToast(r) } else { raidOpen = true }
                }
                Spacer()
            }
        }
        .empireCard(tint: GameColor.coral.opacity(0.4))
        .confirmationDialog(LS("谁来当安保部长？"), isPresented: $ministerOpen, titleVisibility: .visible) {
            ForEach(e.ministerCandidates) { o in
                Button(LS("「{0}」· {1}", o.codename, e.opDef.specialty(o.specialty).name)) { game.act { $0.appointMinister(o.id) } }
            }
            if e.defenseMinister != nil { Button(LS("撤掉现在的部长"), role: .destructive) { game.act { $0.appointMinister(nil) } } }
            Button(LS("取消"), role: .cancel) {}
        }
        .confirmationDialog(LS("去接谁？"), isPresented: $rescueOpen, titleVisibility: .visible) {
            ForEach(e.arrestedOperatives) { o in
                Button(LS("「{0}」· 关在{1}", o.codename, LD(e.name(o.country)))) { game.act { $0.specialRescue(o.id) } }
            }
            Button(LS("取消"), role: .cancel) {}
        }
        .confirmationDialog(LS("查封哪个集团的仓库？"), isPresented: $raidOpen, titleVisibility: .visible) {
            ForEach(e.rivalsAlive.filter { $0.relation == .rival }) { r in
                Button(LD(r.name)) { game.act { $0.specialRaid(r.id) } }
            }
            Button(LS("取消"), role: .cancel) {}
        }
    }

    private func diplomacyCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("外交"), symbol: "globe.europe.africa.fill", color: GameColor.mint, trailing: LS("{0} 国承认", n.recognized.count))
            Text(LS("每十天各国会重新掂量你：正统越高、在当地渗透越深、是你盟友，越容易承认；警觉高的大国可能制裁你。拿到 {0} 个国家的承认就赢了。", d?.recognizeWin ?? 12))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            if !n.recognized.isEmpty {
                Text(LS("承认你的：") + n.recognized.map { LD(e.name($0)) }.joined(separator: LS("、"))).font(.caption).glassText(GameColor.mint)
            }
            if !n.sanctions.isEmpty {
                Text(LS("在制裁你的：") + n.sanctions.map { LD(e.name($0)) }.joined(separator: LS("、"))).font(.caption).glassText(GameColor.coral)
            }
            HStack {
                let cd = e.lobbyCooldownLeft
                MiniGlassButton(title: cd > 0 ? LS("外交官 {0} 天后回来", cd) : LS("派外交官游说 {0}", Money.format(d?.lobbyCost ?? 25)), enabled: cd == 0 && n.treasury >= (d?.lobbyCost ?? 25), tint: GameColor.mint) {
                    if cd > 0 { game.showToast(LS("外交官还在路上")) } else if n.treasury < (d?.lobbyCost ?? 25) { game.showToast(LS("国库不够")) } else { lobbyOpen = true }
                }
                Spacer()
            }
        }
        .empireCard(tint: GameColor.mint.opacity(0.4))
        .confirmationDialog(LS("去哪国游说？"), isPresented: $lobbyOpen, titleVisibility: .visible) {
            ForEach(e.lobbyTargets, id: \.self) { c in
                Button("\(LD(e.name(c)))\(n.sanctions.contains(c) ? LS(" · 劝它解除制裁") : "") · \(Int(e.lobbyChance(c) * 100))%") { game.act { $0.lobby(c) } }
            }
            Button(LS("取消"), role: .cancel) {}
        }
    }

    private func faithCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("国教"), symbol: "sparkles", color: GameColor.sky)
            if let f = e.faithDef(n.stateFaith) {
                HStack(spacing: 8) {
                    Image(systemName: f.symbol).glassText(FaithPane.color(f.color))
                    Text(LS("{0}是国教", f.name)).font(.footnote.weight(.semibold)).glassText()
                }
                Text(LS("信这个教团的代理人更忠心，教团好感每天上涨，民心也高一点；和它合不来的教团会越来越冷淡。")).font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(LS("还没有国教。立一个教团为国教，它的信众会更忠心，民心也会好一点。以后换国教，民心和原来的教团好感都会大跌。")).font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                MiniGlassButton(title: n.stateFaith == nil ? LS("立国教") : LS("换国教"), tint: GameColor.sky) { faithOpen = true }
                Spacer()
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.4))
        .confirmationDialog(LS("立哪个教团为国教？"), isPresented: $faithOpen, titleVisibility: .visible) {
            ForEach(e.faiths.filter { $0.id != n.stateFaith }) { f in
                Button(LS("{0} · 信众 {1} 人", f.name, e.members(f.id).count)) { game.act { $0.setStateFaith(f.id) } }
            }
            if n.stateFaith != nil { Button(LS("不要国教了"), role: .destructive) { game.act { $0.setStateFaith(nil) } } }
            Button(LS("取消"), role: .cancel) {}
        }
    }

    // MARK: 对手的国家

    private var rivalNationsCard: some View {
        let plots = e.visiblePlots
        let nations = e.rivalNations
        return Group {
            if !plots.isEmpty || !nations.isEmpty || !e.nationWorld.fallen.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    PaneHeader(title: LS("AI 商会的国家"), symbol: "flag.2.crossed.fill", color: GameColor.coral)
                    ForEach(plots, id: \.rival) { p in
                        let r = e.rival(p.rival)
                        HStack(spacing: 10) {
                            Image(systemName: "eye.trianglebadge.exclamationmark.fill").glassText(GameColor.amber)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(LS("{0}在{1}筹备建国", r?.name ?? LS("某集团"), LD(e.name(p.host)))).font(.footnote.weight(.semibold)).glassText()
                                Text(LS("还有 {0} 天", max(0, p.day - e.state.dayInt))).font(.caption2).glassText(.white.opacity(0.7))
                            }
                            Spacer()
                            let b = e.canBlockPlot(p.rival)
                            MiniGlassButton(title: LS("搅黄 {0}", Money.format(d?.rival.blockCost ?? 40)), enabled: b == nil, tint: GameColor.amber) {
                                if let b { game.showToast(b) } else { game.act { $0.blockPlot(p.rival) } }
                            }
                        }
                    }
                    ForEach(nations) { rn in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                Image(systemName: "flag.fill").glassText(RivalsPane.color(rn.color))
                                    .frame(width: 32, height: 32).gameGlass(Circle(), tint: RivalsPane.color(rn.color))
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 6) {
                                        Text(LD(rn.name)).font(.footnote.weight(.bold)).glassText()
                                        if rn.stance == .allied { Pill(text: LS("盟国"), color: GameColor.mint) }
                                    }
                                    Text(LS("{0} · {1} · {2} · 安保实力 {3}", rn.group, methodName(rn.method), rn.capitalName, Int(rn.power))).font(.caption2).glassText(.white.opacity(0.7))
                                    if let ec = rn.econ {
                                        Text(LS("评级 {0} · 关税 {1}% · {2}{3}", e.ratingName(ec.rating), Int((ec.tariff * 100).rounded()), NationText.style(ec.style), ec.distressUntil != nil ? LS(" · 重组中") : ""))
                                            .font(.caption2.weight(.semibold)).glassText(ec.distressUntil != nil ? GameColor.coral : GameColor.amber)
                                    }
                                }
                                Spacer()
                            }
                            if rn.stance == .hostile {
                                HStack(spacing: 6) {
                                    let a = e.canAllyNation(rn.id), s = e.canSubvert(rn.id)
                                    MiniGlassButton(title: LS("结盟 {0}", Money.format(e.allyNationCost)), enabled: a == nil, tint: GameColor.mint) {
                                        if let a { game.showToast(a) } else { game.act { $0.allyNation(rn.id) } }
                                    }
                                    MiniGlassButton(title: LS("从内部瓦解 {0}%", Int(e.subvertChance(rn.id) * 100)), enabled: s == nil, tint: GameColor.coral) {
                                        if let s { game.showToast(s) } else { game.act { $0.subvertNation(rn.id) } }
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                    if !e.nationWorld.fallen.isEmpty {
                        Text(LS("已经倒掉的国家：") + e.nationWorld.fallen.joined(separator: LS("、"))).font(.caption2).glassText(.white.opacity(0.55))
                    }
                }
                .empireCard(tint: GameColor.coral.opacity(0.35))
            }
        }
    }
}
