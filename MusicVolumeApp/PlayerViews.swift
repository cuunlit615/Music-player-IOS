import SwiftUI
import UIKit

// MARK: - 迷你播放列（附在每個分頁底部）

extension View {
    func playerBar() -> some View { modifier(PlayerBarModifier()) }
}

struct PlayerBarModifier: ViewModifier {
    @EnvironmentObject var player: PlayerEngine
    @State private var showNow = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if player.current != nil { MiniPlayer { showNow = true } }
            }
            .sheet(isPresented: $showNow) { NowPlayingSheet() }
    }
}

struct MiniPlayer: View {
    @EnvironmentObject var player: PlayerEngine
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.current?.title ?? "").lineLimit(1)
                    Text(player.current?.artist ?? "")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3)
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.title3)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }
}

// MARK: - 正在播放

struct NowPlayingSheet: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var volume: VolumeController
    @State private var showVolume = false

    var body: some View {
        VStack(spacing: 22) {
            artwork
            VStack(spacing: 4) {
                Text(player.current?.title ?? "").font(.title3.bold()).lineLimit(2)
                Text(player.current?.artist ?? "").foregroundStyle(.secondary)
                Text(player.current?.album ?? "").font(.caption).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let total = max(player.duration, 1)
                VStack(spacing: 4) {
                    Slider(value: Binding(get: { min(player.position, total) },
                                          set: { player.seek(to: $0) }),
                           in: 0...total)
                    HStack {
                        Text(player.position.mmss)
                        Spacer()
                        Text("-" + max(player.duration - player.position, 0).mmss)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 32) {
                Button { player.toggleShuffle() } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(player.shuffle ? Color.accentColor : Color.secondary)
                }
                Button { player.previous() } label: { Image(systemName: "backward.fill").font(.title) }
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 64))
                }
                Button { player.next() } label: { Image(systemName: "forward.fill").font(.title) }
                Button { player.cycleRepeat() } label: {
                    Image(systemName: player.repeatMode.icon)
                        .foregroundStyle(player.repeatMode == .off ? Color.secondary : Color.accentColor)
                }
            }
            .font(.title2)
            .buttonStyle(.plain)

            Button { showVolume = true } label: {
                Label("音量：\(volume.mode.title)・輸出 \(Int(volume.effectiveVolume * 100))%",
                      systemImage: "speaker.wave.2")
            }
            .buttonStyle(.bordered)

            Spacer(minLength: 0)
        }
        .padding()
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showVolume) { VolumeSheet().presentationDetents([.medium]) }
    }

    @ViewBuilder private var artwork: some View {
        if let img = player.current?.artwork?.image(at: CGSize(width: 600, height: 600)) {
            Image(uiImage: img).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12)).frame(maxHeight: 300)
        } else {
            RoundedRectangle(cornerRadius: 12).fill(.quaternary)
                .overlay(Image(systemName: "music.note").font(.system(size: 60)).foregroundStyle(.secondary))
                .frame(width: 240, height: 240)
        }
    }
}

// MARK: - 音量設定

struct VolumeSheet: View {
    @EnvironmentObject var volume: VolumeController

    var body: some View {
        Form {
            Section("音量模式") {
                Picker("模式", selection: $volume.mode) {
                    ForEach(VolumeMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(volume.mode.detail).font(.footnote).foregroundStyle(.secondary)

                if volume.mode == .halfSync {
                    VStack(alignment: .leading) {
                        Text("比例：\(Int(volume.ratio * 100))%")
                        Slider(value: $volume.ratio, in: 0...1)
                    }
                }
                if volume.mode == .independent {
                    VStack(alignment: .leading) {
                        Text("固定輸出：\(Int(volume.target * 100))%")
                        Slider(value: $volume.target, in: 0...1)
                    }
                }
            }
            Section("目前狀態") {
                LabeledContent("手機音量", value: "\(Int(volume.systemVolume * 100))%")
                LabeledContent("APP 增益", value: "\(Int(volume.appGain * 100))%")
                LabeledContent("實際輸出", value: "\(Int(volume.effectiveVolume * 100))%")
                if let n = volume.notice {
                    Text(n).font(.footnote).foregroundStyle(.orange)
                }
            }
        }
    }
}
