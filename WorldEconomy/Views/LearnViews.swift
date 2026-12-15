import SwiftUI
import Charts

/// 通俗 / 学术 两种讲解深度
struct DepthToggle: View {
    @AppStorage("learn.academic") private var academic = false
    var body: some View {
        Picker("讲解深度", selection: $academic) {
            Text("通俗版").tag(false)
            Text("学术版").tag(true)
        }
        .pickerStyle(.segmented)
    }
}

struct LearnView: View {
    @EnvironmentObject var store: DataStore
    @AppStorage("quiz.streak") private var streak = 0
    @AppStorage("quiz.best") private var best = 0
    @State private var factOffset = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    FunFactCard(offset: $factOffset)

                    GlassGroup {
                        HStack(spacing: 12) {
                            NavigationLink(value: LearnRoute.quiz) {
                                FeatureTile(emoji: "🎯", title: "每日猜题", subtitle: streak > 0 ? "连对 \(streak) 题 · 最佳 \(best)" : "用真实数据猜一猜", tint: .orange)
                            }
                            .buttonStyle(.plain)
                            NavigationLink(value: LearnRoute.centralBank) {
                                FeatureTile(emoji: "🏦", title: "你来当央行行长", subtitle: "拖动滑块定利率", tint: .cyan)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    SectionHeader(title: "经济学派图鉴", subtitle: "从亚当·斯密到 2020 年代的新思潮，共 \(School.all.count) 派")
                    DepthToggle()
                    ForEach(SchoolEra.allCases) { era in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(era.rawValue).font(.subheadline.bold()).foregroundStyle(.secondary)
                            GlassGroup {
                                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                    ForEach(School.all.filter { $0.era == era }) { s in
                                        NavigationLink(value: s) { SchoolTile(school: s) }
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    NavigationLink(value: LearnRoute.timeline) {
                        Label("按时间线看思想演变", systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .glassButton()

                    SectionHeader(title: "经济学词典", subtitle: "每个概念都配有生活比喻，还能跳到真实数据")
                    VStack(spacing: 0) {
                        ForEach(Concept.all) { c in
                            NavigationLink(value: c) {
                                HStack(spacing: 12) {
                                    Text(c.emoji).font(.title2)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.term).font(.subheadline.bold())
                                        Text(c.oneLiner).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if c.id != Concept.all.last?.id { Divider().opacity(0.3) }
                        }
                    }
                    .glassCard()
                    DataSourceFootnote()
                }
                .padding()
            }
            .navigationTitle("经济学堂")
            .economyScreen()
        }
    }
}

enum LearnRoute: Hashable { case quiz, centralBank, timeline }

struct FeatureTile: View {
    let emoji: String
    let title: String
    let subtitle: String
    let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(emoji).font(.system(size: 34))
            Text(title).font(.headline)
            Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .glassCard(tint: tint, interactive: true)
    }
}

struct FunFactCard: View {
    @Binding var offset: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("经济冷知识", systemImage: "sparkles").font(.headline).foregroundStyle(.yellow)
                Spacer()
                Button {
                    withAnimation(.snappy) { offset += 1 }
                } label: {
                    Image(systemName: "shuffle")
                }
                .glassButton()
            }
            Text(FunFacts.today(offset: offset))
                .font(.subheadline)
                .contentTransition(.opacity)
                .id(offset)
                .transition(.opacity)
        }
        .glassCard(tint: .yellow)
    }
}

struct SchoolTile: View {
    let school: School
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(school.emoji).font(.title)
                Spacer()
                Text(String(school.since)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(school.name).font(.subheadline.bold()).lineLimit(2)
            Text(school.oneLiner).font(.caption2).foregroundStyle(.secondary).lineLimit(3)
        }
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .glassCard(cornerRadius: 18, padding: 12, interactive: true)
    }
}

// MARK: - 学派详情

struct SchoolDetailView: View {
    let school: School
    @AppStorage("learn.academic") private var academic = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Text(school.emoji).font(.system(size: 52))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(school.name).font(.title2.bold())
                            Text("\(school.era.rawValue) · 约 \(String(school.since)) 年起").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(school.oneLiner).font(.headline)
                    Label(school.people, systemImage: "person.2").font(.caption).foregroundStyle(.secondary)
                }
                .glassCard(tint: .cyan)

                VStack(alignment: .leading, spacing: 10) {
                    DepthToggle()
                    Text(academic ? school.academic : school.plain)
                        .font(.body)
                        .lineSpacing(4)
                        .animation(.default, value: academic)
                }
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("核心观点").font(.headline)
                    FlowChips(items: school.keyIdeas)
                }
                .glassCard()

                if let q = school.quote {
                    Text(q)
                        .font(.callout.italic())
                        .foregroundStyle(.secondary)
                        .glassCard(tint: .purple)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("用数据看看", systemImage: "chart.xyaxis.line").font(.headline)
                    Text("这个学派最关心下面这些数据：").font(.caption).foregroundStyle(.secondary)
                    if let c = Country.with(id: school.watchCountry) {
                        ForEach(school.watch.compactMap(Indicator.with(id:))) { ind in
                            NavigationLink(value: IndicatorRoute(country: c, indicator: ind)) {
                                HStack {
                                    Image(systemName: ind.symbol).foregroundStyle(.cyan)
                                    Text("\(c.label) · \(ind.name)")
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .font(.subheadline)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .glassCard()

                VStack(alignment: .leading, spacing: 6) {
                    Label("批评与局限", systemImage: "exclamationmark.bubble").font(.headline).foregroundStyle(.orange)
                    Text(school.critique).font(.subheadline).foregroundStyle(.secondary)
                }
                .glassCard()

                Text("各学派观点为简化概括，便于理解思想差异，并非完整学术立场。").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding()
        }
        .navigationTitle(school.name)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }
}

struct FlowChips: View {
    let items: [String]
    var body: some View {
        GlassGroup(spacing: 6) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(items, id: \.self) { t in
                    Text(t).font(.caption).lineLimit(1).minimumScaleFactor(0.8).glassChip()
                }
            }
        }
    }
}

