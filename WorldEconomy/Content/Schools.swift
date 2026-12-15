import Foundation

enum SchoolEra: String, CaseIterable, Identifiable {
    case classic = "经典学派"
    case modern = "当代主流"
    case frontier = "前沿思潮"
    var id: String { rawValue }
}

struct School: Identifiable, Hashable {
    let id: String
    let name: String
    let emoji: String
    let era: SchoolEra
    let since: Int
    let people: String
    let oneLiner: String
    /// 通俗版：普通人能看懂
    let plain: String
    /// 学术版：给学者和学生
    let academic: String
    let keyIdeas: [String]
    let quote: String?
    /// 这个学派看哪些数据最有感觉
    let watch: [String]   // 指标代码
    let watchCountry: String
    let critique: String

    static func == (l: School, r: School) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

extension School {
    static let all: [School] = [
        School(id: "classical", name: "古典经济学", emoji: "🏛️", era: .classic, since: 1776,
               people: "亚当·斯密、大卫·李嘉图、约翰·穆勒",
               oneLiner: "让市场自己运转，分工和贸易会让大家都变富。",
               plain: "面包师烤面包不是出于善心，而是为了赚钱，可结果是大家都有面包吃。斯密把这种“各为自己、却成全了社会”的力量叫作“看不见的手”。李嘉图又发现，哪怕一个国家什么都比别人强，专心做自己“相对最擅长”的事再去交换，双方都会更富。",
               academic: "以劳动价值论和自然价格为基础，强调竞争市场的自我调节、资本积累与分工带来的生产率提升。李嘉图的比较优势理论奠定了国际贸易理论基础；萨伊定律（供给创造自身需求）使古典派一般不承认普遍性的需求不足。货币被视为中性的“面纱”，经济长期趋向充分就业。",
               keyIdeas: ["看不见的手", "劳动分工", "比较优势与自由贸易", "萨伊定律", "小政府：国防、司法、公共工程"],
               quote: "我们每天有食物吃，并非出于屠夫、酿酒师和面包师的恩惠，而是出于他们对自身利益的关切。——亚当·斯密《国富论》",
               watch: [Indicator.exports.id, Indicator.gdpPerCapita.id], watchCountry: "GBR",
               critique: "大萧条中市场长期没能自动恢复充分就业，让“市场总会自我调节”的信念受到重创。"),

        School(id: "marxian", name: "马克思主义政治经济学", emoji: "⚒️", era: .classic, since: 1867,
               people: "卡尔·马克思、恩格斯，后继者如卢森堡、曼德尔",
               oneLiner: "资本追逐利润的动力推动增长，也周期性地制造危机和不平等。",
               plain: "工人一天创造的价值比拿到的工资多，多出来的部分（剩余价值）成了资本家的利润。为了竞争，资本家拼命扩大生产、用机器替代人，结果东西越造越多，买得起的人却跟不上，于是隔一段时间就会出现危机。",
               academic: "以劳动价值论和剩余价值理论为核心，分析资本积累、有机构成提高与利润率趋向下降的规律，以及生产过剩型危机。强调生产关系与阶级结构对分配的决定作用。当代马克思主义经济学在金融化、垄断资本和全球价值链分析中仍有影响。",
               keyIdeas: ["剩余价值", "资本积累", "利润率下降趋势", "周期性危机", "阶级与分配"],
               quote: nil,
               watch: [Indicator.unemployment.id, Indicator.gdpGrowth.id], watchCountry: "DEU",
               critique: "劳动价值论难以解释价格形成，计划经济实践中的激励与信息问题也暴露了替代方案的困难。"),

        School(id: "neoclassical", name: "新古典经济学", emoji: "⚖️", era: .classic, since: 1871,
               people: "马歇尔、瓦尔拉斯、杰文斯、门格尔",
               oneLiner: "价格由供给和需求在“边际”上决定，市场会走向均衡。",
               plain: "第一口冰淇淋最香，第五口就没那么想吃了，这就是“边际效用递减”。东西值多少钱，不看它花了多少力气，而看人们对“再多一个”愿意付多少。供给曲线和需求曲线相交的地方，就是市场价格。",
               academic: "边际革命以主观效用和边际分析取代劳动价值论，马歇尔的局部均衡与瓦尔拉斯的一般均衡成为微观经济学的基础框架。理性经济人、最优化与均衡是核心方法论，至今仍是大学经济学教科书的主体。",
               keyIdeas: ["边际效用", "供求均衡", "理性经济人", "一般均衡", "帕累托效率"],
               quote: nil,
               watch: [Indicator.gdpPerCapita.id], watchCountry: "USA",
               critique: "对完全理性、完全信息的假设过强，难以解释泡沫、恐慌和长期失业。"),

        School(id: "keynesian", name: "凯恩斯主义", emoji: "🎩", era: .classic, since: 1936,
               people: "约翰·梅纳德·凯恩斯，后有萨缪尔森、托宾、克鲁格曼",
               oneLiner: "经济不景气时，大家都不花钱，政府就该站出来花钱。",
               plain: "你的支出就是别人的收入。经济不好时，人人捂紧钱包，结果所有人的收入都在减少，越省越穷。这时候政府出手修路、发补贴，花出去的钱会一轮轮传下去，带动的需求比花的钱更多（乘数效应）。",
               academic: "《就业、利息和货币通论》提出有效需求原理：总需求不足可使经济长期停留在非充分就业均衡。强调边际消费倾向、流动性偏好与投资的“动物精神”，主张逆周期财政与货币政策。战后的新古典综合（IS-LM、菲利普斯曲线）曾长期主导宏观政策。",
               keyIdeas: ["有效需求", "乘数效应", "节俭悖论", "流动性陷阱", "逆周期财政政策"],
               quote: "长期来看，我们都死了。——凯恩斯《货币改革论》",
               watch: [Indicator.gdpGrowth.id, Indicator.unemployment.id], watchCountry: "USA",
               critique: "1970 年代的滞胀（高通胀与高失业并存）让简单的需求管理失灵，也引发对政府债务的担忧。"),

        School(id: "austrian", name: "奥地利学派", emoji: "🏔️", era: .classic, since: 1871,
               people: "门格尔、米塞斯、哈耶克、熊彼特（相关）",
               oneLiner: "价格是信息，央行乱放水会制造虚假繁荣和必然的萧条。",
               plain: "没有人比市场里千千万万的人更懂自己的需要，价格就是把这些分散信息汇总起来的信号。央行把利率压得太低，就像给经济打兴奋剂：企业误以为有钱可赚，到处上项目，药效一过就是一地鸡毛。",
               academic: "强调主观价值、知识的分散性（哈耶克《知识在社会中的运用》）与市场作为发现过程。米塞斯—哈耶克商业周期理论认为，信贷扩张使市场利率低于自然利率，导致资本结构的错配与随后的调整。方法论上偏重先验推理，反对计量建模。",
               keyIdeas: ["价格信号与知识问题", "自发秩序", "信贷驱动的商业周期", "反对中央计划", "健全货币"],
               quote: nil,
               watch: [Indicator.realRate.id, Indicator.inflation.id], watchCountry: "USA",
               critique: "理论难以检验，萧条时主张“让它出清”在政治与社会上代价巨大。"),

        School(id: "monetarist", name: "货币主义", emoji: "💵", era: .classic, since: 1956,
               people: "米尔顿·弗里德曼、安娜·施瓦茨",
               oneLiner: "通胀说到底是钱印多了，央行该按规则稳稳地供应货币。",
               plain: "如果大家手里的钱突然翻倍，东西却没变多，价格迟早也会翻倍。弗里德曼认为，与其让官员随意调节，不如让货币每年按固定速度增长。他还提出“自然失业率”：想靠印钱长期压低失业，只会换来越来越高的通胀。",
               academic: "复兴货币数量论（MV=PY），强调货币供应对名义收入的主导作用。弗里德曼与费尔普斯提出的自然失业率和附加预期的菲利普斯曲线，预见了滞胀，推动了 1979 年后的沃尔克紧缩。主张规则优于相机抉择（k% 规则）。",
               keyIdeas: ["货币数量论", "自然失业率", "附加预期的菲利普斯曲线", "规则优于相机抉择", "浮动汇率"],
               quote: "通货膨胀无论何时何地都是一种货币现象。——米尔顿·弗里德曼",
               watch: [Indicator.inflation.id, Indicator.lendingRate.id], watchCountry: "TUR",
               critique: "1980 年代后货币流通速度变得不稳定，各国央行纷纷放弃直接盯住货币供应量。"),

        School(id: "ratex", name: "理性预期与新古典宏观", emoji: "🔮", era: .modern, since: 1972,
               people: "罗伯特·卢卡斯、托马斯·萨金特、普雷斯科特",
               oneLiner: "人们会预判政策，被看穿的刺激就不灵了。",
               plain: "如果大家都知道央行要印钱，商家会提前涨价、工人会要求涨薪，印钱就只剩下通胀，没有带来增长。所以政策的关键不在于“出奇”，而在于可信。",
               academic: "理性预期假说与卢卡斯批判指出，基于历史关系的计量模型在政策改变时会失效，推动宏观经济学走向有微观基础的动态一般均衡模型（RBC、DSGE）。真实商业周期理论将波动归因于技术冲击，政策无效命题挑战了凯恩斯主义需求管理。",
               keyIdeas: ["理性预期", "卢卡斯批判", "政策无效命题", "真实商业周期", "微观基础"],
               quote: nil,
               watch: [Indicator.inflation.id, Indicator.gdpGrowth.id], watchCountry: "USA",
               critique: "完全理性和市场持续出清的假设，难以解释 2008 年金融危机那样的深度衰退。"),

        School(id: "newkeynesian", name: "新凯恩斯主义（当今央行主流）", emoji: "🏦", era: .modern, since: 1985,
               people: "曼昆、伍德福德、布兰查德、伯南克",
               oneLiner: "价格调整有“粘性”，所以央行要用利率稳住通胀和就业。",
               plain: "餐馆不会每天改菜单，工资一年才谈一次，价格变得慢，所以经济受冲击时会出现失业。今天大多数央行的做法就来自这一派：定一个约 2% 的通胀目标，经济过热就加息，过冷就降息，并且把想法提前说清楚。",
               academic: "在理性预期和动态一般均衡框架中引入垄断竞争、名义刚性（菜单成本、交错定价），得到新凯恩斯菲利普斯曲线与 IS 曲线。最优货币政策表现为通胀目标制与泰勒规则；前瞻指引、量化宽松是零利率下限下的延伸。2008 年后加入金融摩擦与异质性主体（HANK）。",
               keyIdeas: ["价格粘性", "通胀目标制", "泰勒规则", "前瞻指引", "零利率下限与量化宽松"],
               quote: nil,
               watch: [Indicator.inflation.id, Indicator.lendingRate.id, Indicator.unemployment.id], watchCountry: "USA",
               critique: "2021–2022 年多数央行把通胀判断为“暂时性”，反应偏慢，模型对供给冲击的刻画也受到质疑。"),

        School(id: "behavioral", name: "行为经济学", emoji: "🧠", era: .frontier, since: 1979,
               people: "卡尼曼、特沃斯基、塞勒、席勒",
               oneLiner: "人并不总是理性的，经济政策得考虑真实的人性。",
               plain: "丢 100 元的痛苦，比捡到 100 元的快乐更强烈（损失厌恶）。我们会拖延、会跟风、会被“默认选项”左右。把养老金储蓄设成“默认参加、可以退出”，参加的人会多很多，这就是“助推”。",
               academic: "前景理论、有限理性、心理账户、现时偏差（双曲贴现）等发现挑战了期望效用框架。行为金融解释了过度波动与泡沫（席勒）。政策上发展出“助推”与选择架构设计；宏观上影响了对预期形成和消费行为的建模。",
               keyIdeas: ["损失厌恶", "有限理性", "锚定效应", "助推", "动物精神与泡沫"],
               quote: nil,
               watch: [Indicator.inflation.id], watchCountry: "USA",
               critique: "许多实验结果的可重复性受到质疑，零散的“偏差清单”也难以形成统一的宏观理论。"),

        School(id: "institutional", name: "新制度经济学", emoji: "📜", era: .frontier, since: 1970,
               people: "诺斯、科斯、奥斯特罗姆，阿西莫格鲁、约翰逊、罗宾逊（2024 年诺奖）",
               oneLiner: "国家为什么有穷有富？关键在于制度是否包容。",
               plain: "同一条街，南边属于美国，北边属于墨西哥，生活水平却差了几倍。原因不在地理或文化，而在于制度：财产有没有保障，规则对谁都一样吗，普通人能不能靠本事赚钱。包容的制度鼓励创新，攫取的制度只让少数人发财。",
               academic: "交易成本（科斯）、产权与制度变迁（诺斯）、公共资源治理（奥斯特罗姆）构成理论基础。阿西莫格鲁、约翰逊与罗宾逊利用殖民历史的自然实验识别制度对长期增长的因果效应，区分包容性与攫取性制度，获 2024 年诺贝尔经济学奖。",
               keyIdeas: ["交易成本", "产权保护", "包容性与攫取性制度", "路径依赖", "国家能力"],
               quote: nil,
               watch: [Indicator.gdpPerCapita.id], watchCountry: "KOR",
               critique: "“制度”概念宽泛，测量困难；一些高增长经济体的制度并不完全符合包容性标准。"),

        School(id: "mmt", name: "现代货币理论（MMT）", emoji: "🖨️", era: .frontier, since: 1990,
               people: "沃伦·莫斯勒、兰德尔·雷、斯蒂芬妮·凯尔顿",
               oneLiner: "能自己印本币的国家不会“没钱”，真正的约束是通胀。",
               plain: "美国、日本这样借本币的国家，理论上永远可以印钱还债，所以问题不是“有没有钱”，而是“钱花出去会不会让物价飞涨”。只要还有闲置的工人和工厂，政府就可以多花钱，比如提供“就业保障”；物价开始上涨时，再用加税来降温。",
               academic: "基于国家货币理论（Chartalism）和功能财政（勒纳），认为主权货币发行国的财政约束是实际资源与通胀约束，而非名义预算约束；税收的作用是创造本币需求与调节总需求。主张就业保障计划作为自动稳定器，货币政策的作用相对次要。",
               keyIdeas: ["主权货币", "功能财政", "通胀是真正的约束", "就业保障", "税收驱动货币"],
               quote: nil,
               watch: [Indicator.govDebt.id, Indicator.inflation.id], watchCountry: "JPN",
               critique: "主流学者担心用加税控通胀在政治上很难及时落实，2021–2022 年的通胀也让“大胆财政”受到质疑。"),

        School(id: "newstructural", name: "新结构经济学", emoji: "🏗️", era: .frontier, since: 2009,
               people: "林毅夫",
               oneLiner: "按自己的比较优势发展产业，有效市场加有为政府。",
               plain: "一个国家该发展什么产业，要看自己有什么：劳动力多就先做劳动密集型产业，攒下资本后再一步步升级。市场负责发现价格，政府负责修路、建园区、解决“第一个吃螃蟹的人”面临的难题。",
               academic: "以要素禀赋结构为分析起点，认为最优产业结构内生于禀赋结构，经济发展是禀赋升级与产业、基础设施结构变迁的过程。主张“有效市场”与“有为政府”结合，政府在产业升级的外部性与协调失灵上发挥因势利导的作用。",
               keyIdeas: ["要素禀赋", "比较优势战略", "有效市场 + 有为政府", "产业升级", "增长甄别与因势利导"],
               quote: nil,
               watch: [Indicator.gdpGrowth.id, Indicator.exports.id], watchCountry: "VNM",
               critique: "如何事前甄别“正确”的产业、防止政府失灵与寻租，仍有争议。"),

        School(id: "complexity", name: "复杂经济学", emoji: "🕸️", era: .frontier, since: 1987,
               people: "布莱恩·阿瑟、圣塔菲研究所、多因·法默",
               oneLiner: "经济像生态系统，不断演化，很少处在均衡。",
               plain: "为什么键盘是 QWERTY 布局，为什么大城市越来越大？因为“先到者”会越滚越大（报酬递增）。复杂经济学把经济看成无数个体互动、不断变化的网络，用计算机模拟代替简单方程。",
               academic: "以非均衡、异质性主体、网络结构、报酬递增与路径依赖为核心，采用基于主体的建模（ABM）和网络分析研究涌现现象，如金融系统性风险、技术锁定与城市规模分布。被视为对 DSGE 范式的重要补充。",
               keyIdeas: ["报酬递增", "路径依赖", "涌现", "基于主体的模拟", "网络与系统性风险"],
               quote: nil,
               watch: [Indicator.gdp.id], watchCountry: "WLD",
               critique: "模型自由度大，难以校准和做政策预测，目前多停留在研究层面。"),

        School(id: "doughnut", name: "甜甜圈与后增长经济学", emoji: "🍩", era: .frontier, since: 2012,
               people: "凯特·拉沃斯、蒂姆·杰克逊、杰森·希克尔",
               oneLiner: "目标不是 GDP 无限增长，而是让人人过得体面又不压垮地球。",
               plain: "想象一个甜甜圈：内圈是每个人都该有的底线（食物、住房、教育），外圈是地球能承受的上限（气候、水、生物多样性）。好的经济应该待在甜甜圈的“面团”里，而不是一味追求 GDP 越大越好。阿姆斯特丹 2020 年就把它写进了城市规划。",
               academic: "批判以 GDP 增长为核心目标，提出社会基础与行星边界构成的“安全且公正的空间”。后增长与去增长文献讨论在高收入国家脱钩增长与福祉、物质流量的可能性与政策（工作时间、全民基本服务、生态税）。",
               keyIdeas: ["社会基础与行星边界", "超越 GDP", "再生型与分配型设计", "福祉经济", "脱钩之争"],
               quote: nil,
               watch: [Indicator.gdpPerCapita.id, Indicator.gdpGrowth.id], watchCountry: "NLD",
               critique: "批评者认为放弃增长会让穷国难以脱贫，而且“绿色增长”的技术进步可能被低估。"),

        School(id: "climate", name: "气候与环境经济学", emoji: "🌱", era: .frontier, since: 1990,
               people: "诺德豪斯（2018 年诺奖）、斯特恩、庇古（思想源头）",
               oneLiner: "污染是没人付钱的成本，给碳定价才能让市场算对账。",
               plain: "工厂排放二氧化碳，代价由全世界、甚至下一代来承担，这叫“外部性”。最直接的办法就是让排放者付费：征收碳税或建立碳排放交易市场，让清洁技术在价格上更有竞争力。",
               academic: "以庇古税与外部性理论为基础，诺德豪斯的 DICE 综合评估模型将气候与经济增长整合，用于估算社会碳成本与最优减排路径。围绕贴现率选择（斯特恩报告争论）、尾部风险与绿色产业政策（如美国《通胀削减法案》）的讨论持续进行。",
               keyIdeas: ["外部性与庇古税", "碳定价", "社会碳成本", "贴现率之争", "绿色转型"],
               quote: nil,
               watch: [Indicator.gdpGrowth.id], watchCountry: "SWE",
               critique: "全球协调困难，碳价过低或覆盖不足，贴现率的选择也会让结论差别很大。"),

        School(id: "development", name: "发展与实验经济学", emoji: "🧪", era: .frontier, since: 2003,
               people: "班纳吉、迪弗洛、克雷默（2019 年诺奖）",
               oneLiner: "扶贫不靠宏大理论，而是像做临床试验一样，一个个找有效的办法。",
               plain: "给学校发课本有用，还是给孩子驱虫有用？研究者把村庄随机分组，一组试新办法，一组不试，对比结果。结果发现，有些花钱少的办法（比如驱虫）效果出奇地好。",
               academic: "将随机对照试验（RCT）系统引入发展经济学，在教育、健康、小额信贷等领域识别干预措施的因果效应。推动了循证政策；争议集中在外部有效性、规模化以及对宏观结构问题的忽视。",
               keyIdeas: ["随机对照试验", "因果识别", "循证政策", "贫困陷阱", "小额信贷再评估"],
               quote: nil,
               watch: [Indicator.gdpPerCapita.id], watchCountry: "IND",
               critique: "局部实验的结论能否推广到其他国家，以及能否回答“国家如何致富”这类大问题，仍有争议。"),

        School(id: "industrialpolicy", name: "新产业政策与地缘经济", emoji: "🧭", era: .frontier, since: 2020,
               people: "罗德里克、马祖卡托，以及各国“供应链安全”政策实践",
               oneLiner: "国家重新下场扶持芯片、新能源等战略产业，全球化开始“重新布线”。",
               plain: "疫情和地缘冲突让各国发现，关键东西全靠别人很危险。于是美国推出《芯片法案》，欧洲、日本、中国、印度也纷纷补贴本土的芯片、电池和电动车产业。贸易不再只看便宜，也看“安全”和“朋友”。",
               academic: "“华盛顿共识”之后，产业政策重新进入主流讨论：罗德里克强调实验性与绩效约束，马祖卡托提出“使命导向型”国家角色。2020 年代的实践包括美国 CHIPS 与 IRA 法案、近岸外包与友岸外包。研究聚焦补贴效率、贸易碎片化的福利成本与地缘风险定价。",
               keyIdeas: ["使命导向的国家", "供应链韧性", "友岸外包", "战略产业补贴", "贸易碎片化"],
               quote: nil,
               watch: [Indicator.exports.id, Indicator.currentAccount.id], watchCountry: "USA",
               critique: "补贴竞赛可能造成浪费和产能过剩，贸易碎片化也会推高全球的成本。"),
    ]

    static func with(id: String) -> School? { all.first { $0.id == id } }
}
