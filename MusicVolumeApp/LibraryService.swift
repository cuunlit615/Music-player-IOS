import MediaPlayer

@MainActor
final class LibraryService: ObservableObject {
    @Published var status = MPMediaLibrary.authorizationStatus()
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var artists: [TrackGroup] = []
    @Published private(set) var albums: [TrackGroup] = []
    @Published private(set) var libraryPlaylists: [LibraryPlaylist] = []
    @Published private(set) var skippedCount = 0
    /// 本 App 內記錄的最近播放時間（補足系統的 lastPlayedDate）
    @Published private(set) var playedAt: [UInt64: Date] = [:]

    private(set) var trackByID: [UInt64: Track] = [:]
    private let playedKey = "library.playedAt"

    init() {
        if let raw = UserDefaults.standard.dictionary(forKey: playedKey) as? [String: Double] {
            for (k, v) in raw {
                if let id = UInt64(k) { playedAt[id] = Date(timeIntervalSince1970: v) }
            }
        }
    }

    func requestAndLoad() async {
        let s = await withCheckedContinuation { cont in
            MPMediaLibrary.requestAuthorization { cont.resume(returning: $0) }
        }
        status = s
        if s == .authorized { load() }
    }

    func load() {
        let items = MPMediaQuery.songs().items ?? []
        var list: [Track] = []
        for item in items {
            // DRM（Apple Music 訂閱）或雲端歌曲取不到 assetURL，直接略過
            guard !item.hasProtectedAsset, let url = item.assetURL else { continue }
            list.append(Track(
                id: item.persistentID,
                title: item.title ?? "未知曲目",
                artist: item.artist ?? "未知藝人",
                album: item.albumTitle ?? "未知專輯",
                albumArtist: item.albumArtist ?? item.artist ?? "未知藝人",
                url: url,
                duration: item.playbackDuration,
                discNumber: item.discNumber,
                trackNumber: item.albumTrackNumber,
                dateAdded: item.dateAdded,
                lastPlayed: item.lastPlayedDate ?? .distantPast,
                artwork: item.artwork))
        }
        skippedCount = items.count - list.count
        tracks = list
        trackByID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })

        artists = Dictionary(grouping: list, by: { $0.artist }).map { name, ts -> TrackGroup in
            TrackGroup(id: "artist:" + name, name: name, subtitle: "\(ts.count) 首", tracks: ts)
        }

        albums = Dictionary(grouping: list, by: { $0.album + "\u{1}" + $0.albumArtist }).map { key, ts -> TrackGroup in
            let ordered = ts.sorted { ($0.discNumber, $0.trackNumber) < ($1.discNumber, $1.trackNumber) }
            return TrackGroup(id: "album:" + key,
                              name: ordered[0].album,
                              subtitle: ordered[0].albumArtist + "・\(ordered.count) 首",
                              tracks: ordered)
        }

        let lists = MPMediaQuery.playlists().collections as? [MPMediaPlaylist] ?? []
        libraryPlaylists = lists.map { pl -> LibraryPlaylist in
            let ts = pl.items.compactMap { self.trackByID[$0.persistentID] }
            return LibraryPlaylist(id: pl.persistentID,
                                   name: pl.name ?? "未命名清單",
                                   tracks: ts,
                                   skipped: pl.items.count - ts.count)
        }
    }

    // MARK: 使用紀錄

    func markPlayed(_ t: Track) {
        playedAt[t.id] = Date()
        let raw = Dictionary(uniqueKeysWithValues: playedAt.map { (String($0.key), $0.value.timeIntervalSince1970) })
        UserDefaults.standard.set(raw, forKey: playedKey)
    }

    func recentDate(_ t: Track) -> Date {
        max(playedAt[t.id] ?? .distantPast, t.lastPlayed)
    }

    // MARK: 排序鍵

    func key(_ t: Track) -> SortKey {
        SortKey(name: t.title, created: t.dateAdded, recent: recentDate(t))
    }

    func key(_ g: TrackGroup) -> SortKey {
        SortKey(name: g.name,
                created: g.tracks.map { $0.dateAdded }.min() ?? .distantPast,
                recent: g.tracks.map { recentDate($0) }.max() ?? .distantPast)
    }

    func key(_ pl: LibraryPlaylist) -> SortKey {
        SortKey(name: pl.name,
                created: pl.tracks.map { $0.dateAdded }.min() ?? .distantPast,
                recent: pl.tracks.map { recentDate($0) }.max() ?? .distantPast)
    }

    func key(_ pl: UserPlaylist) -> SortKey {
        let ts = pl.trackIDs.compactMap { trackByID[$0] }
        return SortKey(name: pl.name, created: pl.createdAt,
                       recent: ts.map { recentDate($0) }.max() ?? .distantPast)
    }
}
