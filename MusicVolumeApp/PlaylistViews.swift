import SwiftUI

struct PlaylistsView: View {
    @EnvironmentObject var library: LibraryService
    @EnvironmentObject var store: PlaylistStore
    @EnvironmentObject var sort: SortSettings

    var body: some View {
        let mine = sort.sort(store.playlists) { library.key($0) }
        let lib = sort.sort(library.libraryPlaylists) { library.key($0) }

        NavigationStack {
            List {
                Section("我的播放清單") {
                    if mine.isEmpty {
                        Text("尚未建立播放清單，點右上角 ＋ 新增").foregroundStyle(.secondary)
                    }
                    ForEach(mine) { pl in
                        NavigationLink {
                            UserPlaylistDetail(playlistID: pl.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pl.name)
                                Text("\(pl.trackIDs.count) 首").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("刪除", role: .destructive) { store.delete(pl.id) }
                        }
                    }
                }
                Section("音樂資料庫播放清單（唯讀）") {
                    ForEach(lib) { pl in
                        NavigationLink {
                            TrackListScreen(title: pl.name, tracks: pl.tracks)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pl.name)
                                Text("可播放 \(pl.tracks.count) 首" + (pl.skipped > 0 ? "・略過 \(pl.skipped) 首" : ""))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .contextMenu {
                            Button {
                                store.create(name: pl.name, ids: pl.tracks.map { $0.id })
                            } label: {
                                Label("複製為可編輯清單", systemImage: "doc.on.doc")
                            }
                        }
                    }
                }
            }
            .navigationTitle("播放清單")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    SortMenu()
                    Button { store.beginCreate() } label: { Image(systemName: "plus") }
                }
            }
        }
        .playerBar()
    }
}

struct UserPlaylistDetail: View {
    @EnvironmentObject var library: LibraryService
    @EnvironmentObject var store: PlaylistStore
    let playlistID: UUID

    @State private var showPicker = false
    @State private var showRename = false
    @State private var name = ""

    var body: some View {
        if let pl = store.playlist(playlistID) {
            content(pl)
        } else {
            ContentUnavailableView("此播放清單已刪除", systemImage: "trash")
        }
    }

    private func content(_ pl: UserPlaylist) -> some View {
        let tracks = pl.trackIDs.compactMap { library.trackByID[$0] }
        return VStack(spacing: 0) {
            PlayHeader(tracks: tracks)
            List {
                ForEach(tracks) { TrackRow(track: $0, queue: tracks) }
                    .onDelete { offsets in
                        for i in offsets { store.remove(tracks[i].id, from: pl.id) }
                    }
                    .onMove { from, to in
                        var ids = tracks.map { $0.id }
                        ids.move(fromOffsets: from, toOffset: to)
                        store.setResolvedOrder(pl.id, ordered: ids) { library.trackByID[$0] != nil }
                    }
            }
            .listStyle(.plain)
            .overlay {
                if tracks.isEmpty {
                    ContentUnavailableView("清單是空的", systemImage: "music.note.list",
                        description: Text("點右上角 ⋯ →「加入歌曲」。"))
                }
            }
        }
        .navigationTitle(pl.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                EditButton()
                Menu {
                    Button { showPicker = true } label: { Label("加入歌曲", systemImage: "plus") }
                    Button { name = pl.name; showRename = true } label: { Label("重新命名", systemImage: "pencil") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            SongPicker(excluded: Set(pl.trackIDs)) { ids in store.add(ids, to: pl.id) }
        }
        .alert("重新命名", isPresented: $showRename) {
            TextField("名稱", text: $name)
            Button("儲存") { store.rename(pl.id, to: name) }
            Button("取消", role: .cancel) {}
        }
    }
}

/// 多選加入歌曲
struct SongPicker: View {
    @EnvironmentObject var library: LibraryService
    @Environment(\.dismiss) private var dismiss
    let excluded: Set<UInt64>
    let onDone: ([UInt64]) -> Void

    @State private var selection = Set<UInt64>()
    @State private var query = ""

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = library.tracks
            .filter { t in
                !excluded.contains(t.id) &&
                (q.isEmpty ||
                 t.title.localizedCaseInsensitiveContains(q) ||
                 t.artist.localizedCaseInsensitiveContains(q) ||
                 t.album.localizedCaseInsensitiveContains(q))
            }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

        NavigationStack {
            List(list, selection: $selection) { t in
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.title).lineLimit(1)
                    Text(t.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .environment(\.editMode, .constant(.active))
            .searchable(text: $query, prompt: "搜尋歌曲")
            .navigationTitle("加入歌曲")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加入 (\(selection.count))") {
                        let ids = library.tracks.filter { selection.contains($0.id) }.map { $0.id }
                        onDone(ids)
                        dismiss()
                    }
                    .disabled(selection.isEmpty)
                }
            }
        }
    }
}
