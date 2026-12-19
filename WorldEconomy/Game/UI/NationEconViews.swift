import SwiftUI

// MARK: - 1.18 国家经营的界面
// 每张卡片是单独的小 View，在 NationPane 里用 AnyView 包起来，界面结构不会太深。

enum NationTab: String, CaseIterable, Identifiable {
    case overview, budget, industry, debt, diplomacy, security
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return LS("总览")
        case .budget: return LS("预算")
        case .industry: return LS("产业")
        case .debt: return LS("国债")
        case .diplomacy: return LS("外交")
        case .security: return LS("安保")
        }
    }
    var symbol: String {
        switch self {
        case .overview: return "flag.fill"
        case .budget: return "chart.pie.fill"
        case .industry: return "building.2.fill"
        case .debt: return "doc.text.fill"
        case .diplomacy: return "globe.europe.africa.fill"
        case .security: return "shield.lefthalf.filled"
        }
    }
}

enum NationText {
    static func style(_ s: String) -> String {
        switch s {
        case "expand": return LS("扩张型")
        case "gamble": return LS("投机型")
        default: return LS("稳健型")
        }
    }
    static func currency(_ c: String) -> String {
        switch c {
        case "peg": return LS("钉住美元")
        case "float": return LS("自由浮动")
        default: return LS("直接用美元")
        }
    }
    static func ratingColor(_ r: Int) -> Color { r >= 7 ? GameColor.mint : r >= 4 ? GameColor.amber : GameColor.coral }
}

struct NationTabBar: View {
    @Binding var tab: NationTab
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(NationTab.allCases) { t in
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

// MARK: 总览：每天的账

struct NationLedgerCard: View {
    let e: GameEngine
    var body: some View {
        let t = e.myEcon?.today ?? [:]
        let ec = e.myEcon
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("每天的账"), symbol: "list.bullet.rectangle.fill", color: GameColor.amber,
                       trailing: ec.map { LS("评级 {0}", e.ratingName($0.rating)) })
            NationLedgerRow(name: LS("关税和过路费"), value: t["tariff"] ?? 0, plus: true)
            NationLedgerRow(name: LS("居民的税"), value: t["residents"] ?? 0, plus: true)
            NationLedgerRow(name: LS("公司注册费"), value: t["firms"] ?? 0, plus: true)
            NationLedgerRow(name: LS("产业园"), value: t["parks"] ?? 0, plus: true)
            if (t["seign"] ?? 0) > 0 { NationLedgerRow(name: LS("铸币收入"), value: t["seign"] ?? 0, plus: true) }
            GlassDivider()
            NationLedgerRow(name: LS("预算"), value: t["budget"] ?? 0, plus: false)
            NationLedgerRow(name: LS("安保合同"), value: t["security"] ?? 0, plus: false)
            NationLedgerRow(name: LS("产业园维护"), value: t["parks_up"] ?? 0, plus: false)
            NationLedgerRow(name: LS("国债利息"), value: t["interest"] ?? 0, plus: false)
            if let h = ec?.history, !h.isEmpty {
                GlassDivider()
                Text(LS("最近几个月")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                NationHistoryBars(months: Array(h.suffix(6)))
            }
        }
        .empireCard(tint: GameColor.amber.opacity(0.4))
    }
}

struct NationLedgerRow: View {
    let name: String
    let value: Double
    let plus: Bool
    var body: some View {
        HStack {
            Text(name).font(.caption).glassText(.white.opacity(0.8))
            Spacer()
            Text((plus ? "+" : "-") + Money.format((value * 100).rounded() / 100)).font(.caption.weight(.semibold)).monospacedDigit()
                .glassText(plus ? GameColor.mint : GameColor.coral)
        }
    }
}

/// 每个月的收入（绿）和支出（红），简单的条
struct NationHistoryBars: View {
    let months: [NationMonth]
    var body: some View {
        let top = max(1, months.map { max($0.income, $0.spend + $0.interest) }.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(months, id: \.day) { m in
                VStack(spacing: 3) {
                    HStack(alignment: .bottom, spacing: 2) {
                        Capsule().fill(GameColor.mint.opacity(0.8)).frame(width: 7, height: max(2, 50 * m.income / top))
                        Capsule().fill(GameColor.coral.opacity(0.8)).frame(width: 7, height: max(2, 50 * (m.spend + m.interest) / top))
                    }
                    Text(LS("第{0}天", m.day)).font(.system(size: 8)).glassText(.white.opacity(0.5))
                }
            }
        }
        .frame(height: 66, alignment: .bottom)
    }
}

// MARK: 违约和重组

struct NationDistressCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    var body: some View {
        let ds = e.myEcon?.distress
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("重组期"), symbol: "exclamationmark.triangle.fill", color: GameColor.coral, trailing: LS("还剩 {0} 天", e.distressDaysLeft))
            Text(LS("国家违约了，欠着 {0}。重组期结束时国库够还就恢复，不够就破产清算：资产公开拍卖，没有任何伤亡。", Money.format((ds?.owed ?? 0).rounded())))
                .font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            if ds?.path == "austerity" { Text(LS("正在紧缩：预算砍了一半")).font(.caption2.weight(.semibold)).glassText(GameColor.amber) }
            if ds?.path == "sell" { Text(LS("已经卖掉一块产业园")).font(.caption2.weight(.semibold)).glassText(GameColor.amber) }
        }
        .empireCard(tint: GameColor.coral.opacity(0.6))
    }
}

