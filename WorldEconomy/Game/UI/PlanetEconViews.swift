import SwiftUI

// MARK: - 1.19 星球国家的经营界面
// 每张卡片是单独的小 View，用 AnyView 包起来，界面结构不会太深。

enum PlanetTab: String, CaseIterable, Identifiable {
    case overview, budget, port, debt
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return LS("总览")
        case .budget: return LS("预算")
        case .port: return LS("太空港")
        case .debt: return LS("星际债券")
        }
    }
    var symbol: String {
        switch self {
        case .overview: return "flag.fill"
        case .budget: return "chart.pie.fill"
        case .port: return "airplane.departure"
        case .debt: return "doc.text.fill"
        }
    }
}

/// 截图用：打开星球国家页时直接到哪一页
enum PlanetPane {
    static var demoTab: PlanetTab? = nil
    static var demoBody: String? = nil
}

struct PlanetTabBar: View {
    @Binding var tab: PlanetTab
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(PlanetTab.allCases) { t in
                    Button { tab = t } label: {
                        Label(t.title, systemImage: t.symbol).font(.caption.weight(.semibold)).lineLimit(1)
                            .glassText(tab == t ? GameColor.mint : .white.opacity(0.75))
                            .padding(.horizontal, 12).padding(.vertical, 8).contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .gameCapsule(tint: tab == t ? GameColor.mint : nil, interactive: true)
                }
            }
        }
    }
}

/// 星球国家卡片上的按钮：打开经营页
struct PlanetManageButton: View {
    @ObservedObject var game: GameController
    let bodyID: String
    @State private var show = PlanetPane.demoBody != nil
    var body: some View {
        SpaceActionButton(title: LS("管理国家"), symbol: "building.columns.fill", tint: GameColor.mint) { show = true }
            .sheet(isPresented: $show) {
                AnyView(PlanetNationSheet(game: game, bodyID: bodyID)).presentationDetents([.large]).legacySheetGlass()
            }
    }
}

/// 卡片上的一行摘要：国库、评级、每天净赚
struct PlanetSummaryLine: View {
    let e: GameEngine
    let n: SpaceNation
    var body: some View {
        if let ec = n.econ {
            let net = e.planetNet(n.body, ec)
            HStack(spacing: 6) {
                Pill(text: LS("国库 {0}", Money.format(ec.treasury.rounded())), symbol: "building.columns.fill", color: ec.treasury >= 0 ? GameColor.mint : GameColor.coral)
                Pill(text: LS("评级 {0}", e.ratingName(ec.rating)), symbol: "chart.line.uptrend.xyaxis", color: NationText.ratingColor(ec.rating))
                Pill(text: LS("每天 {0}", (net >= 0 ? "+" : "") + Money.format((net * 100).rounded() / 100)), symbol: "banknote.fill", color: net >= 0 ? GameColor.mint : GameColor.coral)
            }
        } else if let a = n.aiEcon {
            HStack(spacing: 6) {
                Pill(text: LS("评级 {0}", e.ratingName(a.rating)), symbol: "chart.line.uptrend.xyaxis", color: NationText.ratingColor(a.rating))
                Pill(text: NationText.style(a.style), symbol: "person.fill", color: .white)
                if a.distressUntil != nil { Pill(text: LS("重组中"), symbol: "exclamationmark.triangle.fill", color: GameColor.coral) }
            }
        }
    }
}

