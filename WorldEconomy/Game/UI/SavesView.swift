import SwiftUI
import UniformTypeIdentifiers

// MARK: - 存档管理（1.8）
// 每一局一个存档位：缩略图、日期、天数、总部、模式；可以读档、重命名、复制、删除、
// 回到较早的自动存档，也能通过「文件」导出、导入备份。

// MARK: 缩略图：一张小世界地图，画出你的渗透、航线、安全屋和总部

enum SaveThumbnail {
    @MainActor
    static func render(_ s: GameState) -> Data? {
        let r = ImageRenderer(content: ThumbCanvas(state: s).frame(width: 320, height: 160))
        r.scale = 2
        guard let img = r.uiImage else { return nil }
        return img.jpegData(compressionQuality: 0.72)
    }
}

private struct ThumbCanvas: View {
    let state: GameState
    var body: some View {
        Canvas { ctx, size in
            let world = WorldData.shared
            func pt(_ p: GeoPoint) -> CGPoint {
                CGPoint(x: (p.lon + 180) / 360 * size.width, y: (90 - max(-60, min(80, p.lat))) / 140 * size.height - size.height * 0.07)
            }
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.03, green: 0.06, blue: 0.13), Color(red: 0.05, green: 0.03, blue: 0.10)]),
                                           startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            // 每个国家一个点，看得出大陆轮廓
            for (i, c) in world.countries.enumerated() {
                let p = pt(c.labelPoint)
                let pen = i < state.countries.count ? state.countries[i].penetration : 0
                let r = 1.4 + 4.5 * pen
                let color: Color = pen > 0.3 ? GameColor.mint : pen > 0.02 ? GameColor.mint.opacity(0.55) : .white.opacity(0.18)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color))
            }
            // 航线
            for route in state.routes {
                guard route.path.count > 1 else { continue }
                var path = Path()
                var last: CGPoint? = nil
                for g in route.path {
                    let p = pt(g)
                    if let l = last, abs(l.x - p.x) < size.width / 2 { path.addLine(to: p) } else { path.move(to: p) }
                    last = p
                }
                ctx.stroke(path, with: .color(GameColor.mode(route.mode).opacity(0.8)), lineWidth: 1)
            }
            // 安全屋
            for h in state.safehouses {
                guard let g = h.point ?? world.country(h.country)?.labelPoint else { continue }
                let p = pt(g)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(GameColor.purple))
            }
            // 总部
            if let hq = world.country(state.hq) {
                let p = pt(hq.labelPoint)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(GameColor.amber))
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(GameColor.amber.opacity(0.6)), lineWidth: 1)
            }
        }
    }
}

// MARK: 导出用的文件

struct SaveFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw SaveError.corrupt }
        data = d
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

// MARK: 存档列表

struct SavesView: View {
    @ObservedObject var game: GameController
    /// 读档以后要做的事（比如关掉面板、进游戏）
    var onLoaded: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var saves: [SaveMeta] = []
    @State private var renaming: SaveMeta?
    @State private var newName = ""
    @State private var deleting: SaveMeta?
    @State private var restoring: SaveMeta?
    @State private var exportDoc: SaveFileDocument?
    @State private var exportName = ""
    @State private var showExport = false
    @State private var showImport = false
    @State private var note: String?

    var body: some View {
        ScrollView {
            GlassGroup(spacing: 10) {
                VStack(alignment: .leading, spacing: 12) {
                    SheetTitle(title: LS("存档"), subtitle: LS("每一局都有自己的存档，自动存档会留最近 3 份，坏了能往回退。"))
                    actions
                    if let note {
                        Text(LD(note)).font(.caption).glassText(GameColor.amber)
                            .padding(.horizontal, 12).padding(.vertical, 8).gameCapsule(tint: GameColor.amber.opacity(0.3))
                    }
                    if saves.isEmpty {
                        Text(LS("还没有存档。开一局，游戏会自动存。"))
                            .font(.callout).glassText(.white.opacity(0.75))
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading).gamePanel(22)
                    }
                    ForEach(saves) { m in card(m) }
                    Text(LS("存档只保存在这台设备上。想换手机或者留个备份，用「导出」存到「文件」里，再在新手机上「导入」。"))
                        .font(.caption).glassText(.white.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
        }
        .onAppear(perform: reload)
        .alert(LS("重命名存档"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(LS("名字"), text: $newName)
            Button(LS("取消"), role: .cancel) { renaming = nil }
            Button(LS("保存")) {
                if let m = renaming { SaveSlots.rename(m.id, to: newName) }
                renaming = nil
                reload()
            }
        }
        .confirmationDialog(deleting.map { LS("删除「{0}」？", $0.name) } ?? "", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button(LS("删除，连同自动备份"), role: .destructive) {
                if let m = deleting {
                    if m.id == game.activeSlotID { game.quitToMenu() }
                    SaveSlots.delete(m.id)
                }
                deleting = nil
                reload()
            }
            Button(LS("取消"), role: .cancel) { deleting = nil }
        } message: {
            Text(LS("删掉以后找不回来。想留着的话，先导出一份到「文件」。"))
        }
        .confirmationDialog(LS("回到较早的自动存档"), isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }), titleVisibility: .visible) {
            if let m = restoring {
                ForEach(Array(SaveSlots.backups(m.id).enumerated()), id: \.offset) { _, b in
                    Button(LS("第 {0} 天（{1}）", b.day, b.date.formatted(.dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN"))))) {
                        if m.id == game.activeSlotID { game.quitToMenu() }
                        note = SaveSlots.restore(m.id, backup: b.n) ? LS("已回到第 {0} 天，现在的进度留成了备份", b.day) : LS("这份备份读不出来")
                        restoring = nil
                        reload()
                    }
                }
            }
            Button(LS("取消"), role: .cancel) { restoring = nil }
        }
        .fileExporter(isPresented: $showExport, document: exportDoc, contentType: .json, defaultFilename: exportName) { r in
            switch r {
            case .success: note = LS("已导出到「文件」")
            case .failure(let e): note = LS("导出没成功：{0}", e.localizedDescription)
            }
        }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.json]) { r in
            switch r {
            case .success(let url):
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                do {
                    let d = try Data(contentsOf: url)
                    let m = try SaveSlots.importData(d)
                    note = LS("已导入「{0}」，第 {1} 天", m.name, m.day)
                } catch {
                    note = (error as? SaveError)?.errorDescription ?? LS("导入没成功：{0}", error.localizedDescription)
                }
                reload()
            case .failure(let e): note = LS("没能打开文件：{0}", e.localizedDescription)
            }
        }
    }

    private func reload() { saves = SaveSlots.list() }

    // MARK: 顶部按钮

    private var actions: some View {
        HStack(spacing: 8) {
            if game.engine != nil {
                pill(LS("另存一份"), "square.and.arrow.down.on.square", GameColor.mint) {
                    _ = game.saveCopy()
                    reload()
                }
            }
            pill(LS("导入"), "square.and.arrow.down", .cyan) { showImport = true }
            Spacer(minLength: 0)
        }
    }

    private func pill(_ t: String, _ sym: String, _ c: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(LD(t), systemImage: sym).font(.subheadline.weight(.semibold)).glassText(c)
                .padding(.horizontal, 14).padding(.vertical, 9).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: c.opacity(0.35), interactive: true)
    }

