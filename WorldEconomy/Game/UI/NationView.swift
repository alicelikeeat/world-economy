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

    private var d: NationDef? { e.nationDef }

    var body: some View {
        VStack(spacing: 12) {
            if d == nil {
                Text("这个版本没有建国。").font(.callout).glassText(.white.opacity(0.8)).empireCard()
            } else if let n = e.myNation {
                overview(n)
                treasuryCard(n)
                lawsCard(n)
                militaryCard(n)
                diplomacyCard(n)
                faithCard(n)
            } else {
                beforeFounding
            }
            rivalNationsCard
        }
    }

    // MARK: 建国前

    private var chosenHost: String { host.flatMap { h in e.nationHosts.contains(h) ? h : nil } ?? e.nationCandidate }
    private var chosenName: String {
        guard let names = d?.names, !names.isEmpty else { return "暗流自由邦" }
        let used = Set(e.rivalNations.map(\.name))
        let free = names.filter { !used.contains($0) }
        let pool = free.isEmpty ? names : free
        return pool[nameIndex % pool.count]
    }

    private var beforeFounding: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                PaneHeader(title: "建立自己的国家", symbol: "flag.fill", color: GameColor.mint)
                Text("渗透够深、安全屋够多、身家够厚的时候，暗流可以从地下走到台前。国家有国库、法律、护照和军队；军队只用来威慑、护航和守边界。拿到足够多国家的承认，也是一种赢法。")
                    .font(.caption).glassText(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                ForEach(e.nationChecks(chosenHost), id: \.self) { c in
                    Label(c.text, systemImage: c.ok ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.caption.weight(.semibold)).glassText(c.ok ? GameColor.mint : .white.opacity(0.65))
                }
                if e.nationHosts.count > 1 {
                    Text("在哪里建").font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6)).padding(.top, 2)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(e.nationHosts, id: \.self) { h in
                                MiniGlassButton(title: e.name(h), tint: h == chosenHost ? GameColor.mint : nil) { host = h }
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Text("国名").font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                    Text(chosenName).font(.subheadline.weight(.bold)).glassText(GameColor.mint)
                    Spacer()
                    MiniGlassButton(title: "换一个") { nameIndex += 1 }
                }
            }
            .empireCard(tint: GameColor.mint.opacity(0.5))

            ForEach(d?.methods ?? []) { m in methodCard(m) }
        }
        .confirmationDialog(foundMethod.map { "用「\($0.name)」建立\(chosenName)？" } ?? "", isPresented: Binding(get: { foundMethod != nil }, set: { if !$0 { foundMethod = nil } }), titleVisibility: .visible) {
            if let m = foundMethod {
                Button("建国，花 \(Money.format(e.nationCost(m)))") {
                    var err: String?
                    let h = chosenHost, nm = chosenName
                    game.act { err = $0.foundNation(m.id, host: h, name: nm) }
                    if let err { game.showToast(err) }
                    foundMethod = nil
                }
                Button("再想想", role: .cancel) { foundMethod = nil }
            }
        } message: {
            if let m = foundMethod {
                Text(m.id == "proxy" ? "政变大约 \(Int(e.proxyChance(chosenHost) * 100))% 能成；失败的话代理人被捕，钱只回来一半。" : "全球执法压力会上升一些。")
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
                    Text(m.name).font(.subheadline.weight(.bold)).glassText()
                    Text("花 \(Money.format(e.nationCost(m))) · 民心起点 \(Int(m.support)) · 领土半径 \(Int(m.radiusKm)) 公里").font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            Text(m.desc).font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            if m.id == "proxy" {
                if let o = e.proxyFigure(chosenHost) {
                    Label("靠「\(o.codename)」夺权，大约 \(Int(e.proxyChance(chosenHost) * 100))% 能成", systemImage: "person.badge.key.fill").font(.caption2.weight(.semibold)).glassText(GameColor.amber)
                } else {
                    Label("要在\(e.name(chosenHost))有一个三级以上的代理人", systemImage: "person.badge.key").font(.caption2).glassText(.white.opacity(0.6))
                }
            }
            if m.id == "seastead", let s = e.nearestSeastead(chosenHost) {
                Label("离\(e.name(chosenHost))最近的公海礁盘：\(s.name)", systemImage: "water.waves").font(.caption2).glassText(GameColor.sky)
            }
            HStack {
                if let block { Text(block).font(.caption2).glassText(GameColor.coral.opacity(0.9)).lineLimit(2) }
                Spacer()
                MiniGlassButton(title: "用这个方式建国", enabled: block == nil, tint: GameColor.mint) {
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
                    Text(n.name).font(.headline).glassText()
                    Text("\(methodName(n.method)) · 首都 \(n.capitalName) · 第 \(n.foundedDay) 天建国").font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            meter("民心", n.support, color: n.support >= 50 ? GameColor.mint : n.support >= 30 ? GameColor.amber : GameColor.coral,
                  note: "往 \(Int(e.supportTarget)) 走")
            meter("正统", n.legitimacy, color: GameColor.sky, note: nil)
            meter("筹码", n.leverage, color: GameColor.purple, note: nil)
            HStack(spacing: 6) {
                Pill(text: "承认 \(n.recognized.count)/\(d?.recognizeWin ?? 12)", symbol: "hand.raised.fill", color: GameColor.mint)
                if !n.sanctions.isEmpty { Pill(text: "制裁 \(n.sanctions.count)", symbol: "xmark.octagon.fill", color: GameColor.coral) }
                Pill(text: "军力 \(Int(e.nationPower))", symbol: "shield.lefthalf.filled", color: GameColor.amber)
                if n.conflicts > 0 { Pill(text: "冲突 \(n.conflictsWon)/\(n.conflicts) 胜", color: .white) }
            }
            if n.support < 30 {
                Label("民心太低会出政变，国家可能一夜之间没了", systemImage: "exclamationmark.triangle.fill").font(.caption2.weight(.semibold)).glassText(GameColor.coral)
            }
            Text("地图上，\(n.name)的领土画成以首都为中心、半径 \(Int(n.radiusKm)) 公里的圆圈和旗帜。")
                .font(.caption2).glassText(.white.opacity(0.6))
        }
        .empireCard(tint: GameColor.mint.opacity(0.5))
    }

    private func meter(_ title: String, _ v: Double, color: Color, note: String?) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.75)).frame(width: 30, alignment: .leading)
            GlassMeter(value: v / 100, color: color, height: 7)
            Text("\(Int(v))").font(.caption2.weight(.bold)).monospacedDigit().glassText().frame(width: 24, alignment: .trailing)
            if let note { Text(note).font(.system(size: 9)).glassText(.white.opacity(0.55)).frame(width: 46, alignment: .leading) }
        }
    }

    private func treasuryCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "国库", symbol: "building.columns.fill", color: GameColor.amber, trailing: Money.format(n.treasury))
            HStack(spacing: 12) {
                stat("每天收入", "+\(Money.format(n.incomeToday))", GameColor.mint)
                stat("军费", "-\(Money.format(n.upkeepToday))", GameColor.coral)
                stat("过境航线", "\(e.nationRoutes) 条", .white)
            }
            HStack(spacing: 8) {
                Text("关税").font(.caption2.weight(.semibold)).glassText(.white.opacity(0.7))
                MiniGlassButton(title: "−", enabled: n.tariff > 0) { game.act { $0.setNationTariff(max(0, n.tariff - 0.01)) } }
                Text("\(Int((n.tariff * 100).rounded()))%").font(.subheadline.weight(.bold)).monospacedDigit().glassText(GameColor.amber).frame(width: 40)
                MiniGlassButton(title: "+", enabled: n.tariff < 0.3) { game.act { $0.setNationTariff(min(0.3, n.tariff + 0.01)) } }
                Spacer()
                Text(n.tariff > 0.05 ? "太高会伤民心" : "低税养人气").font(.caption2).glassText(.white.opacity(0.6))
            }
            HStack(spacing: 6) {
                MiniGlassButton(title: "调 \(Money.format(20)) 到公司", enabled: e.canWithdraw(20) == nil, tint: GameColor.amber) {
                    if let r = e.canWithdraw(20) { game.showToast(r) } else { game.act { $0.withdrawTreasury(20) } }
                }
                MiniGlassButton(title: "存 \(Money.format(20)) 进国库", enabled: e.canDeposit(20) == nil) {
                    if let r = e.canDeposit(20) { game.showToast(r) } else { game.act { $0.depositTreasury(20) } }
                }
            }
            Text("从国库往公司调钱会引来一点执法注意。国库不够付军费时从公司账上扣，公司也没钱就欠饷，雇佣兵会走人。")
                .font(.caption2).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
            GlassDivider()
            HStack(spacing: 10) {
                Image(systemName: "person.text.rectangle.fill").font(.subheadline.weight(.bold)).glassText(GameColor.sky)
                VStack(alignment: .leading, spacing: 1) {
                    Text("外交护照").font(.footnote.weight(.semibold)).glassText()
                    Text("给灯塔发一本真护照：身份暴露度降 30，追捕的人跟丢。发多了会进黑名单。已发 \(n.passports) 本").font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
                let r = e.canIssuePassport()
                MiniGlassButton(title: r == nil ? "发一本" : "\(e.passportCooldownLeft) 天后", enabled: r == nil, tint: GameColor.sky) {
                    if let r { game.showToast(r) } else { game.act { $0.issuePassport() } }
                }
            }
        }
        .empireCard(tint: GameColor.amber.opacity(0.5))
    }

    private func stat(_ t: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(.caption2).glassText(.white.opacity(0.6))
            Text(v).font(.footnote.weight(.bold)).monospacedDigit().glassText(c)
        }
    }

    private func lawsCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "法律", symbol: "text.book.closed.fill", color: GameColor.sky, trailing: "\(n.laws.count) 条生效")
            ForEach(d?.laws ?? []) { l in
                let on = n.laws.contains(l.id)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: l.symbol).font(.subheadline.weight(.bold)).glassText(on ? GameColor.sky : .white.opacity(0.6)).frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(l.name).font(.footnote.weight(.semibold)).glassText()
                            if on { Pill(text: "生效中", color: GameColor.sky) }
                        }
                        Text(l.desc).font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    let r = e.canEnact(l.id)
                    MiniGlassButton(title: on ? "废除" : (l.cost > 0 ? "颁布 \(Money.format(l.cost))" : "颁布"), enabled: on || r == nil, tint: on ? nil : GameColor.sky) {
                        if !on, let r { game.showToast(r) } else { game.act { $0.toggleLaw(l.id) } }
                    }
                }
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.4))
    }

    private func militaryCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "军队", symbol: "shield.lefthalf.filled", color: GameColor.coral, trailing: "\(e.totalUnits)/\(d?.maxUnits ?? 8) 支 · 军力 \(Int(e.nationPower))")
            Text("军队只用来威慑、护航和守边界。征兵便宜，但每支常备军都让民心低一点；雇佣兵贵 50%，军费也高，发不出饷就走。灯塔从不上前线。")
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            ForEach(d?.units ?? []) { u in
                let mine = n.units[u.id] ?? 0, merc = n.mercs[u.id] ?? 0
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: u.symbol).font(.subheadline.weight(.bold)).glassText(GameColor.coral).frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(u.name)\(mine + merc > 0 ? " × \(mine + merc)" : "")").font(.footnote.weight(.semibold)).glassText()
                            Text("军力 \(Int(u.power)) · 每天 \(Money.format(u.upkeep))\(merc > 0 ? " · 其中 \(merc) 支雇佣兵" : "")").font(.caption2).glassText(.white.opacity(0.65))
                        }
                        Spacer()
                    }
                    Text(u.desc).font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        let r1 = e.canRecruit(u.id, merc: false), r2 = e.canRecruit(u.id, merc: true)
                        MiniGlassButton(title: "征兵 \(Money.format(e.recruitCost(u, merc: false)))", enabled: r1 == nil, tint: GameColor.coral) {
                            if let r1 { game.showToast(r1) } else { game.act { $0.recruit(u.id, merc: false) } }
                        }
                        MiniGlassButton(title: "雇佣 \(Money.format(e.recruitCost(u, merc: true)))", enabled: r2 == nil) {
                            if let r2 { game.showToast(r2) } else { game.act { $0.recruit(u.id, merc: true) } }
                        }
                        if mine + merc > 0 { MiniGlassButton(title: "解散一支") { game.act { $0.disband(u.id) } } }
                        Spacer()
                    }
                }
                GlassDivider()
            }
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.checkmark").font(.subheadline.weight(.bold)).glassText(GameColor.amber)
                VStack(alignment: .leading, spacing: 1) {
                    Text("国防部长").font(.footnote.weight(.semibold)).glassText()
                    Text(e.defenseMinister.map { "「\($0.codename)」· 每级让军力 +10%，也压得住政变" } ?? "没人。可以让二级以上的代理人兼任").font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
                MiniGlassButton(title: e.defenseMinister == nil ? "任命" : "换人", enabled: !e.ministerCandidates.isEmpty) {
                    if e.ministerCandidates.isEmpty { game.showToast("没有二级以上的代理人") } else { ministerOpen = true }
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "bolt.shield.fill").font(.subheadline.weight(.bold)).glassText(GameColor.purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text("特种行动").font(.footnote.weight(.semibold)).glassText()
                    Text("要有特种部队。每次 \(Money.format(e.specialOpCost))，之后休整 20 天").font(.caption2).glassText(.white.opacity(0.7))
                }
                Spacer()
            }
            HStack(spacing: 6) {
                let r = e.canSpecialOp()
                MiniGlassButton(title: "营救被捕的人", enabled: r == nil && !e.arrestedOperatives.isEmpty, tint: GameColor.purple) {
                    if let r { game.showToast(r) } else if e.arrestedOperatives.isEmpty { game.showToast("现在没有人被捕") } else { rescueOpen = true }
                }
                MiniGlassButton(title: "突袭对手仓库", enabled: r == nil && !e.rivalsAlive.isEmpty, tint: GameColor.purple) {
                    if let r { game.showToast(r) } else { raidOpen = true }
                }
                Spacer()
            }
        }
        .empireCard(tint: GameColor.coral.opacity(0.4))
        .confirmationDialog("谁来当国防部长？", isPresented: $ministerOpen, titleVisibility: .visible) {
            ForEach(e.ministerCandidates) { o in
                Button("「\(o.codename)」· \(e.opDef.specialty(o.specialty).name)") { game.act { $0.appointMinister(o.id) } }
            }
            if e.defenseMinister != nil { Button("撤掉现在的部长", role: .destructive) { game.act { $0.appointMinister(nil) } } }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("去救谁？", isPresented: $rescueOpen, titleVisibility: .visible) {
            ForEach(e.arrestedOperatives) { o in
                Button("「\(o.codename)」· 关在\(e.name(o.country))") { game.act { $0.specialRescue(o.id) } }
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("突袭哪个集团？", isPresented: $raidOpen, titleVisibility: .visible) {
            ForEach(e.rivalsAlive.filter { $0.relation == .rival }) { r in
                Button(r.name) { game.act { $0.specialRaid(r.id) } }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func diplomacyCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: "外交", symbol: "globe.europe.africa.fill", color: GameColor.mint, trailing: "\(n.recognized.count) 国承认")
            Text("每十天各国会重新掂量你：正统越高、在当地渗透越深、是你盟友，越容易承认；警觉高的大国可能制裁你。拿到 \(d?.recognizeWin ?? 12) 个国家的承认就赢了。")
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            if !n.recognized.isEmpty {
                Text("承认你的：" + n.recognized.map { e.name($0) }.joined(separator: "、")).font(.caption).glassText(GameColor.mint)
            }
            if !n.sanctions.isEmpty {
                Text("在制裁你的：" + n.sanctions.map { e.name($0) }.joined(separator: "、")).font(.caption).glassText(GameColor.coral)
            }
            HStack {
                let cd = e.lobbyCooldownLeft
                MiniGlassButton(title: cd > 0 ? "外交官 \(cd) 天后回来" : "派外交官游说 \(Money.format(d?.lobbyCost ?? 25))", enabled: cd == 0 && n.treasury >= (d?.lobbyCost ?? 25), tint: GameColor.mint) {
                    if cd > 0 { game.showToast("外交官还在路上") } else if n.treasury < (d?.lobbyCost ?? 25) { game.showToast("国库不够") } else { lobbyOpen = true }
                }
                Spacer()
            }
        }
        .empireCard(tint: GameColor.mint.opacity(0.4))
        .confirmationDialog("去哪国游说？", isPresented: $lobbyOpen, titleVisibility: .visible) {
            ForEach(e.lobbyTargets, id: \.self) { c in
                Button("\(e.name(c))\(n.sanctions.contains(c) ? " · 劝它解除制裁" : "") · \(Int(e.lobbyChance(c) * 100))%") { game.act { $0.lobby(c) } }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func faithCard(_ n: Nation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: "国教", symbol: "sparkles", color: GameColor.sky)
            if let f = e.faithDef(n.stateFaith) {
                HStack(spacing: 8) {
                    Image(systemName: f.symbol).glassText(FaithPane.color(f.color))
                    Text("\(f.name)是国教").font(.footnote.weight(.semibold)).glassText()
                }
                Text("信这个教团的代理人更忠心，教团好感每天上涨，民心也高一点；和它合不来的教团会越来越冷淡。").font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("还没有国教。立一个教团为国教，它的信众会更忠心，民心也会好一点。以后换国教，民心和原来的教团好感都会大跌。").font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                MiniGlassButton(title: n.stateFaith == nil ? "立国教" : "换国教", tint: GameColor.sky) { faithOpen = true }
                Spacer()
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.4))
        .confirmationDialog("立哪个教团为国教？", isPresented: $faithOpen, titleVisibility: .visible) {
            ForEach(e.faiths.filter { $0.id != n.stateFaith }) { f in
                Button("\(f.name) · 信众 \(e.members(f.id).count) 人") { game.act { $0.setStateFaith(f.id) } }
            }
            if n.stateFaith != nil { Button("不要国教了", role: .destructive) { game.act { $0.setStateFaith(nil) } } }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: 对手的国家

    private var rivalNationsCard: some View {
        let plots = e.visiblePlots
        let nations = e.rivalNations
        return Group {
            if !plots.isEmpty || !nations.isEmpty || !e.nationWorld.fallen.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    PaneHeader(title: "AI 商会的国家", symbol: "flag.2.crossed.fill", color: GameColor.coral)
                    ForEach(plots, id: \.rival) { p in
                        let r = e.rival(p.rival)
                        HStack(spacing: 10) {
                            Image(systemName: "eye.trianglebadge.exclamationmark.fill").glassText(GameColor.amber)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(r?.name ?? "某集团")在\(e.name(p.host))筹备建国").font(.footnote.weight(.semibold)).glassText()
                                Text("还有 \(max(0, p.day - e.state.dayInt)) 天").font(.caption2).glassText(.white.opacity(0.7))
                            }
                            Spacer()
                            let b = e.canBlockPlot(p.rival)
                            MiniGlassButton(title: "搅黄 \(Money.format(d?.rival.blockCost ?? 40))", enabled: b == nil, tint: GameColor.amber) {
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
                                        Text(rn.name).font(.footnote.weight(.bold)).glassText()
                                        if rn.stance == .allied { Pill(text: "盟国", color: GameColor.mint) }
                                    }
                                    Text("\(rn.group) · \(methodName(rn.method)) · \(rn.capitalName) · 军力 \(Int(rn.power))").font(.caption2).glassText(.white.opacity(0.7))
                                }
                                Spacer()
                            }
                            if rn.stance == .hostile {
                                HStack(spacing: 6) {
                                    let a = e.canAllyNation(rn.id), s = e.canSubvert(rn.id)
                                    MiniGlassButton(title: "结盟 \(Money.format(e.allyNationCost))", enabled: a == nil, tint: GameColor.mint) {
                                        if let a { game.showToast(a) } else { game.act { $0.allyNation(rn.id) } }
                                    }
                                    MiniGlassButton(title: "从内部瓦解 \(Int(e.subvertChance(rn.id) * 100))%", enabled: s == nil, tint: GameColor.coral) {
                                        if let s { game.showToast(s) } else { game.act { $0.subvertNation(rn.id) } }
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                    if !e.nationWorld.fallen.isEmpty {
                        Text("已经倒掉的国家：" + e.nationWorld.fallen.joined(separator: "、")).font(.caption2).glassText(.white.opacity(0.55))
                    }
                }
                .empireCard(tint: GameColor.coral.opacity(0.35))
            }
        }
    }
}