struct PlanetNationSheet: View {
    @ObservedObject var game: GameController
    let bodyID: String
    @State private var tab = PlanetPane.demoTab ?? .overview
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AnyView(content)
                .navigationTitle(LD(game.engine?.spaceNation(on: bodyID)?.name ?? LS("星球国家")))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(LS("完成")) { dismiss() } }
                }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 12) {
                PlanetTabBar(tab: $tab)
                if let e = game.engine, let n = e.spaceNation(on: bodyID), n.mine, let ec = n.econ {
                    AnyView(page(e, n, ec))
                } else {
                    Text(LS("这个国家已经不在了")).font(.subheadline).glassText(.white.opacity(0.7)).padding(.top, 30)
                }
            }
            .padding(16)
        }
    }

    private func page(_ e: GameEngine, _ n: SpaceNation, _ ec: PlanetEcon) -> AnyView {
        switch tab {
        case .overview:
            return AnyView(VStack(spacing: 12) {
                if ec.distress != nil { AnyView(PlanetDistressCard(e: e, n: n, ec: ec)) }
                AnyView(PlanetLedgerCard(e: e, n: n, ec: ec))
            })
        case .budget: return AnyView(PlanetBudgetCard(game: game, e: e, n: n, ec: ec))
        case .port: return AnyView(PlanetPortCard(game: game, e: e, n: n, ec: ec))
        case .debt: return AnyView(PlanetDebtCard(game: game, e: e, n: n, ec: ec))
        }
    }
}

// MARK: 总览

struct PlanetDistressCard: View {
    let e: GameEngine
    let n: SpaceNation
    let ec: PlanetEcon
    var body: some View {
        let left = max(0, (ec.distress?.until ?? 0) - e.state.dayInt)
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("重组期"), symbol: "exclamationmark.triangle.fill", color: GameColor.coral, trailing: LS("还剩 {0} 天", left))
            Text(LS("欠 {0}。重组期满时国库够还就结束，不够就破产清算：太空港和轨道站拍卖，前哨降一级、关停 20 天，星球回到原来的管理处手里。", Money.format(e.planetOwed(ec).rounded(.up))))
                .font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
        }
        .empireCard(tint: GameColor.coral.opacity(0.5))
    }
}

struct PlanetLedgerCard: View {
    let e: GameEngine
    let n: SpaceNation
    let ec: PlanetEcon
    var body: some View {
        let t = ec.today
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("每天的账"), symbol: "list.bullet.rectangle.fill", color: GameColor.amber, trailing: LS("国库 {0}", Money.format(ec.treasury.rounded())))
            NationLedgerRow(name: LS("星城关税"), value: t["tariff"] ?? 0, plus: true)
            NationLedgerRow(name: LS("前哨分成"), value: t["share"] ?? 0, plus: true)
            NationLedgerRow(name: LS("补给合同"), value: t["supply"] ?? 0, plus: true)
            NationLedgerRow(name: LS("太空港"), value: t["port"] ?? 0, plus: true)
            GlassDivider()
            NationLedgerRow(name: LS("轨道站维护"), value: t["station"] ?? 0, plus: false)
            NationLedgerRow(name: LS("星际补给"), value: t["supplyBudget"] ?? 0, plus: false)
            NationLedgerRow(name: LS("太空安保"), value: t["security"] ?? 0, plus: false)
            NationLedgerRow(name: LS("太空港维护"), value: t["upkeep"] ?? 0, plus: false)
            NationLedgerRow(name: LS("星际债券利息"), value: t["interest"] ?? 0, plus: false)
            Text(LS("补给合同：地球货船合法送到这颗星球的星城时，国库抽一点。分红一共给了集团 {0}。", Money.format(ec.paidOut.rounded())))
                .font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            if !ec.history.isEmpty {
                GlassDivider()
                Text(LS("最近几个月")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                NationHistoryBars(months: Array(ec.history.suffix(6)))
            }
        }
        .empireCard(tint: GameColor.amber.opacity(0.4))
    }
}

// MARK: 预算和分红

