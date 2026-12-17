import Foundation

// MARK: - 存档、每周挑战、排行榜、云服务
// 全部先离线可用：排行榜和存档只记在本机。
// CloudService 是联网功能的接口，以后接上服务器（比如 Supabase 或 Cloudflare Workers）
// 只需要换一个实现，游戏其他部分不用改。

/// 正在玩的这一局的存取（1.8 起底下是多存档位，见 SaveSlots）
@MainActor
enum SaveStore {
    /// 自动存档：写进当前存档位，没有就新建一个
    static func save(_ s: GameState) {
        SaveSlots.migrateLegacyOnce()
        if let id = SaveSlots.activeID, SaveSlots.meta(id) != nil {
            SaveSlots.write(s, to: id)
        } else if let m = SaveSlots.create(s, kind: .auto) {
            SaveSlots.activeID = m.id
        }
    }

    /// 开新的一局：新建存档位并设成当前
    static func startNew(_ s: GameState) {
        SaveSlots.migrateLegacyOnce()
        if let m = SaveSlots.create(s, kind: .auto) { SaveSlots.activeID = m.id }
    }

    /// 读当前存档位。usedBackup > 0 表示当前存档坏了，回退到了较早的自动存档
    static func loadActive() -> (state: GameState, usedBackup: Int)? {
        SaveSlots.migrateLegacyOnce()
        guard let id = SaveSlots.activeID else { return nil }
        return SaveSlots.read(id)
    }

    static func load() -> GameState? { loadActive()?.state }

    static var hasSave: Bool {
        guard let s = load() else { return false }
        return !s.outcome.isOver
    }

    /// 一局结束：存下最后的样子（留在存档列表里），不再是「当前」
    static func finish(_ s: GameState) {
        if let id = SaveSlots.activeID { SaveSlots.write(s, to: id) }
        SaveSlots.activeID = nil
    }

    static func clear() { SaveSlots.activeID = nil }
}

struct WeeklyChallenge: Hashable {
    let id: String        // 2026-W51
    let seed: UInt64
    let hq: String
    let difficultyID = "normal"

    /// 每周挑战的候选总部：港口大国，开局难度差不多
    static let candidates = ["CHN", "SGP", "NLD", "ARE", "USA", "BRA", "IND", "TUR", "DEU", "JPN", "MEX", "ZAF", "NGA", "VNM", "GBR", "KOR"]

    static func current(_ date: Date = Date()) -> WeeklyChallenge {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let week = cal.component(.weekOfYear, from: date)
        let year = cal.component(.yearForWeekOfYear, from: date)
        let id = String(format: "%04d-W%02d", year, week)
        var rng = SeededRNG(seed: UInt64(year * 100 + week) &* 2654435761)
        let hq = candidates[rng.int(candidates.count)]
        return WeeklyChallenge(id: id, seed: rng.next(), hq: hq)
    }

    var title: String {
        let parts = id.split(separator: "-")
        return parts.count == 2 ? LS("{0} 年第 {1} 周", parts[0], parts[1].dropFirst()) : id
    }
}

struct ScoreEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var week: String?
    var player: String
    var score: Int
    var stars: Int
    var days: Int
    var won: Bool
    var hq: String
    var date: Date
}

protocol CloudService {
    var isOnline: Bool { get }
    var statusText: String { get }
    func submit(_ entry: ScoreEntry) async
    func leaderboard(week: String?) async -> [ScoreEntry]
    func uploadSave(_ state: GameState) async -> Bool
    func downloadSave() async -> GameState?
}

/// 默认实现：没有配置服务器时，成绩和存档只记在本机
final class OfflineCloud: CloudService {
    static let shared = OfflineCloud()
    private let key = "darkcurrent.scores"

    var isOnline: Bool { false }
    var statusText: String { LS("离线模式：排行榜只记本机成绩，存档保存在这台设备上") }

    private func all() -> [ScoreEntry] {
        guard let d = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([ScoreEntry].self, from: d) else { return [] }
        return list
    }

    func submit(_ entry: ScoreEntry) async {
        var list = all()
        list.append(entry)
        list.sort { $0.score > $1.score }
        if list.count > 100 { list = Array(list.prefix(100)) }
        if let d = try? JSONEncoder().encode(list) { UserDefaults.standard.set(d, forKey: key) }
    }

    func leaderboard(week: String?) async -> [ScoreEntry] {
        let list = all()
        guard let week else { return Array(list.prefix(20)) }
        return Array(list.filter { $0.week == week }.prefix(20))
    }

    func uploadSave(_ state: GameState) async -> Bool { await MainActor.run { SaveStore.save(state) }; return true }
    func downloadSave() async -> GameState? { await MainActor.run { SaveStore.load() } }
}
