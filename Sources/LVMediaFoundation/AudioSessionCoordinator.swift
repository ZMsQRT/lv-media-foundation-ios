import AVFoundation
import Foundation

/// 管理本组件创建的多个播放器对系统音频会话的共同使用。
///
/// AVAudioSession 是进程级对象，而不是每个播放器独立的对象。第一个持有者
/// 激活会话，最后一个持有者释放时才尝试停用，避免一个播放器结束时打断另一个。
/// 此协调器只管理向它登记的播放器。
@MainActor
public final class AudioSessionCoordinator {
    public static let shared = AudioSessionCoordinator()

    public enum Usage: Equatable, Sendable {
        case standard
        case soundEffect
        case soundEffectKeepingSessionActive
        case mixedPlayback
    }

    public typealias Cleanup = @MainActor () -> Void

    private var owners: Set<UUID> = []
    private let activate: @MainActor () throws -> Void
    private let deactivate: Cleanup
    private let prepareEffect: @MainActor (Bool) throws -> Cleanup?
    private let prepareMixed: @MainActor () throws -> Cleanup?
    private var cleanup: Cleanup?

    public init(
        activate: (@MainActor () throws -> Void)? = nil,
        deactivate: Cleanup? = nil,
        prepareEffect: (@MainActor (Bool) throws -> Cleanup?)? = nil,
        prepareMixed: (@MainActor () throws -> Cleanup?)? = nil
    ) {
        self.activate = activate ?? {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
        }
        self.deactivate = deactivate ?? {
            let session = AVAudioSession.sharedInstance()
            // 其他播放器可能已接管会话，只在当前仍应用本策略时尝试停用。
            guard session.category == .playback, session.mode == .default,
                  session.categoryOptions.contains(.duckOthers) else { return }
            try? session.setActive(false, options: [.notifyOthersOnDeactivation])
        }
        self.prepareEffect = prepareEffect ?? { keepsSessionActive in
            try AudioSessionCoordinator.prepareSoundEffectSession(
                AVAudioSession.sharedInstance(), keepsSessionActive: keepsSessionActive
            )
        }
        self.prepareMixed = prepareMixed ?? {
            try AudioSessionCoordinator.prepareMixedPlaybackSession(AVAudioSession.sharedInstance())
        }
    }

    /// 同一 owner 重复申请是幂等的；激活失败时不会加入持有者集合。
    public func acquire(_ owner: UUID, usage: Usage = .standard) throws {
        guard !owners.contains(owner) else { return }
        if owners.isEmpty {
            switch usage {
            case .standard:
                try activate()
                cleanup = deactivate
            case .soundEffect, .soundEffectKeepingSessionActive:
                cleanup = try prepareEffect(usage == .soundEffectKeepingSessionActive)
            case .mixedPlayback:
                cleanup = try prepareMixed()
            }
        }
        owners.insert(owner)
    }

    /// 未持有或重复释放时无操作；仅最后一个持有者负责停用会话。
    public func release(_ owner: UUID) {
        guard owners.remove(owner) != nil, owners.isEmpty else { return }
        let cleanup = self.cleanup
        self.cleanup = nil
        cleanup?()
    }

    /// 仅在当前会话采用环境类别时临时切换到混音播放。
    public static func prepareSoundEffectSession(
        _ session: any AudioSessionManaging, keepsSessionActive: Bool = false
    ) throws -> Cleanup? {
        guard session.category == .ambient || session.category == .soloAmbient else { return nil }
        return try prepareMixedPlaybackSession(session, keepsSessionActive: keepsSessionActive)
    }

    private static func prepareMixedPlaybackSession(
        _ session: any AudioSessionManaging, keepsSessionActive: Bool = false
    ) throws -> Cleanup {
        let previous = Settings(session)
        let mixed = Settings(category: .playback, mode: .default, options: [.mixWithOthers])
        try mixed.apply(to: session)
        do {
            try session.setActive(true, options: [])
        } catch {
            if Settings(session) == mixed { try? previous.apply(to: session) }
            throw error
        }
        return {
            // 其他媒体可能接管会话，释放时只清理仍由本组件配置的会话。
            guard Settings(session) == mixed else { return }
            // 未向协调器登记的播放器仍可能需要会话保持激活。
            if !keepsSessionActive {
                try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            }
            try? previous.apply(to: session)
        }
    }

    private struct Settings: Equatable {
        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        let options: AVAudioSession.CategoryOptions

        init(category: AVAudioSession.Category, mode: AVAudioSession.Mode, options: AVAudioSession.CategoryOptions) {
            self.category = category
            self.mode = mode
            self.options = options
        }

        @MainActor
        init(_ session: any AudioSessionManaging) {
            self.init(category: session.category, mode: session.mode, options: session.categoryOptions)
        }

        @MainActor
        func apply(to session: any AudioSessionManaging) throws {
            try session.setCategory(category, mode: mode, options: options)
        }
    }
}
