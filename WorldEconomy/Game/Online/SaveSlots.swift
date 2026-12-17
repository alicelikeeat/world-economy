import Foundation

// MARK: - 存档位（1.8）
// 每一局一个存档位，放在 Application Support/DarkCurrent/saves/<id>/ 里：
//   meta.json      列表里显示的信息（名字、天数、总部、模式……），不用读整个存档
//   state.save     当前存档（LZFSE 压缩的 JSON，以后建国、太空篇数据再多也存得下）
//   state.1.save   上一次自动存档
//   state.2.save   再上一次自动存档     → 当前存档读不出来时依次回退
//   thumb.jpg      缩略图
// 正在玩的那一局叫「当前存档位」，自动存档写进它；「另存一份」会复制出一个手动存档位。

enum SaveMode: String, Codable {
    case normal, endless, spectator, weekly

    var name: String {
        switch self {
        case .normal: return LS("普通")
        case .endless: return LS("无限")
        case .spectator: return LS("AI 旁观")
        case .weekly: return LS("每周挑战")
        }
    }

    static func of(_ s: GameState) -> SaveMode {
        if s.isSpectator { return .spectator }
        if s.weekly != nil { return .weekly }
        if s.isEndless { return .endless }
        return .normal
    }
}

struct SaveMeta: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case auto, manual, imported }

    var id: String
    var name: String
    var kind: Kind
    var created: Date
    var updated: Date
    var day: Int
    var hq: String
    var mode: SaveMode
    var difficultyID: String
    var cash: Double
    var routes: Int
    var houses: Int
    var finished: Bool
    var won: Bool
    var version: Int
    var bytes: Int
    var backups: Int
    var appVersion: String

    var kindName: String {
        switch kind {
        case .auto: return LS("自动存档")
        case .manual: return LS("手动存档")
        case .imported: return LS("导入的存档")
        }
    }
}

/// 导出到「文件」里的存档备份
struct SaveExport: Codable {
    var format = "darkcurrent-save"
    var formatVersion = 1
    var exportedAt: Date
    var meta: SaveMeta
    var save: GameSave
}

enum SaveError: LocalizedError {
    case notFound, corrupt, wrongFormat, tooNew
    var errorDescription: String? {
        switch self {
        case .notFound: return LS("找不到这个存档")
        case .corrupt: return LS("这个存档读不出来")
        case .wrongFormat: return LS("这不是《暗流》的存档文件")
        case .tooNew: return LS("这个存档来自更新版本的《暗流》，先把 app 更新到最新")
        }
    }
}

enum SaveSlots {
    static let backupCount = 2
    private static let activeKey = "darkcurrent.activeSlot"

    /// 生成缩略图（界面层设置；没设置就不生成）
    @MainActor static var thumbnailer: ((GameState) -> Data?)?

