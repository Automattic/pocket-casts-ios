import Foundation
import PocketCastsUtils

@MainActor
final class ManageStorageViewModel: ObservableObject {
    @Published private(set) var usage: StorageUsage?
    @Published private(set) var clearingCategory: StorageCategory?

    /// Opens the screen that manages a category, such as Downloaded Files for downloads.
    var onManage: (StorageCategory) -> Void = { _ in }

    private var measureTask: Task<Void, Never>?

    func reload() {
        measureTask?.cancel()
        measureTask = Task {
            let usage = await Task.detached(priority: .userInitiated) {
                StorageUsage.measure()
            }.value
            guard !Task.isCancelled else { return }
            self.usage = usage
        }
    }

    func manage(_ category: StorageCategory) {
        onManage(category)
    }

    func clear(_ category: StorageCategory) {
        guard clearingCategory == nil else { return }
        clearingCategory = category
        Task {
            await Self.performClear(category)
            clearingCategory = nil
            reload()
        }
    }

    nonisolated private static func performClear(_ category: StorageCategory) async {
        switch category {
        case .streamingCache:
            await Task.detached(priority: .userInitiated) {
                EpisodeManager.deleteAllEpisodeBuffers()
            }.value
        case .artwork:
            await ImageManager.shared.clearDiskCaches()
        case .cachedContent:
            await Task.detached(priority: .userInitiated) {
                for cache in StorageUsage.contentCaches() {
                    cache.removeAllCachedResponses()
                }
            }.value
        case .downloads, .files, .app, .database, .other:
            assertionFailure("\(category) can't be cleared in place")
        }
        FileLog.shared.addMessage("Manage Storage: cleared \(category.rawValue)")
    }
}
