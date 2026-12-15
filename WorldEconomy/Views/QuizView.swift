import SwiftUI

struct QuizItem: Identifiable {
    let id = UUID()
    let question: String
    let options: [String]
    let answer: Int
    let explain: String
    let concept: String?
    let kind: String
}

enum QuizMaker {
    /// 用真实数据出一道“二选一”比较题；拿不到数据时退回知识题
    @MainActor
    static func make(store: DataStore, rng: inout SeededRandom) -> QuizItem {
        if rng.next() % 3 != 0, let q = dataQuestion(store: store, rng: &rng) { return q }
        let k = KnowledgeBank.all[Int(rng.next() % UInt64(KnowledgeBank.all.count))]
        return QuizItem(question: k.question, options: k.options, answer: k.answer, explain: k.explain, concept: k.concept, kind: "知识题")
    }

    @MainActor
    private static func dataQuestion(store: DataStore, rng: inout SeededRandom) -> QuizItem? {
        let pool: [Indicator] = [.gdpGrowth, .inflation, .unemployment, .gdpPerCapita, .gdp, .govDebt, .exports]
        for _ in 0..<12 {
            let ind = pool[Int(rng.next() % UInt64(pool.count))]
            let cs = Country.economies
            let a = cs[Int(rng.next() % UInt64(cs.count))]
            let b = cs[Int(rng.next() % UInt64(cs.count))]
            guard a.id != b.id else { continue }
            let pairs = Analytics.align(store.series(a, ind), store.series(b, ind))
            guard !pairs.isEmpty else { continue }
            let recent = pairs.suffix(8)
            let p = recent[recent.startIndex + Int(rng.next() % UInt64(recent.count))]
            guard abs(p.x - p.y) > max(0.3, 0.03 * max(abs(p.x), abs(p.y))) else { continue }
            let higherFirst = p.x > p.y
            let explain = "\(String(p.year)) 年，\(a.name)\(Fmt.value(p.x, ind.unit))，\(b.name)\(Fmt.value(p.y, ind.unit))。" + hint(ind)
            return QuizItem(question: "\(String(p.year)) 年，哪个经济体的\(ind.shortName == "GDP" ? "GDP 总量" : ind.name)更高？",
                            options: [a.label, b.label], answer: higherFirst ? 0 : 1,
                            explain: explain, concept: Concept.forIndicator(ind.id).first?.id, kind: "数据题")
        }
        return nil
    }

    private static func hint(_ ind: Indicator) -> String {
        switch ind.id {
        case Indicator.inflation.id: return "通胀高低和货币政策、能源价格、汇率都有关系。"
        case Indicator.unemployment.id: return "欧洲南部国家的失业率长期偏高，和劳动力市场制度有关。"
        case Indicator.gdpGrowth.id: return "新兴经济体通常比发达经济体增长得快，这叫“追赶效应”。"
        case Indicator.gdpPerCapita.id: return "人均 GDP 差距往往比总量差距更能说明生活水平。"
        case Indicator.govDebt.id: return "债务高低要结合利率、增长和是否借本币来看。"
        case Indicator.exports.id: return "小型开放经济体的出口占比往往很高，甚至超过 100%。"
        default: return ""
        }
    }
}

/// 简单的可复现随机数（同一天的第一题相同）
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return state
    }
}

struct QuizView: View {
    @EnvironmentObject var store: DataStore
    @AppStorage("quiz.streak") private var streak = 0
    @AppStorage("quiz.best") private var best = 0
    @AppStorage("quiz.total") private var total = 0
    @AppStorage("quiz.correct") private var correct = 0

    @State private var rng = SeededRandom(seed: UInt64(Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 1))
    @State private var item: QuizItem?
    @State private var picked: Int?
    @State private var celebrate = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                GlassGroup {
                    HStack(spacing: 12) {
                        StatCell(title: "连续答对", value: "\(streak) 🔥").glassCard(cornerRadius: 18, padding: 12, tint: .orange)
                        StatCell(title: "最佳纪录", value: "\(best)").glassCard(cornerRadius: 18, padding: 12)
                        StatCell(title: "正确率", value: total > 0 ? String(format: "%.0f%%", Double(correct) / Double(total) * 100) : "—")
                            .glassCard(cornerRadius: 18, padding: 12)
                    }
                }

                if let item {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(item.kind).font(.caption.bold()).glassChip(tint: item.kind == "数据题" ? .cyan : .purple)
                        Text(item.question).font(.title3.bold())
                        GlassGroup(spacing: 10) {
                            VStack(spacing: 10) {
                                ForEach(item.options.indices, id: \.self) { i in
                                    Button {
                                        answer(i)
                                    } label: {
                                        HStack {
                                            Text(item.options[i]).font(.body.weight(.semibold))
                                            Spacer()
                                            if let picked {
                                                if i == item.answer { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                                else if i == picked { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                                            }
                                        }
                                        .padding(.vertical, 6)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .glassCard(cornerRadius: 16, padding: 12, tint: optionTint(i, item), interactive: picked == nil)
                                    .disabled(picked != nil)
                                }
                            }
                        }
                        if let picked {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(picked == item.answer ? "答对了！" : "差一点！")
                                    .font(.headline)
                                    .foregroundStyle(picked == item.answer ? .green : .orange)
                                Text(item.explain).font(.subheadline)
                                if let cid = item.concept, let c = Concept.with(id: cid) {
                                    NavigationLink(value: c) {
                                        Label("了解“\(c.term)”", systemImage: "book").font(.subheadline)
                                    }
                                }
                            }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            Button {
                                next()
                            } label: {
                                Label("下一题", systemImage: "arrow.right").frame(maxWidth: .infinity)
                            }
                            .glassButton(prominent: true)
                            .controlSize(.large)
                        }
                    }
                    .glassCard()
                    .scaleEffect(celebrate ? 1.02 : 1)
                }
                Text("数据题来自当前加载的世界银行数据，知识题来自内置题库。").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding()
        }
        .navigationTitle("每日猜题")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
        .sensoryFeedback(.success, trigger: correct)
        .onAppear { if item == nil { next() } }
    }

    private func optionTint(_ i: Int, _ item: QuizItem) -> Color? {
        guard let picked else { return nil }
        if i == item.answer { return .green }
        if i == picked { return .red }
        return nil
    }

    private func answer(_ i: Int) {
        guard let item, picked == nil else { return }
        withAnimation(.spring(duration: 0.35)) { picked = i }
        total += 1
        if i == item.answer {
            correct += 1
            streak += 1
            best = max(best, streak)
            withAnimation(.spring(duration: 0.25)) { celebrate = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { withAnimation { celebrate = false } }
        } else {
            streak = 0
        }
    }

    private func next() {
        withAnimation(.snappy) {
            picked = nil
            item = QuizMaker.make(store: store, rng: &rng)
        }
    }
}
