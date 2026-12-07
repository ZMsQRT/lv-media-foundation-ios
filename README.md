# LVMediaFoundation

An iOS 18+ CocoaPod for local cache resolution, audio playback and video presentation.

- `CachedFile.resolve(_:home:)` resolves a saved sandbox file URL against the current sandbox.
- `AudioPlayer` plays a local URL or an asset path. Pass an asset resolver, preview check or logger at initialization. `AudioSessionCoordinator` shares session ownership across participating players.
- `VideoPlaybackController` manages an AVPlayer, supports URL normalization and reports playback state. Call `prepare(urlOverride:)` for deferred loading and `dispose()` when the controller is no longer needed.
- `VideoSurface` presents the player in SwiftUI and can retain the last rendered frame while playback is suspended.

## CocoaPods

```ruby
source 'https://github.com/ZMsQRT/lv-media-foundation-ios.git'
source 'https://cdn.cocoapods.org/'

pod 'LVMediaFoundation', '0.1.0'
```
