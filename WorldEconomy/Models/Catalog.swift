import Foundation

extension Indicator {
    static let gdp = Indicator(id: "NY.GDP.MKTP.CD", name: "GDP（现价美元）", shortName: "GDP", unit: .usd, category: .output, higherIsBetter: true, symbol: "dollarsign.circle", summary: "国内生产总值，按当年价格和市场汇率折算成美元。衡量经济体的总体规模，汇率波动会影响数值。")
    static let gdpGrowth = Indicator(id: "NY.GDP.MKTP.KD.ZG", name: "实际 GDP 增速", shortName: "增速", unit: .percent, category: .output, higherIsBetter: true, symbol: "chart.line.uptrend.xyaxis", summary: "按不变价格计算的 GDP 年增长率，剔除了通胀影响，是衡量经济景气最常用的指标。")
    static let gdpPerCapita = Indicator(id: "NY.GDP.PCAP.CD", name: "人均 GDP", shortName: "人均GDP", unit: .usdPerCapita, category: .output, higherIsBetter: true, symbol: "person.crop.circle", summary: "GDP 除以年中人口，粗略反映平均生活水平和发展阶段。")
    static let inflation = Indicator(id: "FP.CPI.TOTL.ZG", name: "通胀率（CPI）", shortName: "通胀", unit: .percent, category: .prices, higherIsBetter: nil, symbol: "cart", summary: "消费者价格指数的年变化率。多数央行的目标在 2% 左右，过高侵蚀购买力，过低或为负可能意味着需求不足。")
    static let unemployment = Indicator(id: "SL.UEM.TOTL.ZS", name: "失业率", shortName: "失业", unit: .percent, category: .labor, higherIsBetter: false, symbol: "briefcase", summary: "失业人口占劳动力的比例（国际劳工组织模型估计），反映劳动力市场的松紧。")
    static let lendingRate = Indicator(id: "FR.INR.LEND", name: "贷款利率", shortName: "贷款利率", unit: .percent, category: .money, higherIsBetter: nil, symbol: "percent", summary: "银行对优质客户的短中期贷款利率，反映货币政策松紧和融资成本。部分国家缺少数据。")
    static let realRate = Indicator(id: "FR.INR.RINR", name: "实际利率", shortName: "实际利率", unit: .percent, category: .money, higherIsBetter: nil, symbol: "banknote", summary: "贷款利率扣除 GDP 平减指数后的利率。为负意味着借贷成本低于通胀，货币环境偏宽松。")
    static let exchangeRate = Indicator(id: "PA.NUS.FCRF", name: "官方汇率（本币/美元）", shortName: "汇率", unit: .lcuPerUSD, category: .money, higherIsBetter: nil, symbol: "arrow.left.arrow.right", summary: "1 美元可兑换的本币数量（年均值）。数值上升代表本币对美元贬值。欧元区国家显示欧元汇率。")
    static let exports = Indicator(id: "NE.EXP.GNFS.ZS", name: "出口占 GDP", shortName: "出口", unit: .percent, category: .trade, higherIsBetter: nil, symbol: "shippingbox", summary: "货物和服务出口占 GDP 的比重，衡量经济对外需的依赖程度。")
    static let imports = Indicator(id: "NE.IMP.GNFS.ZS", name: "进口占 GDP", shortName: "进口", unit: .percent, category: .trade, higherIsBetter: nil, symbol: "tray.and.arrow.down", summary: "货物和服务进口占 GDP 的比重。")
    static let currentAccount = Indicator(id: "BN.CAB.XOKA.GD.ZS", name: "经常账户余额占 GDP", shortName: "经常账户", unit: .percent, category: .trade, higherIsBetter: true, symbol: "scalemass", summary: "贸易、收益和转移收支的净额占 GDP 的比重。持续大额逆差可能意味着对外融资压力。")
    static let govDebt = Indicator(id: "GC.DOD.TOTL.GD.ZS", name: "中央政府债务占 GDP", shortName: "政府债务", unit: .percent, category: .fiscal, higherIsBetter: false, symbol: "building.columns", summary: "中央政府债务总额占 GDP 的比重。口径与 IMF 的一般政府债务不同，部分国家数据缺失。")
    static let population = Indicator(id: "SP.POP.TOTL", name: "人口", shortName: "人口", unit: .people, category: .fiscal, higherIsBetter: nil, symbol: "person.3", summary: "年中总人口。")

