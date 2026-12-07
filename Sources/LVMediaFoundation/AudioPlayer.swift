import AVFoundation
import Foundation

/// 代理回调只传递播放器身份，播放器状态仍由主执行器读取和修改。
private struct AudioPlayerReference: @unchecked Sendable {
    let player: AVAudioPlayer
}

/// 支持本地音频 URL 和可配置资源路径的播放器。播放失败时返回 false。
@MainActor
public final class AudioPlayer: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private let sessionOwner = UUID()
    private let session: AudioSessionCoordinator
    private let usage: AudioSessionCoordinator.Usage
    private let isPreviewProvider: @MainActor () -> Bool
    private let assetURLResolver: @MainActor (String) -> URL?
    private let logHandler: MediaPlaybackLogger?

    public init(
        session: AudioSessionCoordinator? = nil,
        usage: AudioSessionCoordinator.Usage = .standard,
        isPreviewProvider: @escaping @MainActor () -> Bool = { false },
        assetURLResolver: @escaping @MainActor (String) -> URL? = { Bundle.main.url(forResource: $0, withExtension: nil) },
        logHandler: MediaPlaybackLogger? = nil
    ) {
        self.session = session ?? .shared
        self.usage = usage
        self.isPreviewProvider = isPreviewProvider
        self.assetURLResolver = assetURLResolver
        self.logHandler = logHandler
        super.init()
    }

    deinit {
        let session = session
        let owner = sessionOwner
        Task { @MainActor in session.release(owner) }
    }

    public var isPlaying: Bool { player?.isPlaying ?? false }
    public var duration: TimeInterval { player?.duration ?? 0 }

    /// 使用配置的资源解析器加载音频。loops 为 true 时无限循环，音量范围为 0...1。
    @discardableResult
    public func play(_ path: String, loops: Bool = false, volume: Float = 1) -> Bool {
        play(loops: loops, volume: volume, label: path) { assetURLResolver(path) }
    }

    /// 从已经解析的本地 URL 播放音频。
    @discardableResult
    public func play(url: URL, loops: Bool = false, volume: Float = 1) -> Bool {
        play(loops: loops, volume: volume, label: url.lastPathComponent) { url }
    }

    private func play(loops: Bool, volume: Float, label: String, resolve: () -> URL?) -> Bool {
        guard !isPreviewProvider() else { return false }
        stop()
        guard let url = resolve() else {
            logHandler?(.warning, "missing audio: \(label)", nil)
            return false
        }
        do {
            // 先构造播放器，资源不可解码时不改变系统音频会话。
            let player = try AVAudioPlayer(contentsOf: url)
            try session.acquire(sessionOwner, usage: usage)
            player.numberOfLoops = loops ? -1 : 0
            player.volume = volume
            player.delegate = self
            self.player = player
            player.prepareToPlay()
            guard player.play() else {
                stop()
                logHandler?(.warning, "unable to start audio: \(label)", nil)
                return false
            }
            return true
        } catch {
            stop()
            logHandler?(.error, "play failed: \(label)", error)
            return false
        }
    }

    /// 停止播放并释放本实例对音频会话的持有权。可重复调用。
    public func stop() {
        player?.stop()
        player = nil
        session.release(sessionOwner)
    }

    public nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        releaseFinishedPlayer(AudioPlayerReference(player: player))
    }

    public nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        releaseFinishedPlayer(AudioPlayerReference(player: player))
    }

    private nonisolated func releaseFinishedPlayer(_ reference: AudioPlayerReference) {
        Task { @MainActor [weak self] in
            // 只有当前播放器的回调可以释放会话。
            guard let self, self.player === reference.player else { return }
            self.stop()
        }
    }
}
