import Foundation
import MediaPlayer

// MARK: - 資料模型

struct Track: Identifiable, Hashable {
    let id: UInt64                 // MPMediaItem.persistentID
    let title: String
    let artist: String
    let album: String
    let albumArtist: String
    let url: URL
    let duration: TimeInterval
    let discNumber: Int
    let trackNumber: Int
    let dateAdded: Date
    let lastPlayed: Date
    let artwork: MPMediaItemArtwork?

    static func == (l: Track, r: Track) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// 藝人 / 專輯分組
struct TrackGroup: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let tracks: [Track]
}

/// 「音樂」App 資料庫中的播放清單（唯讀）
struct LibraryPlaylist: Identifiable {
    let id: UInt64
    let name: String
    let tracks: [Track]
    let skipped: Int
}

/// 本 App 自建、可編輯的播放清單
struct UserPlaylist: Identifiable, Codable {
    var id = UUID()
    var name: String
    var trackIDs: [UInt64]
    var createdAt = Date()
}

// MARK: - 排序

enum SortOption: String, CaseIterable, Identifiable {
    case recent, created, alphabetical
    var id: String { rawValue }
    var title: String {
        switch self {
        case .recent: return "近期使用"
        case .created: return "建立順序"
        case .alphabetical: return "字母排序"
        }
    }
}

struct SortKey {
    let name: String
    let created: Date
    let recent: Date
}

/// 排序設定（全 App 共用，會保存）
/// 近期使用：最近的在前　建立順序：先加入的在前　字母排序：A→Z（依系統語系）
final class SortSettings: ObservableObject {
    @Published var option: SortOption {
        didSet { UserDefaults.standard.set(option.rawValue, forKey: "sort.option") }
    }
    @Published var reversed: Bool {
        didSet { UserDefaults.standard.set(reversed, forKey: "sort.reversed") }
    }

    init() {
        let d = UserDefaults.standard
        option = SortOption(rawValue: d.string(forKey: "sort.option") ?? "") ?? .alphabetical
        reversed = d.bool(forKey: "sort.reversed")
    }

    func sort<T>(_ items: [T], key: (T) -> SortKey) -> [T] {
        let keyed = items.map { ($0, key($0)) }
        let sorted: [(T, SortKey)]
        switch option {
        case .alphabetical:
            sorted = keyed.sorted { $0.1.name.localizedStandardCompare($1.1.name) == .orderedAscending }
        case .created:
            sorted = keyed.sorted { $0.1.created < $1.1.created }
        case .recent:
            sorted = keyed.sorted { $0.1.recent > $1.1.recent }
        }
        let result = sorted.map { $0.0 }
        return reversed ? Array(result.reversed()) : result
    }
}

extension TimeInterval {
    var mmss: String {
        guard isFinite, self >= 0 else { return "0:00" }
        let s = Int(self)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
