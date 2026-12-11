import SwiftUI
import MediaPlayer

@main
struct MusicVolumeApp: App {
    @StateObject private var library = LibraryService()
    @StateObject private var player = PlayerEngine()
    @StateObject private var volume = VolumeController()
    @StateObject private var playlists = PlaylistStore()
    @StateObject private var sort = SortSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .environmentObject(volume)
                .environmentObject(playlists)
                .environmentObject(sort)
                .onAppear { player.attach(volume) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var library: LibraryService
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var store: PlaylistStore
    @State private var newName = ""

    var body: some View {
        Group {
            switch library.status {
            case .authorized:
                tabs
            case .notDetermined:
                ProgressView()
            default:
                ContentUnavailableView("無法存取音樂資料庫",
                    systemImage: "lock",
                    description: Text("請到「設定」允許本 App 存取媒體資料庫。"))
            }
        }
        .task { await library.requestAndLoad() }
        .onChange(of: player.playToken) { _, _ in
            if let t = player.current { library.markPlayed(t) }
        }
        .alert("新增播放清單", isPresented: $store.isNaming) {
            TextField("名稱", text: $newName)
            Button("建立") {
                store.create(name: newName, ids: store.pendingIDs)
                newName = ""
            }
            Button("取消", role: .cancel) { newName = "" }
        }
    }

    private var tabs: some View {
        TabView {
            SongsView().tabItem { Label("曲目", systemImage: "music.note") }
            ArtistsView().tabItem { Label("藝人", systemImage: "music.mic") }
            AlbumsView().tabItem { Label("專輯", systemImage: "square.stack") }
            PlaylistsView().tabItem { Label("播放清單", systemImage: "music.note.list") }
            SearchView().tabItem { Label("搜尋", systemImage: "magnifyingglass") }
        }
    }
}
