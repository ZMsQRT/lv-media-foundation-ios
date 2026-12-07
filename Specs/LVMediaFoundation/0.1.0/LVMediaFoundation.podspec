Pod::Spec.new do |spec|
  spec.name = 'LVMediaFoundation'
  spec.version = '0.1.0'
  spec.summary = 'Native audio and video playback and cached file resolution for iOS.'
  spec.homepage = 'https://github.com/ZMsQRT/lv-media-foundation-ios'
  spec.source = { :git => 'https://github.com/ZMsQRT/lv-media-foundation-ios.git', :tag => "v#{spec.version}" }
  spec.license = { :type => 'MIT', :file => 'LICENSE' }
  spec.author = 'LVMediaFoundation contributors'
  spec.ios.deployment_target = '18.0'
  spec.swift_version = '5.0'
  spec.source_files = 'Sources/LVMediaFoundation/**/*.swift'
  spec.frameworks = 'AVFoundation', 'CoreImage', 'SwiftUI', 'UIKit'
end