struct PlanetBudgetCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let n: SpaceNation
    let ec: PlanetEcon
    var body: some View {
        let body = n.body
        let f = e.planetFactor(ec)
        let out = (e.statesDef?.myOutput ?? 0) * f
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("预算"), symbol: "chart.pie.fill", color: GameColor.sky, trailing: LS("每天 {0}", Money.format((e.planetBudgetSpend(body, ec) * 100).rounded() / 100)))
            HStack(spacing: 6) {
                ForEach(Array(e.planetLevelNames().enumerated()), id: \.offset) { i, name in
                    MiniGlassButton(title: name, tint: i == ec.level ? GameColor.sky : nil) {
                        if let r = e.canSetPlanet(body) { game.showToast(r) } else { game.act { $0.setPlanetLevel(body, i) } }
                    }
                }
                Spacer()
            }
            Text(LS("预算分成三项：轨道站维护四成、星际补给三成半、太空安保两成半。给得多，前哨多产、关税收得多、查缉更松；给得少，省钱但这些都打折。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                NationStat(title: LS("前哨多产"), value: "+\(Int((out * 100).rounded()))%", color: GameColor.mint)
                NationStat(title: LS("关税"), value: "×" + String(format: "%.2f", 0.6 + 0.4 * f), color: GameColor.amber)
                NationStat(title: LS("查缉"), value: "×" + String(format: "%.2f", (e.statesDef?.myCustoms ?? 0.5) * e.securityCustomsMult(n)), color: GameColor.sky)
            }
            GlassDivider()
            AnyView(PlanetDividendRow(game: game, e: e, n: n, ec: ec))
        }
        .empireCard(tint: GameColor.sky.opacity(0.4))
    }
}

struct PlanetDividendRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let n: SpaceNation
    let ec: PlanetEcon
    var body: some View {
        let body = n.body
        let names = [LS("不分红"), LS("留储备"), LS("全部转回")]
        return VStack(alignment: .leading, spacing: 8) {
            Text(LS("分红")).font(.subheadline.weight(.semibold)).glassText()
            HStack(spacing: 6) {
                ForEach(Array(names.enumerated()), id: \.offset) { i, name in
                    MiniGlassButton(title: name, tint: i == ec.dividend ? GameColor.mint : nil) {
                        if let r = e.canSetPlanet(body) { game.showToast(r) } else { game.act { $0.setPlanetDividend(body, i) } }
                    }
                }
                Spacer()
            }
            Text(LS("每 30 天结一次账。留储备：国库留 {0}，多的转回集团，算太空营收。全部转回：一分不留，碰上意外就得借钱。借来的钱只能留在国库里用，不能分回集团。", Money.format(e.planetDef?.dividendReserve ?? 20)))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                MiniGlassButton(title: LS("放进国库 {0}", Money.format(e.planetMoveAmount)), enabled: e.canInjectPlanet(body) == nil, tint: GameColor.amber) {
                    if let r = e.canInjectPlanet(body) { game.showToast(r) } else { game.act { $0.injectPlanet(body) } }
                }
                MiniGlassButton(title: LS("拿回集团 {0}", Money.format(e.planetMoveAmount)), enabled: e.canWithdrawPlanet(body) == nil, tint: GameColor.mint) {
                    if let r = e.canWithdrawPlanet(body) { game.showToast(r) } else { game.act { $0.withdrawPlanet(body) } }
                }
                Spacer()
            }
        }
    }
}

// MARK: 太空港

struct PlanetPortCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let n: SpaceNation
    let ec: PlanetEcon
    var body: some View {
        let body = n.body
        let pd = e.planetDef
        let cost = e.planetPortCost(ec)
        let reason = e.canBuildPlanetPort(body)
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("太空港"), symbol: "airplane.departure", color: GameColor.purple, trailing: ec.port == 0 ? LS("还没建") : LS("{0} 级", ec.port))
            Text(LS("太空港让星城关税每级多 {0}%，每级每天还有 {1} 收入、{2} 维护费。钱从国库出，可以先发星际债券。", Int(((pd?.portTariff ?? 0) * 100).rounded()), Money.format(pd?.portIncome ?? 0), Money.format(pd?.portUpkeep ?? 0)))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                NationStat(title: LS("星城"), value: "\(e.coloniesOn(body).count)", color: .white)
                NationStat(title: LS("前哨"), value: "\(e.outpostsOn(body).count)", color: .white)
                NationStat(title: LS("投进去"), value: Money.format(ec.portInvested.rounded()), color: GameColor.amber)
            }
            if let cost {
                SpaceActionButton(title: ec.port == 0 ? LS("建太空港 {0}", Money.format(cost)) : LS("升到 {0} 级 {1}", ec.port + 1, Money.format(cost)),
                                  symbol: "hammer.fill", tint: reason == nil ? GameColor.purple : .white.opacity(0.5)) {
                    if let reason { game.showToast(reason) } else { game.act { $0.buildPlanetPort(body) } }
                }
                if let reason { Text(LD(reason)).font(.caption2).glassText(GameColor.amber) }
            } else {
                Text(LS("太空港已经是最高级了")).font(.caption).glassText(GameColor.mint)
            }
        }
        .empireCard(tint: GameColor.purple.opacity(0.4))
    }
}

