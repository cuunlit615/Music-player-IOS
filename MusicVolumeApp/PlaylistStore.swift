import Foundation

/// 本 App 自建播放清單（存在 UserDefaults，不會寫回「音樂」App）
@MainActor
final class PlaylistStore: ObservableObject {
    @Published private(set) var playlists: [UserPlaylist] = []
    /// 控制「新增播放清單」輸入框
    @Published var isNaming = false
    private(set) var pendingIDs: [UInt64] = []

    private let key = "user.playlists"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([UserPlaylist].self, from: data) {
            playlists = list
        }
    }

    func playlist(_ id: UUID) -> UserPlaylist? { playlists.first { $0.id == id } }

    /// 跳出命名輸入框；建立後會一併加入 ids
    func beginCreate(with ids: [UInt64] = []) {
        pendingIDs = ids
        isNaming = true
    }

    @discardableResult
    func create(name: String, ids: [UInt64] = []) -> UUID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var unique: [UInt64] = []
        for id in ids where !unique.contains(id) { unique.append(id) }
        let pl = UserPlaylist(name: trimmed.isEmpty ? "新播放清單" : trimmed, trackIDs: unique)
        playlists.append(pl)
        save()
        return pl.id
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update(id) { $0.name = trimmed }
    }

    func delete(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func add(_ ids: [UInt64], to id: UUID) {
        update(id) { pl in
            for t in ids where !pl.trackIDs.contains(t) { pl.trackIDs.append(t) }
        }
    }

    func remove(_ trackID: UInt64, from id: UUID) {
        update(id) { $0.trackIDs.removeAll { $0 == trackID } }
    }

    /// 重新排序（只動「目前找得到的歌曲」，找不到的 ID 保留在最後）
    func setResolvedOrder(_ id: UUID, ordered: [UInt64], isKnown: (UInt64) -> Bool) {
        update(id) { pl in
            let missing = pl.trackIDs.filter { !isKnown($0) }
            pl.trackIDs = ordered + missing
        }
    }

    private func update(_ id: UUID, _ body: (inout UserPlaylist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        body(&playlists[i])
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(playlists) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
