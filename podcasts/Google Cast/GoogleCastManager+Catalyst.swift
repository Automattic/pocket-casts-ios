#if targetEnvironment(macCatalyst)
import Foundation

final class GoogleCastManager {
    static let shared = GoogleCastManager()

    func setup() {}
    func teardown() {}
    func connectedOrConnectingToDevice() -> Bool { false }
    func connected() -> Bool { false }
    func playing() -> Bool { false }
}
#endif
