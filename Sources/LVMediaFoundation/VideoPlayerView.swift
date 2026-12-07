import AVFoundation
import CoreImage
import UIKit

public final class VideoPlayerView: UIView {
    public override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var frameReadiness: NSKeyValueObservation?
    private var keepsVisibleAfterFirstFrame = false
    private var hasDisplayedFrame = false
    private var isPlaybackSuspended = false
    private var frameResumeObservation: (player: AVPlayer, token: Any)?
    private var resumedPlaybackTime: CMTime?
    private let pausedFrame = UIImageView()
    private static let frameContext = CIContext()

    public var playerLayer: AVPlayerLayer {
        // swiftlint:disable:next force_cast
        layer as! AVPlayerLayer
    }

    public func bindPlayer(_ player: AVPlayer) {
        guard playerLayer.player !== player else { return }
        clearPausedFrame()
        hasDisplayedFrame = false
        isPlaybackSuspended = false
        playerLayer.player = player
        if frameReadiness != nil { updateFrameVisibility() }
    }

    public func observeFrameReadiness(keepsVisibleAfterFirstFrame: Bool = false) {
        isOpaque = false
        self.keepsVisibleAfterFirstFrame = keepsVisibleAfterFirstFrame
        updateFrameVisibility()
        frameReadiness = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.updateFrameVisibility() }
        }
    }

    private func updateFrameVisibility() {
        if playerLayer.isReadyForDisplay { hasDisplayedFrame = true }
        let showsVideo = playerLayer.isReadyForDisplay || (keepsVisibleAfterFirstFrame && hasDisplayedFrame)
        let opacity: Float = showsVideo ? 1 : 0
        guard playerLayer.opacity != opacity else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.opacity = opacity
        CATransaction.commit()
    }

    public func updatePlaybackSuspension(_ suspended: Bool) {
        guard suspended != isPlaybackSuspended else { return }
        isPlaybackSuspended = suspended
        stopObservingFrameResume()
        if suspended {
            // Read the paused AV layer before the system releases its displayed frame.
            guard pausedFrame.image == nil, let pixels = playerLayer.displayedPixelBuffer() else { return }
            let image = CIImage(cvPixelBuffer: pixels)
            guard let frame = Self.frameContext.createCGImage(image, from: image.extent) else { return }
            pausedFrame.image = UIImage(cgImage: frame)
            pausedFrame.frame = bounds
            pausedFrame.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            pausedFrame.contentMode = .scaleAspectFill
            pausedFrame.clipsToBounds = true
            pausedFrame.isUserInteractionEnabled = false
            addSubview(pausedFrame)
        } else if pausedFrame.image != nil, let player = playerLayer.player {
            let interval = CMTime(value: 1, timescale: 30)
            let token = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self, weak player] _ in
                MainActor.assumeIsolated {
                    guard let self, let player, !self.isPlaybackSuspended, self.playerLayer.player === player,
                          self.playerLayer.isReadyForDisplay, player.timeControlStatus == .playing else { return }
                    let time = player.currentTime()
                    if let resumedPlaybackTime = self.resumedPlaybackTime {
                        if time > resumedPlaybackTime + interval { self.clearPausedFrame() }
                    } else if time.isNumeric {
                        self.resumedPlaybackTime = time
                    }
                }
            }
            frameResumeObservation = (player, token)
        }
    }

    public func clearPausedFrame() {
        stopObservingFrameResume()
        pausedFrame.removeFromSuperview()
        pausedFrame.image = nil
    }

    private func stopObservingFrameResume() {
        resumedPlaybackTime = nil
        guard let observation = frameResumeObservation else { return }
        frameResumeObservation = nil
        observation.player.removeTimeObserver(observation.token)
    }
}