// MARK: 预算

struct NationBudgetCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    var body: some View {
        let ec = e.myEcon
        let lv = ec?.level ?? 1
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("预算"), symbol: "chart.pie.fill", color: GameColor.sky, trailing: LS("每天 {0}", Money.format((e.budgetSpend * 100).rounded() / 100)))
            Text(LS("先定花多少钱，再定钱花在哪。每一项投得够，效果就是正的；太少会拖后腿。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(Array((e.econDef?.levels ?? []).enumerated()), id: \.offset) { i, l in
                    MiniGlassButton(title: LD(l.name), tint: i == lv ? GameColor.sky : nil) {
                        if let r = e.canSetBudget() { game.showToast(r) } else { game.act { $0.setBudgetLevel(i) } }
                    }
                }
                Spacer()
                MiniGlassButton(title: LS("平均分")) {
                    if let r = e.canSetBudget() { game.showToast(r) } else { game.act { $0.resetBudget() } }
                }
            }
            ForEach(e.econDef?.budget ?? []) { b in
                NationBudgetRow(game: game, e: e, b: b)
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.4))
    }
}

struct NationBudgetRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let b: NationBudgetDef
    var body: some View {
        let share = e.myEcon?.shares[b.id] ?? 0
        let eff = e.budgetEffect(b.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: b.symbol).font(.caption.weight(.bold)).glassText(GameColor.sky).frame(width: 20)
                Text(LD(b.name)).font(.footnote.weight(.semibold)).glassText()
                Spacer()
                MiniGlassButton(title: "−", enabled: share > 0.001) {
                    if let r = e.canSetBudget() { game.showToast(r) } else { game.act { $0.nudgeBudget(b.id, by: -0.04) } }
                }
                Text("\(Int((share * 100).rounded()))%").font(.footnote.weight(.bold)).monospacedDigit().glassText(GameColor.sky).frame(width: 40)
                MiniGlassButton(title: "+", enabled: share < 0.6) {
                    if let r = e.canSetBudget() { game.showToast(r) } else { game.act { $0.nudgeBudget(b.id, by: 0.04) } }
                }
            }
            HStack(spacing: 6) {
                GlassMeter(value: min(1, e.budgetAdequacy(b.id) / 1.5), color: eff >= 0 ? GameColor.mint : GameColor.coral, height: 5)
                Text(eff >= 0 ? LS("够") : LS("不够")).font(.caption2.weight(.semibold)).glassText(eff >= 0 ? GameColor.mint : GameColor.coral).frame(width: 34)
            }
            Text(LD(b.desc)).font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: 产业园

struct NationParksCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    var body: some View {
        let ec = e.myEcon
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("产业园"), symbol: "building.2.fill", color: GameColor.mint,
                       trailing: LS("研发 {0}", Int(ec?.research ?? 0)))
            Text(LS("每种产业园建一块，最多升到 3 级。收入进国库，每天要付一点维护费；破产清算时按投进去的钱估价拍卖。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            ForEach(e.econDef?.parks ?? []) { p in
                NationParkRow(game: game, e: e, p: p)
            }
        }
        .empireCard(tint: GameColor.mint.opacity(0.4))
    }
}