    // MARK: 一个存档

    private func card(_ m: SaveMeta) -> some View {
        let current = m.id == game.activeSlotID
        let thumb = UIImage(contentsOfFile: SaveSlots.thumbURL(m.id).path)
        let country = game.world.country(m.hq)?.name ?? m.hq
        let diff = game.cfg.difficulty(m.difficultyID).name
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Group {
                    if let thumb { Image(uiImage: thumb).resizable().scaledToFill() }
                    else { Rectangle().fill(.white.opacity(0.06)).overlay(Image(systemName: "map").glassText(.white.opacity(0.4))) }
                }
                .frame(width: 124, height: 62).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(LD(m.name)).font(.headline).lineLimit(1).glassText()
                    Text(LS("第 {0} 天 · 总部{1} · {2}", m.day, country, diff)).font(.caption).glassText(.white.opacity(0.75)).lineLimit(1)
                    Text(LD(m.updated.formatted(.dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN"))))).font(.caption2).monospacedDigit().glassText(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                chip(m.mode.name, m.mode == .spectator ? GameColor.amber : GameColor.purple)
                chip(m.kindName, .white)
                if current { chip(LS("正在玩"), GameColor.mint) }
                if m.finished { chip(m.won ? LS("已获胜") : LS("已结束"), m.won ? GameColor.mint : GameColor.coral) }
                Spacer(minLength: 0)
                Text(LS("{0} 条航线 · {1} 间安全屋", m.routes, m.houses)).font(.caption2).glassText(.white.opacity(0.6)).lineLimit(1)
            }
            HStack(spacing: 6) {
                if !m.finished && !current {
                    smallButton(LS("读档"), "play.fill", GameColor.mint) {
                        if game.load(slot: m.id) { onLoaded?(); dismiss() } else { note = LS("这个存档读不出来"); reload() }
                    }
                }
                smallButton(LS("改名"), "pencil", .white) { newName = m.name; renaming = m }
                smallButton(LS("复制"), "plus.square.on.square", .white) { _ = SaveSlots.duplicate(m.id); reload() }
                smallButton(LS("导出"), "square.and.arrow.up", .cyan) {
                    if current { game.save() }
                    do {
                        exportDoc = SaveFileDocument(data: try SaveSlots.exportData(m.id))
                        exportName = SaveSlots.exportFilename(m.id)
                        showExport = true
                    } catch { note = LS("导出没成功：{0}", error.localizedDescription) }
                }
                Menu {
                    if m.backups > 0 {
                        Button { restoring = m } label: { Label(LS("回到较早的自动存档"), systemImage: "clock.arrow.circlepath") }
                    }
                    Button(role: .destructive) { deleting = m } label: { Label(LS("删除"), systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").font(.subheadline.weight(.bold)).glassText()
                        .frame(width: 36, height: 32).contentShape(Capsule())
                }
                .gameCapsule(interactive: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .gamePanel(22, tint: current ? GameColor.mint.opacity(0.18) : nil)
    }

    private func chip(_ t: String, _ c: Color) -> some View {
        Text(LD(t)).font(.caption2.weight(.semibold)).glassText(c)
            .padding(.horizontal, 8).padding(.vertical, 3).gameCapsule(tint: c.opacity(0.2))
    }

    private func smallButton(_ t: String, _ sym: String, _ c: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(LD(t), systemImage: sym).font(.caption.weight(.semibold)).lineLimit(1).glassText(c)
                .padding(.horizontal, 10).frame(height: 32).contentShape(Capsule())
        }
        .buttonStyle(GlassPressStyle())
        .gameCapsule(tint: c == .white ? nil : c.opacity(0.3), interactive: true)
    }
}
