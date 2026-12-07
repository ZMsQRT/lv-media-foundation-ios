import AVFoundation
import SwiftUI
import UIKit

/// `AVPlayerLayer` 的 SwiftUI 包装。
public struct VideoSurface: UIViewRepresentable {
    public let player: AVPlayer
    public var showsOnlyWhenReady: Bool
    public var playbackSuspended: Bool?

    public init(player: AVPlayer, showsOnlyWhenReady: Bool = false, playbackSuspended: Bool? = nil) {
        self.player = player
        self.showsOnlyWhenReady = showsOnlyWhenReady
        self.playbackSuspended = playbackSuspended
    }

    public func makeUIView(context: Context) -> VideoPlayerView {
        let view = VideoPlayerView()
        view.playerLayer.videoGravity = .resizeAspectFill
        if showsOnlyWhenReady { view.observeFrameReadiness(keepsVisibleAfterFirstFrame: playbackSuspended != nil) }
        updateUIView(view, context: context)
        return view
    }

    public func updateUIView(_ uiView: VideoPlayerView, context: Context) {
        uiView.bindPlayer(player)
        if let playbackSuspended { uiView.updatePlaybackSuspension(playbackSuspended) }
    }

    public static func dismantleUIView(_ uiView: VideoPlayerView, coordinator: ()) {
        uiView.clearPausedFrame()
    }
}
