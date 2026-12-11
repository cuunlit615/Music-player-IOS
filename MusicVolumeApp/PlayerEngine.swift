import AVFoundation
import MediaPlayer
import Combine

enum RepeatMode: Int {
    case off, all, one
    var next: RepeatMode { RepeatMode(rawValue: (rawValue + 1) % 3) ?? .off }
    var icon: String { self == .one ? "repeat.1" : "repeat" }
}

final class PlayerEngine: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var shuffle: Bool
    @Published private(set) var repeatMode: RepeatMode
    /// 每次開始播放一首歌就 +1，用來通知外部記錄「近期使用」
    @Published private(set) var playToken = 0

    /// 播放位置不做成 @Published（避免整個 App 每 0.5 秒重繪），畫面用 TimelineView 輪詢
    var position: TimeInterval { player?.currentTime ?? 0 }

    private var tracks: [Track] = []
    private var order: [Int] = []      // 實際播放順序（tracks 的索引）
    private var cursor = 0             // 目前在 order 中的位置
    private var player: AVAudioPlayer?
    private var gain: Float = 1
    private var failStreak = 0
    private var volumeBag = Set<AnyCancellable>()
    private var bag = Set<AnyCancellable>()

    override init() {
        let d = UserDefaults.standard
        shuffle = d.bool(forKey: "player.shuffle")
        repeatMode = RepeatMode(rawValue: d.integer(forKey: "player.repeat")) ?? .off
        super.init()
        setupRemoteCommands()
        observeSession()
    }

    /// 綁定音量控制器：增益改變時即時套用
    func attach(_ volume: VolumeController) {
        volumeBag.removeAll()
        volume.$appGain
            .sink { [weak self] g in
                self?.gain = g
                self?.player?.volume = g
            }
            .store(in: &volumeBag)
    }

    // MARK: 播放控制

    func play(_ list: [Track], startAt i: Int, shuffle s: Bool? = nil) {
        guard list.indices.contains(i) else { return }
        tracks = list
        if let s { setShuffle(s) }
        order = Array(list.indices)
        cursor = i
        if shuffle { rebuildOrder() }   // 目前這首排第一，其餘隨機
        failStreak = 0
        load(cursor: cursor)
    }

    func toggle() { isPlaying ? pause() : resume() }

    func resume() {
        guard let p = player else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        p.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func next() { advance(auto: false) }

    func previous() {
        guard !order.isEmpty else { return }
        if position > 3 { seek(to: 0); return }
        load(cursor: cursor > 0 ? cursor - 1 : order.count - 1)
    }

    func seek(to t: TimeInterval) {
        guard let p = player else { return }
        p.currentTime = max(0, min(t, p.duration))
        updateNowPlaying()
    }

    func toggleShuffle() {
        setShuffle(!shuffle)
        rebuildOrder()
    }

    func cycleRepeat() {
        repeatMode = repeatMode.next
        UserDefaults.standard.set(repeatMode.rawValue, forKey: "player.repeat")
    }

    // MARK: 內部

    private func setShuffle(_ on: Bool) {
        shuffle = on
        UserDefaults.standard.set(on, forKey: "player.shuffle")
    }

    /// 切換隨機時重排：目前這首保持不動
    private func rebuildOrder() {
        guard !tracks.isEmpty, order.indices.contains(cursor) else { return }
        let cur = order[cursor]
        if shuffle {
            order = [cur] + tracks.indices.filter { $0 != cur }.shuffled()
            cursor = 0
        } else {
            order = Array(tracks.indices)
            cursor = cur
        }
    }

    private func reshuffle() {
        let last = order[cursor]
        var idx = Array(tracks.indices).shuffled()
        if idx.count > 1, idx[0] == last { idx.swapAt(0, idx.count - 1) }
        order = idx
    }

    private func advance(auto: Bool) {
        guard !order.isEmpty else { return }
        if auto && repeatMode == .one { load(cursor: cursor); return }
        let n = cursor + 1
        if n < order.count {
            load(cursor: n)
        } else if repeatMode == .all || !auto {
            if shuffle { reshuffle() }
            load(cursor: 0)
        } else {
            finish()
        }
    }

    private func finish() {
        player?.currentTime = 0
        isPlaying = false
        updateNowPlaying()
    }

    private func load(cursor c: Int) {
        guard order.indices.contains(c) else { return }
        cursor = c
        let track = tracks[order[c]]
        player?.delegate = nil
        player?.stop()
        do {
            let p = try AVAudioPlayer(contentsOf: track.url)
            p.delegate = self
            p.volume = gain
            p.prepareToPlay()
            p.play()
            player = p
            current = track
            duration = p.duration
            isPlaying = true
            failStreak = 0
            playToken += 1
            updateNowPlaying()
        } catch {
            // 無法播放就跳下一首；全部都失敗則停止
            failStreak += 1
            if failStreak < order.count { advance(auto: true) } else { failStreak = 0; isPlaying = false }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.player === player else { return }
            self.advance(auto: true)
        }
    }

    // MARK: 鎖定畫面 / 控制中心

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ -> MPRemoteCommandHandlerStatus in
            DispatchQueue.main.async { self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ -> MPRemoteCommandHandlerStatus in
            DispatchQueue.main.async { self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ -> MPRemoteCommandHandlerStatus in
            DispatchQueue.main.async { self?.toggle() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ -> MPRemoteCommandHandlerStatus in
            DispatchQueue.main.async { self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ -> MPRemoteCommandHandlerStatus in
            DispatchQueue.main.async { self?.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event -> MPRemoteCommandHandlerStatus in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let t = e.positionTime
            DispatchQueue.main.async { self?.seek(to: t) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let t = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyAlbumTitle: t.album,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let art = t.artwork { info[MPMediaItemPropertyArtwork] = art }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    // MARK: 來電中斷 / 拔耳機

    private func observeSession() {
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] n in
                guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
                switch type {
                case .began:
                    self?.isPlaying = false
                    self?.updateNowPlaying()
                case .ended:
                    let optRaw = n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    if AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume) {
                        self?.resume()
                    }
                @unknown default: break
                }
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] n in
                guard let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                      AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
                self?.pause()
            }
            .store(in: &bag)
    }
}
