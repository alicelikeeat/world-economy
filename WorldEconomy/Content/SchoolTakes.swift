import Foundation

struct SchoolTake: Identifiable {
    let schoolID: String
    let text: String
    var id: String { schoolID }
    var school: School? { School.with(id: schoolID) }
}

/// 根据真实数据的状态，给出不同学派的解读（简化示意，便于理解思想差异）
enum SchoolTakes {
    static func takes(indicator: Indicator, value v: Double, country: Country) -> (headline: String, takes: [SchoolTake])? {
        switch indicator.id {
        case Indicator.inflation.id:
            if v > 4 {
                return ("\(country.name)通胀偏高（\(Fmt.value(v, .percent))），各派怎么看？", [
                    SchoolTake(schoolID: "monetarist", text: "钱发多了。央行要收紧货币，宁可短期痛苦也要把通胀预期打下来，就像 1980 年代的沃尔克那样。"),
                    SchoolTake(schoolID: "newkeynesian", text: "按泰勒规则加息，关键是央行要可信，防止通胀预期失控、形成工资和物价螺旋上升。"),
                    SchoolTake(schoolID: "keynesian", text: "先分清是需求过热还是供给冲击。如果是能源、粮食价格推高的，猛烈加息可能误伤就业。"),
                    SchoolTake(schoolID: "mmt", text: "通胀说明实际资源已经吃紧，应该通过加税或削减特定支出来降温，并解决供应瓶颈，而不只是靠加息。"),
                    SchoolTake(schoolID: "austrian", text: "这是之前长期低利率、信贷扩张埋下的种子，市场需要出清，不该再用新的宽松去掩盖。"),
                ])
            } else if v < 1 {
                return ("\(country.name)通胀很低（\(Fmt.value(v, .percent))），各派怎么看？", [
                    SchoolTake(schoolID: "newkeynesian", text: "低于目标太久会拉低通胀预期，应该保持宽松，必要时用量化宽松和前瞻指引。"),
                    SchoolTake(schoolID: "keynesian", text: "需求不足的信号。货币政策接近极限时，财政政策应该出手扩大支出。"),
                    SchoolTake(schoolID: "mmt", text: "既然没有通胀压力，说明还有闲置资源，政府有空间多花钱、提供就业。"),
                    SchoolTake(schoolID: "behavioral", text: "人们一旦习惯“物价不涨甚至会跌”，就会推迟消费，这种心理很难扭转，日本就是例子。"),
                ])
            } else {
                return ("\(country.name)通胀温和（\(Fmt.value(v, .percent))），各派怎么看？", [
                    SchoolTake(schoolID: "newkeynesian", text: "接近 2% 左右的目标，政策可以保持中性，重点是稳住预期。"),
                    SchoolTake(schoolID: "monetarist", text: "保持货币稳定增长就好，不需要频繁干预。"),
                    SchoolTake(schoolID: "austrian", text: "就算是温和通胀，也在悄悄地把财富从存钱的人转移给借钱的人。"),
                ])
            }

        case Indicator.unemployment.id:
            if v > 7 {
                return ("\(country.name)失业率偏高（\(Fmt.value(v, .percent))），各派怎么看？", [
                    SchoolTake(schoolID: "keynesian", text: "总需求不足，政府应该扩大支出、减税，用乘数效应把就业带起来。"),
                    SchoolTake(schoolID: "mmt", text: "由政府提供“就业保障”岗位，兜住每一个想工作的人，同时稳定经济。"),
                    SchoolTake(schoolID: "classical", text: "可能是劳动力市场管制太多（比如解雇成本高、最低工资过高），应该放松管制，让工资灵活调整。"),
                    SchoolTake(schoolID: "institutional", text: "长期高失业往往和制度有关，比如劳动力市场的双重结构、教育和产业不匹配。"),
                ])
            } else if v < 4 {
                return ("\(country.name)失业率很低（\(Fmt.value(v, .percent))），各派怎么看？", [
                    SchoolTake(schoolID: "monetarist", text: "可能已经低于自然失业率，要警惕工资和物价上涨压力。"),
                    SchoolTake(schoolID: "newkeynesian", text: "劳动力市场偏紧，按菲利普斯曲线，通胀压力可能上升，货币政策不宜太松。"),
                    SchoolTake(schoolID: "behavioral", text: "也要看劳动参与率和工作质量，失业率低不代表人人都满意自己的工作。"),
                ])
            } else {
                return ("\(country.name)失业率处于常见区间（\(Fmt.value(v, .percent))）", [
                    SchoolTake(schoolID: "monetarist", text: "大致接近自然失业率，不必刻意用政策去压低。"),
                    SchoolTake(schoolID: "keynesian", text: "要看它的走势：如果在上升，可能是需求开始转弱的早期信号。"),
                ])
            }

        case Indicator.gdpGrowth.id:
            if v > 4 {
                return ("\(country.name)增长很快（\(Fmt.signed(v))%），各派怎么看？", [
                    SchoolTake(schoolID: "newstructural", text: "说明产业结构符合要素禀赋，正处在追赶阶段，政府应继续因势利导，推动产业升级。"),
                    SchoolTake(schoolID: "institutional", text: "快速增长能否持续，取决于制度能否从“动员式”转向鼓励创新的包容性制度。"),
                    SchoolTake(schoolID: "austrian", text: "要警惕信贷推动的虚假繁荣，过度投资迟早要调整。"),
                    SchoolTake(schoolID: "doughnut", text: "增长本身不是目标，要看它有没有改善民生、有没有越过生态上限。"),
                ])
            } else if v < 1 {
                return ("\(country.name)增长乏力（\(Fmt.signed(v))%），各派怎么看？", [
                    SchoolTake(schoolID: "keynesian", text: "需求不足，应该用财政刺激和宽松货币来托底，避免陷入衰退的恶性循环。"),
                    SchoolTake(schoolID: "classical", text: "应该通过减税、放松管制、扩大贸易来提高经济的长期增长潜力。"),
                    SchoolTake(schoolID: "complexity", text: "低增长可能是结构性的，比如人口老龄化和技术扩散放缓，短期刺激的作用有限。"),
                    SchoolTake(schoolID: "doughnut", text: "对富裕国家来说，低增长不一定是坏事，关键是分配和公共服务能否让人人过得体面。"),
                ])
            } else {
                return ("\(country.name)增长平稳（\(Fmt.signed(v))%）", [
                    SchoolTake(schoolID: "newkeynesian", text: "接近潜在增速，政策可以保持中性。"),
                    SchoolTake(schoolID: "institutional", text: "长期来看，决定增速的是生产率，而生产率取决于制度和创新。"),
                ])
            }

        case Indicator.govDebt.id:
            if v > 90 {
                return ("\(country.name)政府债务较高（\(Fmt.value(v, .percent)) GDP），各派怎么看？", [
                    SchoolTake(schoolID: "austrian", text: "高债务是在透支未来，迟早要靠通胀或违约来偿还，应该紧缩财政。"),
                    SchoolTake(schoolID: "mmt", text: "如果债务是以本币计价的，就不会被迫违约，关键看通胀，而不是债务数字本身。日本就是例子。"),
                    SchoolTake(schoolID: "keynesian", text: "只要利率低于增长率（r < g），债务比率就能逐步下降，不必在经济疲弱时急于紧缩。"),
                    SchoolTake(schoolID: "ratex", text: "人们预期未来要加税，可能会多存钱，抵消财政刺激的效果（李嘉图等价）。"),
                ])
            } else {
                return ("\(country.name)政府债务（\(Fmt.value(v, .percent)) GDP）", [
                    SchoolTake(schoolID: "keynesian", text: "财政还有空间，经济不好时可以加大支出。"),
                    SchoolTake(schoolID: "austrian", text: "保持低债务才能应对未来的危机，不应因为“还有空间”就随意举债。"),
                ])
            }

        case Indicator.currentAccount.id:
            if v < -3 {
                return ("\(country.name)经常账户逆差较大（\(Fmt.signed(v))% GDP）", [
                    SchoolTake(schoolID: "classical", text: "逆差意味着国内投资大于储蓄，只要外资愿意流入、用在生产上，不一定是坏事。"),
                    SchoolTake(schoolID: "industrialpolicy", text: "长期逆差可能说明制造业流失，需要扶持本土关键产业、增强供应链韧性。"),
                    SchoolTake(schoolID: "monetarist", text: "让汇率自由浮动，贬值会自动帮助修正逆差。"),
                ])
            } else if v > 3 {
                return ("\(country.name)经常账户顺差较大（\(Fmt.signed(v))% GDP）", [
                    SchoolTake(schoolID: "keynesian", text: "大额顺差说明国内需求不足，等于把需求“出口”给别国，应该刺激内需。"),
                    SchoolTake(schoolID: "newstructural", text: "顺差是比较优势和高储蓄的结果，可以用来投资基础设施和产业升级。"),
                    SchoolTake(schoolID: "industrialpolicy", text: "持续顺差容易引发贸易摩擦，在地缘经济时代会面临更多的关税和限制。"),
                ])
            } else {
                return ("\(country.name)经常账户基本平衡（\(Fmt.signed(v))% GDP）", [
                    SchoolTake(schoolID: "classical", text: "国际收支大致平衡，说明储蓄和投资基本匹配。"),
                ])
            }

        default:
            return nil
        }
    }
}
