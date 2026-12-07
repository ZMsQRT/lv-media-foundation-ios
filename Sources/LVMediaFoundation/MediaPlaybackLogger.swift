public enum MediaPlaybackLogLevel: Sendable {
    case warning
    case error
}

public typealias MediaPlaybackLogger = @MainActor (MediaPlaybackLogLevel, String, (any Error)?) -> Void
