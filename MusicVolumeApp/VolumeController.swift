import AVFoundation
import Combine

enum VolumeMode: String, CaseIterable, Identifiable {
    case fullSync, halfSync, independent
    var id: String { rawValue }

    var title: String {
        switch self {
        case .fullSync: return "全同步"
        case .halfSync: return "半同步"
        case .independent: return "獨立"
        }
    }

    var detail: String {
        switch self {
        case .fullSync: return "APP 音量完全跟隨手機音量。"
        case .halfSync: return "實際輸出 = 手機音量 × 設定比例，隨手機音量等比變化。"
        case .independent: return "實際輸出固定為設定值，不受手機音量影響（手機音量需不低於設定值）。"
        }
    }
}

/// 讀取系統音量，並依模式計算 AVAudioPlayer 應使用的增益（0...1）。
final class VolumeController: ObservableObject {
    @Published var mode: VolumeMode { didSet { persist(); recompute() } }
    /// 模式 B：APP 增益比例
    @Published var ratio: Float { didSet { persist(); recompute() } }
    /// 模式 C：目標實際輸出（相對最大音量的絕對值）
    @Published var target: Float { didSet { persist(); recompute() } }

    @Published private(set) var systemVolume: Float = 0
    @Published private(set) var appGain: Float = 1
    @Published private(set) var notice: String?

    var effectiveVolume: Float { systemVolume * appGain }

    private var bag = Set<AnyCancellable>()

    init() {
        let d = UserDefaults.standard
        mode = VolumeMode(rawValue: d.string(forKey: "vol.mode") ?? "") ?? .fullSync
        ratio = d.object(forKey: "vol.ratio") as? Float ?? 0.7
        target = d.object(forKey: "vol.target") as? Float ?? 0.5

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        systemVolume = session.outputVolume
        recompute()

        session.publisher(for: \.outputVolume)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] v in
                self?.systemVolume = v
                self?.recompute()
            }
            .store(in: &bag)
    }

    private func persist() {
        let d = UserDefaults.standard
        d.set(mode.rawValue, forKey: "vol.mode")
        d.set(ratio, forKey: "vol.ratio")
        d.set(target, forKey: "vol.target")
    }

    private func recompute() {
        let s = systemVolume
        notice = nil
        switch mode {
        case .fullSync:
            appGain = 1
        case .halfSync:
            appGain = ratio
        case .independent:
            if s <= 0 {
                appGain = 0
            } else if s < target {
                // 增益最大只能 1.0，無法超越手機音量
                appGain = 1
                notice = "手機音量 (\(Int(s * 100))%) 低於設定值 (\(Int(target * 100))%)，請調高手機音量才能達到設定值。"
            } else {
                appGain = target / s
            }
        }
    }
}
