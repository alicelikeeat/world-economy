import SwiftUI

struct DataSettingsView: View {
    @EnvironmentObject var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section("数据状态") {
                    LabeledContent("来源", value: store.dataset.source)
                    LabeledContent("更新时间", value: Fmt.date(store.dataset.updatedAt))
                    LabeledContent("数据序列", value: "\(store.seriesCount) 条")
                    LabeledContent("覆盖", value: "\(Country.all.count) 个经济体 · \(Indicator.all.count) 项指标")
                    if store.dataset.isSample {
                        Label("当前是内置示例数据（近似值），联网刷新后改用世界银行实时数据。", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                }
                Section {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        HStack {
                            Label("从世界银行刷新数据", systemImage: "arrow.clockwise")
                            Spacer()
                            if store.isRefreshing { ProgressView(value: store.progress).frame(width: 80) }
                        }
                    }
                    .disabled(store.isRefreshing)
                    if let e = store.lastError {
                        Text(e).font(.footnote).foregroundStyle(.red)
                    }
                    Button("恢复为安装包自带数据", role: .destructive) { confirmReset = true }
                        .foregroundStyle(.red)
                } header: {
                    Text("操作")
                } footer: {
                    Text("刷新会下载 \(Indicator.all.count) 项指标、1990 年至今的年度数据，约几百 KB。数据缓存在本机，离线也能用；超过 7 天打开时会自动更新。")
                }
                Section("指标说明") {
                    ForEach(Indicator.all) { i in
                        DisclosureGroup {
                            Text(i.summary).font(.footnote).foregroundStyle(.secondary)
                            Text(i.id).font(.caption2.monospaced()).foregroundStyle(.tertiary)
                        } label: {
                            Label(i.name, systemImage: i.symbol)
                        }
                    }
                }
                Section("关于") {
                    LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    Text("数据来自世界银行开放数据（World Bank Open Data，CC BY 4.0），为年度数据，最新年份通常滞后 1 年左右。经济体检、痛苦指数、趋势外推等是本应用的简化计算，仅供学习研究，不构成投资建议。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("数据与设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .confirmationDialog("恢复为安装包自带数据？", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("恢复", role: .destructive) { store.resetToBundled() }
            } message: {
                Text("会删除本机缓存，下次刷新会重新下载。")
            }
        }
    }
}
