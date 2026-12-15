import Foundation

enum FunFacts {
    static let all: [String] = [
        "GDP 这个概念来自 1930 年代。经济学家库兹涅茨为美国国会编制国民收入账户时就提醒过：一国的福利很难从国民收入里推断出来。",
        "《国富论》出版于 1776 年，和美国《独立宣言》是同一年。",
        "匈牙利 1946 年发生了有记录以来最严重的恶性通胀，物价大约每 15 小时翻一倍。",
        "津巴布韦在 2008 年恶性通胀期间，发行过面额 100 万亿的钞票。",
        "1923 年德国魏玛共和国恶性通胀时，有人用成捆的纸币生炉子，因为比买柴火还便宜。",
        "经济学被历史学家卡莱尔戏称为“忧郁的科学”。",
        "大萧条时期，美国失业率在 1933 年前后高达约 25%，相当于每四个劳动者里就有一个找不到工作。",
        "菲利普斯曲线的提出者菲利普斯还造过一台用水流模拟国民经济的机器，叫 MONIAC。",
        "1944 年的布雷顿森林会议确立了美元与黄金挂钩的体系，1971 年尼克松宣布关闭黄金兑换窗口，这个体系就此瓦解。",
        "欧元在 1999 年作为记账货币诞生，2002 年才开始发行纸币和硬币。",
        "诺贝尔经济学奖并不在诺贝尔的遗嘱里。它由瑞典央行在 1968 年设立，1969 年第一次颁发。",
        "《经济学人》杂志在 1986 年推出“巨无霸指数”，用各国麦当劳汉堡的价格来比较货币是否被高估或低估。",
        "2020 年疫情期间，世界经济萎缩约 3%，是二战以来最严重的一次全球衰退。",
        "1978 年改革开放后的大约 40 年里，中国经济的年均增速接近 10%。",
        "20 世纪初，阿根廷的人均收入曾跻身世界前列，后来却成了“中等收入陷阱”的经典案例。",
        "心理学家卡尼曼在 2002 年获得了诺贝尔经济学奖，他一生都没上过经济学课。",
        "2009 年，奥斯特罗姆成为第一位获得诺贝尔经济学奖的女性；2019 年的迪弗洛是第二位，也是当时最年轻的得主。",
        "2023 年诺贝尔经济学奖得主戈尔丁研究了两百多年来女性在劳动力市场上的处境。",
        "2024 年诺贝尔经济学奖颁给了阿西莫格鲁、约翰逊和罗宾逊，表彰他们关于制度如何影响国家繁荣的研究。",
        "2025 年诺贝尔经济学奖颁给了莫基尔、阿吉翁和豪伊特，表彰他们对创新驱动经济增长的研究。",
        "瑞士央行在 2015 到 2022 年间实行负利率，最低到 −0.75%，相当于把钱存在央行还要倒贴利息。",
        "日本央行在 2024 年 3 月结束了持续 8 年的负利率政策，这是 17 年来的第一次加息。",
        "美国 CPI 通胀在 2022 年 6 月达到约 9.1%，是 40 多年来的最高点。",
        "土耳其 2022 年的通胀一度超过 80%。",
        "“古德哈特定律”说：一项指标一旦变成目标，它就不再是一个好指标了。",
        "凯恩斯不仅是经济学家，还是一位成功的投资者，曾为剑桥大学国王学院管理捐赠基金。",
        "阿姆斯特丹在 2020 年成为第一个正式采用“甜甜圈经济学”框架做城市规划的城市。",
        "2008 年金融危机后，英国女王在伦敦政治经济学院问过一句：“为什么没人预见到它？”",
        "新加坡 1965 年独立时资源匮乏，如今人均 GDP 位居世界前列。",
    ]

    static func today(offset: Int = 0) -> String {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return all[((day + offset) % all.count + all.count) % all.count]
    }
}

struct KnowledgeQuestion: Identifiable {
    let id = UUID()
    let question: String
    let options: [String]
    let answer: Int
    let explain: String
    let concept: String?
}