struct NationParkRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let p: NationParkDef
    var body: some View {
        let mine = e.myEcon?.parks.first { $0.kind == p.id }
        let lv = mine?.level ?? 0
        let r = e.canBuildPark(p.id)
        let locked = e.parkLocked(p.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: p.symbol).font(.subheadline.weight(.bold)).glassText(lv > 0 ? GameColor.mint : .white.opacity(0.6)).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(lv > 0 ? LS("{0} · {1} 级", LD(p.name), lv) : LD(p.name)).font(.footnote.weight(.semibold)).glassText()
                    Text(LS("每级每天 +{0}，维护 {1}", Money.format(p.income), Money.format(p.upkeep))).font(.caption2).glassText(.white.opacity(0.65))
                }
                Spacer()
                if lv < p.maxLevel {
                    MiniGlassButton(title: lv == 0 ? LS("建 {0}", Money.format(e.parkCost(p.id, level: lv + 1))) : LS("升级 {0}", Money.format(e.parkCost(p.id, level: lv + 1))), enabled: r == nil, tint: GameColor.mint) {
                        if let r { game.showToast(r) } else { game.act { $0.buildPark(p.id) } }
                    }
                }
            }
            Text(LD(p.desc)).font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            if let locked { Text(LD(locked)).font(.caption2.weight(.semibold)).glassText(GameColor.amber) }
        }
    }
}

// MARK: 居民和公司

struct NationPeopleCard: View {
    let e: GameEngine
    var body: some View {
        let ec = e.myEcon
        let n = e.myNation
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("居民和公司"), symbol: "person.3.fill", color: GameColor.sky)
            HStack(spacing: 14) {
                NationStat(title: LS("居民"), value: LS("{0} 千人", Int(ec?.population ?? 0)), color: .white)
                NationStat(title: LS("注册公司"), value: LS("{0} 家", ec?.firms ?? 0), color: .white)
                NationStat(title: LS("通胀"), value: String(format: "%.1f%%", ec?.inflation ?? 0), color: (ec?.inflation ?? 0) > 4 ? GameColor.coral : .white)
            }
            Text(LS("民心高、公共服务够、税低，人就搬来；物价涨、重组期，人就走。外国公司要「离岸注册」法律才会来，金融区能多容纳一些。"))
                .font(.caption2).glassText(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            if n?.laws.contains("offshore") != true {
                Text(LS("还没颁布「离岸注册」，不会有外国公司来注册")).font(.caption2.weight(.semibold)).glassText(GameColor.amber)
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.3))
    }
}

struct NationStat: View {
    let title: String
    let value: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption2).glassText(.white.opacity(0.6))
            Text(value).font(.footnote.weight(.bold)).monospacedDigit().glassText(color)
        }
    }
}

// MARK: 国债

struct NationDebtCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    @State private var term = 1
    var body: some View {
        let ec = e.myEcon
        let rating = ec?.rating ?? 0
        let rate = e.bondRate(rating)
        return VStack(alignment: .leading, spacing: 10) {
            PaneHeader(title: LS("国债和评级"), symbol: "doc.text.fill", color: NationText.ratingColor(rating), trailing: e.ratingName(rating))
            HStack(spacing: 14) {
                NationStat(title: LS("负债"), value: Money.format(e.nationDebt.rounded()), color: .white)
                NationStat(title: LS("还能借"), value: Money.format(max(0, e.debtCap - e.nationDebt).rounded()), color: GameColor.mint)
                NationStat(title: LS("每天利息"), value: Money.format((e.nationInterest * 100).rounded() / 100), color: GameColor.coral)
            }
            Text(LS("评级每 30 天重评一次，看负债和收入的比例、最近是不是赤字、民心、制裁、通胀和违约记录。评级越高，借钱越便宜。到期还不上，评级还行会借新还旧，太低就违约。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            if let rate {
                Text(LS("现在借钱的年利率 {0}%", String(format: "%.1f", rate * 100))).font(.caption.weight(.semibold)).glassText(GameColor.amber)
            }
            HStack(spacing: 6) {
                Text(LS("期限")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                ForEach(Array(e.bondTerms.enumerated()), id: \.offset) { i, d in
                    MiniGlassButton(title: LS("{0} 天", d), tint: i == term ? GameColor.amber : nil) { term = i }
                }
            }
            HStack(spacing: 6) {
                Text(LS("借")).font(.caption2.weight(.semibold)).glassText(.white.opacity(0.6))
                ForEach(e.bondAmounts, id: \.self) { a in
                    let r = e.canIssueBond(a)
                    MiniGlassButton(title: Money.format(a), enabled: r == nil, tint: GameColor.amber) {
                        let days = e.bondTerms[min(term, e.bondTerms.count - 1)]
                        if let r { game.showToast(r) } else { game.act { $0.issueBond(a, days: days) } }
                    }
                }
                Spacer()
            }
            ForEach(ec?.bonds ?? []) { b in
                NationBondRow(game: game, e: e, b: b)
            }
        }
        .empireCard(tint: GameColor.amber.opacity(0.4))
    }
}

struct NationBondRow: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    let b: NationBond
    var body: some View {
        let r = e.canRepay(b.id)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(LS("{0} · 年利率 {1}%", Money.format(b.amount), String(format: "%.1f", b.rate * 100))).font(.caption.weight(.semibold)).glassText()
                Text(LS("{0} 天后到期", max(0, b.due - e.state.dayInt))).font(.caption2).glassText(.white.opacity(0.6))
            }
            Spacer()
            MiniGlassButton(title: LS("提前还"), enabled: r == nil) {
                if let r { game.showToast(r) } else { game.act { $0.repayBond(b.id) } }
            }
        }
    }
}

