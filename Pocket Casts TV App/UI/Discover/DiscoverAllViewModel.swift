import Foundation
import PocketCastsServer
import PocketCastsUtils

@MainActor @Observable
class DiscoverAllViewModel {
    private let discoverManager: DiscoverManager

    var state: State = .loading

    var sections = [DiscoverItem]()

    let type: DiscoverServerHandler.DiscoverType

    init(type: DiscoverServerHandler.DiscoverType, discoverManager: DiscoverManager = DiscoverManager.shared) {
        self.type = type
        self.discoverManager = discoverManager
    }

    enum State: Equatable, Hashable {
        case loading
        case ready
        case empty
        case failed
    }

    func load() async {
        let items: [DiscoverItem]
        do {
            items = try await discoverManager.loadDiscoverItems(type: type).filter { item in
                item.categoryID == nil
            }
        } catch {
            state = .failed
            return
        }

        state = items.isEmpty ? .empty : .ready
        sections = items
    }

    func retry() async {
        state = .loading
        await load()
    }
}