enum KnowledgeBank {
    static let all: [KnowledgeQuestion] = [
        KnowledgeQuestion(question: "“看不见的手”这个比喻出自谁？", options: ["凯恩斯", "亚当·斯密", "马克思", "哈耶克"], answer: 1,
                          explain: "亚当·斯密在《国富论》中用它形容个人追求私利、却在市场中促进社会利益的机制。", concept: nil),
        KnowledgeQuestion(question: "物价普遍下跌叫什么？", options: ["通货膨胀", "滞胀", "通货紧缩", "流动性陷阱"], answer: 2,
                          explain: "通货紧缩看似让东西变便宜，但会让人推迟消费、加重债务负担。", concept: "deflation"),
        KnowledgeQuestion(question: "“通胀无论何时何地都是一种货币现象”是哪个学派的观点？", options: ["MMT", "货币主义", "行为经济学", "古典经济学"], answer: 1,
                          explain: "这是弗里德曼的名言，货币主义强调货币供应量对物价的决定作用。", concept: "inflation"),
        KnowledgeQuestion(question: "多数发达国家央行的通胀目标大约是多少？", options: ["0%", "2%", "5%", "10%"], answer: 1,
                          explain: "约 2% 的温和通胀既能给降息留出空间，也能避免通缩风险。", concept: "inflation"),
        KnowledgeQuestion(question: "经济停滞和高通胀同时出现叫什么？", options: ["滞胀", "繁荣", "通缩", "过热"], answer: 0,
                          explain: "1970 年代石油危机后的滞胀，动摇了当时的凯恩斯主义共识。", concept: "stagflation"),
        KnowledgeQuestion(question: "MMT 认为主权货币国家花钱的真正约束是什么？", options: ["预算赤字", "债务上限", "通货膨胀", "黄金储备"], answer: 2,
                          explain: "MMT 认为能发行本币的政府不会“没钱”，真正的限制是实际资源和通胀。", concept: "debt"),
        KnowledgeQuestion(question: "“损失厌恶”是哪个学派的核心发现？", options: ["奥地利学派", "行为经济学", "新古典经济学", "马克思主义"], answer: 1,
                          explain: "卡尼曼和特沃斯基发现，人们对损失的痛感大约是同等收益快感的两倍。", concept: nil),
        KnowledgeQuestion(question: "2024 年诺贝尔经济学奖表彰的主题是？", options: ["行为金融", "制度与国家繁荣", "气候经济", "银行危机"], answer: 1,
                          explain: "阿西莫格鲁、约翰逊和罗宾逊研究了包容性制度如何带来长期繁荣。", concept: nil),
        KnowledgeQuestion(question: "泰勒规则建议，通胀高于目标时央行应该？", options: ["降息", "加息", "印钱", "什么都不做"], answer: 1,
                          explain: "通胀高于目标或经济过热时，泰勒规则给出的利率会更高，用来给经济降温。", concept: "taylor"),
        KnowledgeQuestion(question: "本币贬值通常对谁有利？", options: ["出国旅游的人", "进口商", "出口商", "买外国奢侈品的人"], answer: 2,
                          explain: "本币贬值后，本国商品在国外变便宜，出口更有竞争力。", concept: "fx"),
        KnowledgeQuestion(question: "GDP 不包括下面哪一项？", options: ["新盖的房子", "政府修的路", "二手车转卖的价格", "出口的手机"], answer: 2,
                          explain: "GDP 只计算新生产的商品和服务，二手交易不算（中介佣金除外）。", concept: "gdp"),
        KnowledgeQuestion(question: "“甜甜圈经济学”的外圈代表什么？", options: ["收入上限", "地球的生态上限", "政府预算", "人口上限"], answer: 1,
                          explain: "内圈是人人应有的社会底线，外圈是地球能承受的生态上限。", concept: nil),
        KnowledgeQuestion(question: "新结构经济学由哪位经济学家提出？", options: ["林毅夫", "张五常", "厉以宁", "吴敬琏"], answer: 0,
                          explain: "林毅夫主张按要素禀赋决定的比较优势发展产业，强调有效市场与有为政府相结合。", concept: "comparative"),
        KnowledgeQuestion(question: "“节俭悖论”是哪位经济学家的观点？", options: ["弗里德曼", "凯恩斯", "斯密", "卢卡斯"], answer: 1,
                          explain: "凯恩斯指出，人人都多存钱会减少总需求，最终可能让整个社会的储蓄反而下降。", concept: "multiplier"),
        KnowledgeQuestion(question: "“卢卡斯批判”主要批评的是什么？", options: ["自由贸易", "用历史数据关系来评估新政策", "央行独立", "碳税"], answer: 1,
                          explain: "人们的预期会随政策改变而变化，所以历史上的统计关系在政策改变后可能失效。", concept: nil),
    ]
}