// MARK: 星际债券

struct PlanetDebtCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let n: SpaceNation
    let ec: PlanetEcon
    @State private var term = 1
    var body: some View {
        let body = n.body
        let debt = e.planetDebt(ec)
        let cap = e.planetDebtCap(body, ec)
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("星际债券和评级"), symbol: "doc.text.fill", color: NationText.ratingColor(ec.rating), trailing: e.ratingName(ec.rating))
            HStack(spacing: 14) {
                NationStat(title: LS("负债"), value: Money.format(debt.rounded()), color: .white)
                NationStat(title: LS("还能借"), value: Money.format(max(0, cap - debt).rounded()), color: GameColor.mint)
                NationStat(title: LS("每天利息"), value: Money.format((e.planetInterest(ec) * 100).rounded() / 100), color: GameColor.coral)
            }
            Text(LS("评级每 30 天重评一次，看负债和收入的比例、最近是不是赤字、国库和违约记录。国库见底会自动发短期债券；借不到又欠满 30 天，或者债券到期还不上，就会违约。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            if let rate = e.planetRate(ec) {
                Text(LS("现在借钱的年利率 {0}%", String(format: "%.1f", rate * 100))).font(.caption.weight(.semibold)).glassText(GameColor.amber)
            }
            HStack(spacing: 6) {
                Text(LS("期限")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                ForEach(Array(e.planetBondTerms.enumerated()), id: \.offset) { i, d in
                    MiniGlassButton(title: LS("{0} 天", d), tint: i == term ? GameColor.amber : nil) { term = i }
                }
            }
            HStack(spacing: 6) {
                Text(LS("借")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                ForEach(e.planetBondAmounts, id: \.self) { a in
                    let r = e.canIssuePlanetBond(body, a)
                    MiniGlassButton(title: Money.format(a), enabled: r == nil, tint: GameColor.amber) {
                        let days = e.planetBondTerms[min(term, e.planetBondTerms.count - 1)]
                        if let r { game.showToast(r) } else { game.act { $0.issuePlanetBond(body, a, days: days) } }
                    }
                }
                Spacer()
            }
            ForEach(ec.bonds) { b in
                PlanetBondRow(game: game, e: e, bodyID: body, b: b)
            }
        }
        .empireCard(tint: GameColor.amber.opacity(0.4))
    }
}

struct PlanetBondRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let bodyID: String
    let b: NationBond
    var body: some View {
        let r = e.canRepayPlanet(bodyID, b.id)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(LS("{0} · 年利率 {1}%", Money.format(b.amount), String(format: "%.1f", b.rate * 100))).font(.caption.weight(.semibold)).glassText()
                Text(LS("{0} 天后到期", max(0, b.due - e.state.dayInt))).font(.caption2).glassText(.white.opacity(0.6))
            }
            Spacer()
            MiniGlassButton(title: LS("提前还"), enabled: r == nil) {
                let (body, id) = (bodyID, b.id)
                if let r { game.showToast(r) } else { game.act { $0.repayPlanetBond(body, id) } }
            }
        }
    }
}
