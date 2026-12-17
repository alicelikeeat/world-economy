import SwiftUI

// MARK: - 学堂概念卡 ↔《暗流》玩法

enum DarkCurrentLinks {
    /// 概念在游戏里对应的玩法
    static let texts: [String: String] = [
        "tariff": LS("在《暗流》里，关税越高，合规运货的利润越薄，走私的诱惑越大。贸易战会让两个大国之间的关税突然上涨，自贸协定则会让一个地区的关税清零。"),
        "chokepoint": LS("苏伊士、巴拿马、马六甲、霍尔木兹和曼德海峡都在游戏的海图上。它们一旦受阻，经过的船会自动绕行，航程和运费马上变化。"),
        "sanctions": LS("游戏里会出现不公平的禁运：救命的医疗物资被一刀切挡在海关外。灯塔可以冒险运进去，换来声望和暗中帮忙的盟友。"),
        "institutions": LS("海关被行贿时，你可以选择塞钱了事，也可以拒绝。行贿可能被曝光，让各国执法机构都盯上你。"),
        "fx": LS("货币暴跌事件会让一个国家的需求骤降，运到那里的货一下子卖不上价。"),
        "comparative": LS("每个国家的收入、关税和海关松紧都不一样，选对出发地和目的地，就是在利用各国的相对优势。"),
        "multiplier": LS("全球衰退和繁荣事件会放大或缩小所有国家的需求，被动收入也跟着涨落。"),
        "interest": LS("游戏里的资金有时间价值：越早把钱投到能持续赚钱的航线上，复利越明显。"),
        "gdp": LS("每个国家的经济规模来自世界银行的 GDP 数据。经济越大的国家，警觉升高时对全球联合执法的影响越大。"),
        "percapita": LS("人均收入高的国家更爱买奢侈品和芯片，收入低的国家对日用电子产品需求更大。"),
    ]

    static func text(for id: String) -> String? { texts[id] }
}

/// 概念卡上的「在《暗流》里体验」卡片
struct DarkCurrentLinkCard: View {
    let text: String
    let inGame: Bool
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(LS("在《暗流》里体验"), systemImage: "light.beacon.max").font(.headline).foregroundStyle(GameColor.amber)
                Spacer()
                if !inGame { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) }
            }
            Text(LD(text)).font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { if !inGame { router.tab = AppRouter.gameTab } }
        .glassCard(tint: GameColor.amber, interactive: !inGame)
    }
}