// MARK: 货币

struct NationCurrencyCard: View {
    @ObservedObject var game: GameController
    let e: GameEngine
    var body: some View {
        let ec = e.myEcon
        let cur = ec?.currency ?? "usd"
        return VStack(alignment: .leading, spacing: 8) {
            PaneHeader(title: LS("货币"), symbol: "dollarsign.circle.fill", color: GameColor.purple, trailing: NationText.currency(cur))
            HStack(spacing: 6) {
                ForEach(["usd", "peg", "float"], id: \.self) { c in
                    let r = e.canSetCurrency(c)
                    MiniGlassButton(title: NationText.currency(c), enabled: r == nil, tint: c == cur ? GameColor.purple : nil) {
                        if let r { game.showToast(r) } else { game.act { $0.setCurrency(c) } }
                    }
                }
            }
            Text(LS("直接用美元最稳，没有铸币收入。钉住美元有一点铸币收入，要存外汇储备，储备见底就钉不住。自由浮动铸币收入多，但汇率会跳，收入跟着变。"))
                .font(.caption2).glassText(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                NationStat(title: LS("外汇储备"), value: Money.format((ec?.reserves ?? 0).rounded()), color: .white)
                NationStat(title: LS("汇率"), value: String(format: "%.2f", ec?.fx ?? 1), color: .white)
                NationStat(title: LS("通胀"), value: String(format: "%.1f%%", ec?.inflation ?? 0), color: (ec?.inflation ?? 0) > 4 ? GameColor.coral : .white)
            }
            let p = e.canPrintMoney()
            HStack {
                MiniGlassButton(title: LS("印钞 {0}", Money.format(e.printAmount)), enabled: p == nil, tint: GameColor.coral) {
                    if let p { game.showToast(p) } else { game.act { $0.printMoney() } }
                }
                Spacer()
                Text(LS("通胀会伤民心，也拉低评级")).font(.caption2).glassText(.white.opacity(0.6))
            }
        }
        .empireCard(tint: GameColor.purple.opacity(0.35))
    }
}

// MARK: 没有国家的时候：清算后的冷却和拍来的资产

struct NationAfterCard: View {
    let e: GameEngine
    var body: some View {
        let w = e.nationWorld
        return VStack(alignment: .leading, spacing: 6) {
            PaneHeader(title: LS("清算以后"), symbol: "arrow.triangle.2.circlepath", color: GameColor.sky)
            if let cd = w.cooldownUntil, cd > e.state.dayInt {
                Text(LS("{0} 天后可以再建一个国家。违约过 {1} 次，新国家第一次借钱利率会高一些。", cd - e.state.dayInt, w.defaultRecord ?? 0))
                    .font(.caption).glassText(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(w.holdings ?? []) { h in
                HStack {
                    Image(systemName: "hammer.fill").font(.caption).glassText(GameColor.amber)
                    Text(LD(h.name)).font(.caption.weight(.semibold)).glassText()
                    Spacer()
                    Text(LS("每天 +{0}", Money.format(h.income))).font(.caption2.weight(.semibold)).glassText(GameColor.mint)
                }
            }
        }
        .empireCard(tint: GameColor.sky.opacity(0.3))
    }
}