    static let all: [Indicator] = [gdp, gdpGrowth, gdpPerCapita, inflation, unemployment, lendingRate, realRate, exchangeRate, exports, imports, currentAccount, govDebt, population]

    static func with(id: String) -> Indicator? { all.first { $0.id == id } }
}

extension Country {
    static let all: [Country] = [
        Country(id: "WLD", name: "世界", flag: "🌍", region: .global),
        Country(id: "EUU", name: "欧盟", flag: "🇪🇺", region: .global),
        Country(id: "USA", name: "美国", flag: "🇺🇸", region: .northAmerica),
        Country(id: "CAN", name: "加拿大", flag: "🇨🇦", region: .northAmerica),
        Country(id: "MEX", name: "墨西哥", flag: "🇲🇽", region: .latinAmerica),
        Country(id: "CHN", name: "中国", flag: "🇨🇳", region: .eastAsia),
        Country(id: "JPN", name: "日本", flag: "🇯🇵", region: .eastAsia),
        Country(id: "KOR", name: "韩国", flag: "🇰🇷", region: .eastAsia),
        Country(id: "IDN", name: "印度尼西亚", flag: "🇮🇩", region: .eastAsia),
        Country(id: "AUS", name: "澳大利亚", flag: "🇦🇺", region: .eastAsia),
        Country(id: "SGP", name: "新加坡", flag: "🇸🇬", region: .eastAsia),
        Country(id: "VNM", name: "越南", flag: "🇻🇳", region: .eastAsia),
        Country(id: "THA", name: "泰国", flag: "🇹🇭", region: .eastAsia),
        Country(id: "HKG", name: "中国香港", flag: "🇭🇰", region: .eastAsia),
        Country(id: "DEU", name: "德国", flag: "🇩🇪", region: .europe),
        Country(id: "GBR", name: "英国", flag: "🇬🇧", region: .europe),
        Country(id: "FRA", name: "法国", flag: "🇫🇷", region: .europe),
        Country(id: "ITA", name: "意大利", flag: "🇮🇹", region: .europe),
        Country(id: "ESP", name: "西班牙", flag: "🇪🇸", region: .europe),
        Country(id: "NLD", name: "荷兰", flag: "🇳🇱", region: .europe),
        Country(id: "CHE", name: "瑞士", flag: "🇨🇭", region: .europe),
        Country(id: "SWE", name: "瑞典", flag: "🇸🇪", region: .europe),
        Country(id: "POL", name: "波兰", flag: "🇵🇱", region: .europe),
        Country(id: "RUS", name: "俄罗斯", flag: "🇷🇺", region: .europe),
        Country(id: "TUR", name: "土耳其", flag: "🇹🇷", region: .europe),
        Country(id: "IND", name: "印度", flag: "🇮🇳", region: .southAsia),
        Country(id: "BRA", name: "巴西", flag: "🇧🇷", region: .latinAmerica),
        Country(id: "ARG", name: "阿根廷", flag: "🇦🇷", region: .latinAmerica),
        Country(id: "SAU", name: "沙特阿拉伯", flag: "🇸🇦", region: .mideastAfrica),
        Country(id: "ZAF", name: "南非", flag: "🇿🇦", region: .mideastAfrica),
        Country(id: "NGA", name: "尼日利亚", flag: "🇳🇬", region: .mideastAfrica),
        Country(id: "EGY", name: "埃及", flag: "🇪🇬", region: .mideastAfrica),
    ]

    static let world = all[0]
    static let majorIDs = ["USA", "CHN", "JPN", "DEU", "IND", "GBR", "FRA", "BRA"]
    static var majors: [Country] { majorIDs.compactMap(with(id:)) }
    static var economies: [Country] { all.filter { !$0.isAggregate } }

    static func with(id: String) -> Country? { all.first { $0.id == id } }
}
