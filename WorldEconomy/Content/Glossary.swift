import Foundation

struct Concept: Identifiable, Hashable {
    let id: String
    let term: String
    let emoji: String
    let oneLiner: String
    let analogy: String
    let deeper: String
    let indicator: String?   // 对应的指标代码，可跳到真实数据
    let country: String
    let schools: [String]    // 相关学派
}

extension Concept {
    static let all: [Concept] = [
        Concept(id: "gdp", term: "GDP（国内生产总值）", emoji: "🥧",
                oneLiner: "一个国家一年里新生产的所有商品和服务的总价值。",
                analogy: "把一个国家想成一家大面包店，GDP 就是它一年烤出的所有面包、蛋糕再加上送货服务的总价钱。转卖二手面包不算，只算新烤的。",
                deeper: "可按支出法 GDP = C + I + G + (X − M) 计算，也可按生产法或收入法计算。名义 GDP 用当年价格，实际 GDP 剔除价格变化；跨国比较时还要注意汇率和购买力平价（PPP）的差异。GDP 不衡量分配、闲暇、环境和家务劳动。",
                indicator: Indicator.gdp.id, country: "WLD", schools: ["keynesian", "doughnut"]),
        Concept(id: "real", term: "名义与实际", emoji: "🔍",
                oneLiner: "名义值含有物价变化，实际值把物价变化去掉了。",
                analogy: "工资涨了 5%，物价也涨了 5%，你能买到的东西其实一点没变。涨了的是“名义工资”，没变的是“实际工资”。",
                deeper: "实际值 = 名义值 ÷ 价格指数。GDP 增速通常指实际增速（不变价）；利率也分名义和实际，实际利率 ≈ 名义利率 − 通胀率（费雪方程）。",
                indicator: Indicator.gdpGrowth.id, country: "USA", schools: ["monetarist"]),
        Concept(id: "percapita", term: "人均 GDP 与购买力平价", emoji: "🍔",
                oneLiner: "GDP 除以人口，粗略看平均每个人有多富。",
                analogy: "两家人收入一样，一家 2 口人、一家 8 口人，日子显然不一样。另外同样 1 美元，在不同国家买到的汉堡也不一样多，这就是“巨无霸指数”想说明的问题。",
                deeper: "按市场汇率换算的人均 GDP 会低估物价较低国家的生活水平，因此国际比较常用购买力平价（PPP）。人均 GDP 是平均数，不反映收入分配，中位数和基尼系数可以作为补充。",
                indicator: Indicator.gdpPerCapita.id, country: "CHN", schools: ["institutional", "development"]),
        Concept(id: "inflation", term: "通货膨胀", emoji: "🎈",
                oneLiner: "物价普遍、持续地上涨，钱变得不值钱。",
                analogy: "十年前 10 块钱能买一大碗牛肉面，现在只够买半碗。不是面变贵了这么简单，而是几乎所有东西都在变贵，这就是通胀。",
                deeper: "常用 CPI 衡量。成因可分为需求拉动、成本推动（如能源冲击）和预期自我实现，不同学派各有侧重。温和通胀（约 2%）被多数央行视为目标，恶性通胀（每月 50% 以上）会摧毁货币体系。",
                indicator: Indicator.inflation.id, country: "USA", schools: ["monetarist", "newkeynesian", "mmt"]),
        Concept(id: "deflation", term: "通货紧缩", emoji: "🧊",
                oneLiner: "物价普遍下跌。听起来是好事，其实常常是经济病了的信号。",
                analogy: "如果你知道下个月手机会更便宜，那就先不买。大家都这么想，商家卖不动就裁员，人们收入减少就更不敢花钱。",
                deeper: "通缩会加重实际债务负担（费雪的债务—通缩理论），并让名义利率触及零下限、货币政策失灵。日本自 1990 年代后期长期面临通缩。",
                indicator: Indicator.inflation.id, country: "JPN", schools: ["keynesian", "newkeynesian"]),
        Concept(id: "unemployment", term: "失业率", emoji: "💼",
                oneLiner: "想工作、在找工作却没有工作的人，占全部劳动力的比例。",
                analogy: "退休的爷爷和在读的学生不算失业，因为他们没在找工作。只有“想上班却上不了”的人才算。",
                deeper: "失业可分为摩擦性、结构性和周期性失业。“自然失业率”指没有周期性失业时的水平。官方失业率不包括放弃找工作的“丧志工人”，也不反映不充分就业。",
                indicator: Indicator.unemployment.id, country: "ESP", schools: ["keynesian", "monetarist"]),
        Concept(id: "interest", term: "利率", emoji: "⏳",
                oneLiner: "借钱的价格，也是“时间的价格”。",
                analogy: "现在的 100 块比一年后的 100 块更值钱，因为你可以现在就用它。借你钱的人放弃了这段时间的使用权，利息就是给他的补偿。",
                deeper: "央行通过政策利率影响整个利率体系。利率高，借贷和投资减少，经济降温；利率低，刺激需求，但可能催生资产泡沫。实际利率为负时，存钱会“越存越少”。",
                indicator: Indicator.lendingRate.id, country: "BRA", schools: ["austrian", "newkeynesian"]),
        Concept(id: "fx", term: "汇率", emoji: "💱",
                oneLiner: "一种货币能换多少另一种货币。",
                analogy: "本币贬值时，出国旅游和买进口货变贵了，但外国人买你们的东西变便宜了，出口商会很高兴。",
                deeper: "汇率受利差、通胀差、国际收支、资本流动和风险偏好影响。“不可能三角”指出，固定汇率、资本自由流动和独立货币政策三者不能同时实现。",
                indicator: Indicator.exchangeRate.id, country: "JPN", schools: ["monetarist", "classical"]),
        Concept(id: "ca", term: "经常账户", emoji: "🧾",
                oneLiner: "一个国家和外国做买卖、赚利息、收汇款的总账。",
                analogy: "就像一个家庭的年度账本：赚的比花的多就是顺差，可以借钱给别人；花的比赚的多就是逆差，得向别人借。",
                deeper: "经常账户余额 = 国民储蓄 − 国内投资。长期大额逆差需要资本流入来弥补，突然中断时可能引发货币危机；持续大额顺差则可能引发贸易摩擦（“全球失衡”）。",
                indicator: Indicator.currentAccount.id, country: "DEU", schools: ["classical", "industrialpolicy"]),
        Concept(id: "debt", term: "政府债务", emoji: "🏛️",
                oneLiner: "政府欠下的钱，常用“占 GDP 的百分比”来衡量。",
                analogy: "月薪 1 万的人欠 5 万元，和月薪 1000 的人欠 5 万元，压力完全不同。所以看债务要和“收入”（GDP）一起看。",
                deeper: "债务可持续性取决于利率与增长率之差（r − g）以及基本财政余额。借本币还是外币差别很大，这也是 MMT 与主流学派争论的焦点之一。",
                indicator: Indicator.govDebt.id, country: "JPN", schools: ["mmt", "keynesian", "austrian"]),
        Concept(id: "phillips", term: "菲利普斯曲线", emoji: "📉",
                oneLiner: "失业率低的时候通胀往往高，两者似乎此消彼长。",
                analogy: "大家都有工作、老板抢着招人时，工资就会上涨，商品跟着变贵。",
                deeper: "1958 年菲利普斯用英国数据发现工资增速与失业率负相关。弗里德曼和费尔普斯指出这种关系在长期会因预期调整而消失；近年来曲线明显变平，但 2021–2022 年又出现陡峭化的迹象。",
                indicator: Indicator.unemployment.id, country: "USA", schools: ["keynesian", "monetarist", "newkeynesian"]),
        Concept(id: "stagflation", term: "滞胀", emoji: "🐢",
                oneLiner: "经济停滞和高通胀同时出现，最让央行头疼。",
                analogy: "病人又发烧又虚弱：退烧药（加息）会让他更虚弱，补药（刺激）又会让他烧得更厉害。",
                deeper: "1970 年代的石油危机导致典型滞胀，动摇了凯恩斯主义共识，推动了货币主义和理性预期革命。供给冲击是主要成因。",
                indicator: Indicator.inflation.id, country: "GBR", schools: ["monetarist", "ratex"]),
        Concept(id: "multiplier", term: "乘数效应", emoji: "🔁",
                oneLiner: "政府多花 1 块钱，经济里最终增加的支出可能不止 1 块。",
                analogy: "政府请工人修路，工人拿工资去餐馆吃饭，餐馆老板再去买菜……一笔钱转了好几手。",
                deeper: "简单乘数 = 1 ÷ (1 − 边际消费倾向)。实际乘数取决于经济是否有闲置产能、利率是否在零下限、是否存在挤出效应，以及开放程度。实证估计大约在 0.5 到 2 之间。",
                indicator: Indicator.gdpGrowth.id, country: "USA", schools: ["keynesian", "mmt"]),
        Concept(id: "liquiditytrap", term: "流动性陷阱", emoji: "🕳️",
                oneLiner: "利率已经降到零，人们还是不愿借钱和消费。",
                analogy: "牛被牵到河边，可它就是不喝水。",
                deeper: "凯恩斯提出、克鲁格曼复兴的概念。在零利率下限，常规货币政策失效，需要量化宽松、前瞻指引或财政政策。日本 1990 年代以后和 2008 年后的欧美都被认为陷入过类似处境。",
                indicator: Indicator.realRate.id, country: "JPN", schools: ["keynesian", "newkeynesian"]),
        Concept(id: "comparative", term: "比较优势", emoji: "🤝",
                oneLiner: "专心做自己“相对最擅长”的事，再去交换，双方都会受益。",
                analogy: "律师打字比秘书还快，但律师一小时能赚的钱更多，所以还是让秘书打字、自己专心办案更划算。",
                deeper: "李嘉图用英国呢绒和葡萄牙葡萄酒的例子说明，即使一国在所有产品上都有绝对优势，分工与贸易仍能提高双方福利。赫克歇尔—俄林模型把比较优势归因于要素禀赋。",
                indicator: Indicator.exports.id, country: "VNM", schools: ["classical", "newstructural"]),
        Concept(id: "taylor", term: "泰勒规则", emoji: "🎛️",
                oneLiner: "一个给央行的“利率公式”：通胀高了、经济热了就加息。",
                analogy: "像空调的恒温器：屋里太热就自动加大冷气，太冷就调小。",
                deeper: "约翰·泰勒 1993 年提出：政策利率 = 中性实际利率 + 通胀 + 0.5 ×（通胀 − 目标） + 0.5 × 产出缺口。它是观察央行政策松紧的常用参照，可以在“央行行长”小游戏里亲手试试。",
                indicator: Indicator.lendingRate.id, country: "USA", schools: ["newkeynesian", "monetarist"]),
        Concept(id: "middleincome", term: "中等收入陷阱", emoji: "🪜",
                oneLiner: "一些国家富到中等水平后，增长长期停滞，迟迟迈不进高收入行列。",
                analogy: "爬楼爬到一半，靠体力（廉价劳动力）已经不够了，还得换一种爬法（技术和创新）。",
                deeper: "世界银行 2007 年提出这一说法。拉美多国曾长期徘徊于中等收入水平，而韩国等经济体成功跨越。学界对它是否是一种普遍规律仍有争论，制度质量、教育和创新能力被认为是关键。",
                indicator: Indicator.gdpPerCapita.id, country: "ARG", schools: ["institutional", "newstructural"]),
        Concept(id: "misery", term: "痛苦指数", emoji: "😣",
                oneLiner: "通胀率加失业率，粗略衡量普通人的经济压力。",
                analogy: "东西越来越贵，工作又难找，两样加在一起，日子就难过了。",
                deeper: "由经济学家奥肯在 1970 年代提出。它简单直观，但把通胀和失业按 1:1 相加缺乏严格依据，行为研究发现人们对失业的痛感可能更强。",
                indicator: Indicator.inflation.id, country: "TUR", schools: ["keynesian", "behavioral"]),
    ]

    static func with(id: String) -> Concept? { all.first { $0.id == id } }

    /// 某个指标对应的概念
    static func forIndicator(_ id: String) -> [Concept] { all.filter { $0.indicator == id } }
}