struct SchoolTimelineView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(School.all.sorted { $0.since < $1.since }) { s in
                    NavigationLink(value: s) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(spacing: 0) {
                                Circle().fill(s.era == .classic ? Color.orange : (s.era == .modern ? Color.cyan : Color.green)).frame(width: 12, height: 12)
                                Rectangle().fill(.white.opacity(0.2)).frame(width: 2).frame(maxHeight: .infinity)
                            }
                            .frame(width: 12)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(s.since)).font(.caption.monospacedDigit().bold()).foregroundStyle(.secondary)
                                Text("\(s.emoji) \(s.name)").font(.headline)
                                Text(s.oneLiner).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.bottom, 18)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .glassCard()
            .padding()
        }
        .navigationTitle("思想时间线")
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }
}

// MARK: - 概念详情

struct ConceptDetailView: View {
    @EnvironmentObject var store: DataStore
    let concept: Concept
    @AppStorage("learn.academic") private var academic = false
    @Environment(\.inDarkCurrent) private var inGame

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(concept.emoji).font(.system(size: 48))
                    Text(concept.term).font(.title2.bold())
                    Text(concept.oneLiner).font(.headline)
                }
                .glassCard(tint: .cyan)

                VStack(alignment: .leading, spacing: 8) {
                    Label("打个比方", systemImage: "lightbulb").font(.headline).foregroundStyle(.yellow)
                    Text(concept.analogy).font(.body).lineSpacing(4)
                }
                .glassCard(tint: .yellow)

                VStack(alignment: .leading, spacing: 8) {
                    Label("深入一点", systemImage: "graduationcap").font(.headline)
                    Text(concept.deeper).font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
                }
                .glassCard()

                if let iid = concept.indicator, let ind = Indicator.with(id: iid), let c = Country.with(id: concept.country) {
                    NavigationLink(value: IndicatorRoute(country: c, indicator: ind)) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label("在真实数据里看看", systemImage: "chart.xyaxis.line").font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            Text("\(c.label) · \(ind.name)").font(.caption).foregroundStyle(.secondary)
                            let s = YearRange.twenty.apply(store.series(c, ind))
                            if s.count > 2 {
                                Sparkline(data: s, color: .cyan, showZero: ind.unit == .percent).frame(height: 60)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .glassCard(interactive: true)
                }

                if let link = DarkCurrentLinks.text(for: concept.id) {
                    DarkCurrentLinkCard(text: link, inGame: inGame)
                }

                let schools = concept.schools.compactMap(School.with(id:))
                if !schools.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("相关学派").font(.headline)
                        ForEach(schools) { s in
                            NavigationLink(value: s) {
                                HStack {
                                    Text(s.emoji)
                                    Text(s.name).font(.subheadline)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .glassCard()
                }
            }
            .padding()
        }
        .navigationTitle(concept.term)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppBackground())
    }
}

// MARK: - 指标页里的“学派会怎么说”

struct SchoolTakesCard: View {
    let country: Country
    let indicator: Indicator
    let value: Double

    var body: some View {
        if let r = SchoolTakes.takes(indicator: indicator, value: value, country: country) {
            VStack(alignment: .leading, spacing: 10) {
                Label("学派会怎么说", systemImage: "bubble.left.and.bubble.right").font(.headline)
                Text(r.headline).font(.subheadline).foregroundStyle(.secondary)
                ForEach(r.takes) { t in
                    if let s = t.school {
                        NavigationLink(value: s) {
                            HStack(alignment: .top, spacing: 10) {
                                Text(s.emoji).font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.caption.bold()).foregroundStyle(.cyan)
                                    Text(t.text).font(.subheadline).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("观点为简化示意，用来对比不同思想的思路。").font(.caption2).foregroundStyle(.tertiary)
            }
            .glassCard(tint: .purple)
        }
    }
}

struct ConceptLinksCard: View {
    let indicator: Indicator
    var body: some View {
        let concepts = Concept.forIndicator(indicator.id)
        if !concepts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("相关概念", systemImage: "book").font(.headline)
                GlassGroup(spacing: 6) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(concepts) { c in
                            NavigationLink(value: c) {
                                Text("\(c.emoji) \(c.term)").font(.caption).lineLimit(1).minimumScaleFactor(0.7).glassChip(tint: .cyan)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .glassCard()
        }
    }
}
