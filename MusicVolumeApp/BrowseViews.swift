import SwiftUI

// MARK: - 共用元件

struct SortMenu: View {
    @EnvironmentObject var sort: SortSettings
    var body: some View {
        Menu {
            Picker("排序方式", selection: $sort.option) {
                ForEach(SortOption.allCases) { Text($0.title).tag($0) }
            }
            Toggle("反向排列", isOn: $sort.reversed)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
    }
}

struct AddToPlaylistMenu: View {
    @EnvironmentObject var store: PlaylistStore
    let ids: [UInt64]
    var body: some View {
        Menu {
            ForEach(store.playlists) { pl in
                Button(pl.name) { store.add(ids, to: pl.id) }
            }
            Button { store.beginCreate(with: ids) } label: {
                Label("新增播放清單…", systemImage: "plus")
            }
        } label: {
            Label("加入播放清單", systemImage: "text.badge.plus")
        }
    }
}

struct PlayHeader: View {
    @EnvironmentObject var player: PlayerEngine
    let tracks: [Track]
    var body: some View {
        HStack(spacing: 12) {
            Button {
                player.play(tracks, startAt: 0, shuffle: false)
            } label: {
                Label("播放", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            Button {
                player.play(tracks, startAt: tracks.indices.randomElement() ?? 0, shuffle: true)
            } label: {
                Label("隨機播放", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .disabled(tracks.isEmpty)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

struct TrackRow: View {
    @EnvironmentObject var player: PlayerEngine
    let track: Track
    let queue: [Track]

    var body: some View {
        Button {
            player.play(queue, startAt: queue.firstIndex(of: track) ?? 0)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .foregroundStyle(player.current == track ? Color.accentColor : Color.primary)
                        .lineLimit(1)
                    Text("\(track.artist)・\(track.album)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Text(track.duration.mmss).font(.caption).foregroundStyle(.secondary)
            }
        }
        .contextMenu { AddToPlaylistMenu(ids: [track.id]) }
    }
}

struct GroupRow: View {
    let group: TrackGroup
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.name).lineLimit(1)
            Text(group.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

/// 一般曲目清單頁（播放 / 隨機 + 清單）
struct TrackListScreen: View {
    let title: String
    let tracks: [Track]
    var body: some View {
        VStack(spacing: 0) {
            PlayHeader(tracks: tracks)
            List(tracks) { TrackRow(track: $0, queue: tracks) }
                .listStyle(.plain)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                AddToPlaylistMenu(ids: tracks.map { $0.id }).labelStyle(.iconOnly)
            }
        }
    }
}

// MARK: - 曲目總覽

struct SongsView: View {
    @EnvironmentObject var library: LibraryService
    @EnvironmentObject var sort: SortSettings

    var body: some View {
        let sorted = sort.sort(library.tracks) { library.key($0) }
        NavigationStack {
            VStack(spacing: 0) {
                PlayHeader(tracks: sorted)
                if library.skippedCount > 0 {
                    Text("已略過 \(library.skippedCount) 首 DRM／雲端歌曲（無法獨立調整音量）")
                        .font(.caption2).foregroundStyle(.secondary).padding(.bottom, 4)
                }
                List(sorted) { TrackRow(track: $0, queue: sorted) }
                    .listStyle(.plain)
                    .refreshable { library.load() }
            }
            .navigationTitle("曲目總覽")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { SortMenu() } }
            .overlay {
                if library.tracks.isEmpty {
                    ContentUnavailableView("沒有可播放的歌曲",
                        systemImage: "music.note",
                        description: Text("請先把非 DRM 的歌曲同步或匯入到「音樂」App。"))
                }
            }
        }
        .playerBar()
    }
}

// MARK: - 藝人 / 專輯

struct GroupListView: View {
    @EnvironmentObject var library: LibraryService
    @EnvironmentObject var sort: SortSettings
    let title: String
    let groups: [TrackGroup]
    let isAlbum: Bool

    var body: some View {
        let sorted = sort.sort(groups) { library.key($0) }
        NavigationStack {
            List(sorted) { g in
                NavigationLink {
                    GroupDetail(group: g, isAlbum: isAlbum)
                } label: {
                    GroupRow(group: g)
                }
            }
            .navigationTitle(title)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { SortMenu() } }
        }
        .playerBar()
    }
}

struct ArtistsView: View {
    @EnvironmentObject var library: LibraryService
    var body: some View { GroupListView(title: "藝人", groups: library.artists, isAlbum: false) }
}

struct AlbumsView: View {
    @EnvironmentObject var library: LibraryService
    var body: some View { GroupListView(title: "專輯", groups: library.albums, isAlbum: true) }
}

struct GroupDetail: View {
    @EnvironmentObject var library: LibraryService
    @EnvironmentObject var sort: SortSettings
    let group: TrackGroup
    let isAlbum: Bool

    var body: some View {
        // 專輯固定依曲序；藝人頁套用排序設定
        let tracks = isAlbum ? group.tracks : sort.sort(group.tracks) { library.key($0) }
        VStack(spacing: 0) {
            PlayHeader(tracks: tracks)
            List(tracks) { TrackRow(track: $0, queue: tracks) }
                .listStyle(.plain)
        }
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack {
                    if !isAlbum { SortMenu() }
                    AddToPlaylistMenu(ids: tracks.map { $0.id }).labelStyle(.iconOnly)
                }
            }
        }
    }
}

// MARK: - 搜尋

struct SearchView: View {
    @EnvironmentObject var library: LibraryService
    @State private var query = ""

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let artists: [TrackGroup] = q.isEmpty ? [] :
            library.artists.filter { $0.name.localizedCaseInsensitiveContains(q) }
        let albums: [TrackGroup] = q.isEmpty ? [] :
            library.albums.filter { $0.name.localizedCaseInsensitiveContains(q) || $0.subtitle.localizedCaseInsensitiveContains(q) }
        let songs: [Track] = q.isEmpty ? [] :
            library.tracks.filter {
                $0.title.localizedCaseInsensitiveContains(q) ||
                $0.artist.localizedCaseInsensitiveContains(q) ||
                $0.album.localizedCaseInsensitiveContains(q)
            }

        NavigationStack {
            List {
                if q.isEmpty {
                    Text("輸入歌名、藝人或專輯名稱").foregroundStyle(.secondary)
                } else if artists.isEmpty && albums.isEmpty && songs.isEmpty {
                    ContentUnavailableView.search(text: q)
                }
                if !artists.isEmpty {
                    Section("藝人") {
                        ForEach(artists) { g in
                            NavigationLink { GroupDetail(group: g, isAlbum: false) } label: { GroupRow(group: g) }
                        }
                    }
                }
                if !albums.isEmpty {
                    Section("專輯") {
                        ForEach(albums) { g in
                            NavigationLink { GroupDetail(group: g, isAlbum: true) } label: { GroupRow(group: g) }
                        }
                    }
                }
                if !songs.isEmpty {
                    Section("曲目") {
                        ForEach(songs) { TrackRow(track: $0, queue: songs) }
                    }
                }
            }
            .searchable(text: $query, prompt: "搜尋歌曲、藝人、專輯")
            .navigationTitle("搜尋")
        }
        .playerBar()
    }
}