    // MARK: 路径

    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("DarkCurrent/saves", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static func dir(_ id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }
    private static func stateURL(_ id: String, _ n: Int) -> URL {
        dir(id).appendingPathComponent(n == 0 ? "state.save" : "state.\(n).save")
    }
    private static func metaURL(_ id: String) -> URL { dir(id).appendingPathComponent("meta.json") }
    static func thumbURL(_ id: String) -> URL { dir(id).appendingPathComponent("thumb.jpg") }

    static var activeID: String? {
        get { UserDefaults.standard.string(forKey: activeKey) }
        set { UserDefaults.standard.set(newValue, forKey: activeKey) }
    }

    private static var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    // MARK: 编码

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func pack(_ s: GameState) -> Data? {
        let file = GameSave(version: GameState.currentVersion, savedAt: Date(), state: s)
        guard let json = try? JSONEncoder().encode(file) else { return nil }
        return (try? (json as NSData).compressed(using: .lzfse) as Data) ?? json
    }

    /// 压缩和没压缩的都认（旧存档和导入的文件是普通 JSON）
    static func unpack(_ data: Data) -> GameState? {
        if data.first == UInt8(ascii: "{") { return GameSave.migrate(data) }
        guard let json = try? (data as NSData).decompressed(using: .lzfse) as Data else { return nil }
        return GameSave.migrate(json)
    }

    // MARK: 列表

    static func list() -> [SaveMeta] {
        let ids = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return ids.compactMap { meta($0) }.sorted { $0.updated > $1.updated }
    }

    static func meta(_ id: String) -> SaveMeta? {
        guard let d = try? Data(contentsOf: metaURL(id)) else { return nil }
        return try? decoder.decode(SaveMeta.self, from: d)
    }

    private static func writeMeta(_ m: SaveMeta) {
        if let d = try? encoder.encode(m) { try? d.write(to: metaURL(m.id), options: .atomic) }
    }

    static func defaultName(_ s: GameState) -> String {
        let country = WorldData.shared.country(s.hq)?.name ?? s.hq
        return "\(country) · \(SaveMode.of(s).name)"
    }

    private static func describe(_ s: GameState, into m: inout SaveMeta, bytes: Int) {
        m.updated = Date()
        m.day = s.dayInt
        m.hq = s.hq
        m.mode = SaveMode.of(s)
        m.difficultyID = s.difficultyID
        m.cash = s.cash
        m.routes = s.routes.count
        m.houses = s.safehouses.count
        m.finished = s.outcome.isOver
        m.won = s.outcome == .won
        m.version = GameState.currentVersion
        m.bytes = bytes
        m.appVersion = appVersion
        m.backups = (1...backupCount).filter { FileManager.default.fileExists(atPath: stateURL(m.id, $0).path) }.count
    }

    // MARK: 写

    /// 新建一个存档位
    @MainActor @discardableResult
    static func create(_ s: GameState, name: String? = nil, kind: SaveMeta.Kind) -> SaveMeta? {
        let id = UUID().uuidString
        try? FileManager.default.createDirectory(at: dir(id), withIntermediateDirectories: true)
        guard let data = pack(s), (try? data.write(to: stateURL(id, 0), options: .atomic)) != nil else { return nil }
        var m = SaveMeta(id: id, name: name ?? defaultName(s), kind: kind, created: Date(), updated: Date(), day: 0, hq: s.hq,
                         mode: .normal, difficultyID: s.difficultyID, cash: 0, routes: 0, houses: 0, finished: false, won: false,
                         version: GameState.currentVersion, bytes: data.count, backups: 0, appVersion: appVersion)
        describe(s, into: &m, bytes: data.count)
        writeMeta(m)
        writeThumb(s, id)
        return m
    }

    /// 存进已有的存档位：先把旧的挪成备份（state.save → state.1.save → state.2.save）
    @MainActor
    static func write(_ s: GameState, to id: String) {
        guard var m = meta(id) else {
            if let n = create(s, kind: .auto) { activeID = n.id }
            return
        }
        guard let data = pack(s) else { return }
        let fm = FileManager.default
        // 当前存档能读出来才轮换，免得把坏档当成备份、挤掉好的
        if let cur = try? Data(contentsOf: stateURL(id, 0)), unpack(cur) != nil {
            try? fm.removeItem(at: stateURL(id, backupCount))
            for n in stride(from: backupCount - 1, through: 0, by: -1) {
                if fm.fileExists(atPath: stateURL(id, n).path) { try? fm.moveItem(at: stateURL(id, n), to: stateURL(id, n + 1)) }
            }
        }
        guard (try? data.write(to: stateURL(id, 0), options: .atomic)) != nil else { return }
        describe(s, into: &m, bytes: data.count)
        writeMeta(m)
        writeThumb(s, id)
    }

    @MainActor
    private static func writeThumb(_ s: GameState, _ id: String) {
        guard let t = thumbnailer?(s) else { return }
        try? t.write(to: thumbURL(id), options: .atomic)
    }

    // MARK: 读

    /// 读一个存档位。当前存档坏了就依次回退到上一次、再上一次的自动存档；usedBackup 是用了第几个备份
    static func read(_ id: String) -> (state: GameState, usedBackup: Int)? {
        for n in 0...backupCount {
            if let d = try? Data(contentsOf: stateURL(id, n)), let s = unpack(d) { return (s, n) }
        }
        return nil
    }

    /// 某个备份里的天数（「回到较早的自动存档」时显示）
    static func backups(_ id: String) -> [(n: Int, day: Int, date: Date)] {
        (1...backupCount).compactMap { n in
            let u = stateURL(id, n)
            guard let d = try? Data(contentsOf: u), let s = unpack(d) else { return nil }
            let date = (try? FileManager.default.attributesOfItem(atPath: u.path)[.modificationDate] as? Date) ?? Date()
            return (n, s.dayInt, date)
        }
    }

    /// 用第 n 个备份替换当前存档（当前的那份变成第 1 个备份，不会丢）
    @MainActor
    static func restore(_ id: String, backup n: Int) -> Bool {
        guard let d = try? Data(contentsOf: stateURL(id, n)), let s = unpack(d) else { return false }
        write(s, to: id)
        return true
    }

    // MARK: 管理

    static func rename(_ id: String, to name: String) {
        guard var m = meta(id) else { return }
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        m.name = t.isEmpty ? m.name : String(t.prefix(40))
        writeMeta(m)
    }

    @MainActor @discardableResult
    static func duplicate(_ id: String) -> SaveMeta? {
        guard let s = read(id)?.state, let m = meta(id) else { return nil }
        let copy = create(s, name: LS("{0} 副本", m.name), kind: .manual)
        if let copy, let t = try? Data(contentsOf: thumbURL(id)) { try? t.write(to: thumbURL(copy.id)) }
        return copy
    }

    static func delete(_ id: String) {
        try? FileManager.default.removeItem(at: dir(id))
        if activeID == id { activeID = nil }
    }

    // MARK: 导出 / 导入

    static func exportData(_ id: String) throws -> Data {
        guard let m = meta(id), let s = read(id)?.state else { throw SaveError.notFound }
        let file = SaveExport(exportedAt: Date(), meta: m, save: GameSave(version: GameState.currentVersion, savedAt: m.updated, state: s))
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return try e.encode(file)
    }

    static func exportFilename(_ id: String) -> String {
        let m = meta(id)
        let name = (m?.name ?? LS("存档")).replacingOccurrences(of: "/", with: "-")
        return LS("暗流存档-{0}-第{1}天", name, m?.day ?? 0)
    }

    @MainActor
    static func importData(_ data: Data) throws -> SaveMeta {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        // 先看看是不是导出的备份
        if let probe = try? JSONSerialization.jsonObject(with: data) as? [String: Any], probe["format"] as? String == "darkcurrent-save" {
            if let v = (probe["save"] as? [String: Any])?["version"] as? Int, v > GameState.currentVersion { throw SaveError.tooNew }
            guard let file = try? d.decode(SaveExport.self, from: data),
                  let raw = try? JSONEncoder().encode(file.save), let s = GameSave.migrate(raw) else { throw SaveError.corrupt }
            guard let m = create(s, name: file.meta.name, kind: .imported) else { throw SaveError.corrupt }
            return m
        }
        // 也认旧版本的 save.json
        if let s = GameSave.migrate(data), let m = create(s, kind: .imported) { return m }
        throw SaveError.wrongFormat
    }

    // MARK: 旧存档

    @MainActor private static var legacyChecked = false
    @MainActor static func migrateLegacyOnce() {
        guard !legacyChecked else { return }
        legacyChecked = true
        migrateLegacy()
    }

    /// 1.7 以前只有一个 save.json：第一次打开 1.8 时搬进存档位
    @MainActor
    static func migrateLegacy() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let old = base.appendingPathComponent("DarkCurrent/save.json")
        guard FileManager.default.fileExists(atPath: old.path) else { return }
        if let d = try? Data(contentsOf: old), let s = GameSave.migrate(d), let m = create(s, kind: .auto), !s.outcome.isOver {
            activeID = m.id
        }
        try? FileManager.default.moveItem(at: old, to: base.appendingPathComponent("DarkCurrent/save.legacy.json"))
    }
}
