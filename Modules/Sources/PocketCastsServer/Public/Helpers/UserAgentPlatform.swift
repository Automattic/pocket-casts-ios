import Foundation
#if os(iOS)
import UIKit
#endif

/// The operating system and device type in the User-Agent, for example `iOS; Phone`.
struct UserAgentPlatform: Equatable {
    let os: String
    let device: String

    static let phone = UserAgentPlatform(os: "iOS", device: "Phone")
    static let tablet = UserAgentPlatform(os: "iPadOS", device: "Tablet")
    static let tv = UserAgentPlatform(os: "tvOS", device: "TV")
    static let watch = UserAgentPlatform(os: "watchOS", device: "Watch")

    static var current: UserAgentPlatform {
        #if os(watchOS)
        return .watch
        #elseif os(tvOS)
        return .tv
        #elseif os(iOS)
        return UIDevice.current.userInterfaceIdiom == .pad ? .tablet : .phone
        #else
        return .phone
        #endif
    }
}
