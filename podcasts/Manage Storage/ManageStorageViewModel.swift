import Foundation
import PocketCastsUtils

@MainActor
final class ManageStorageViewModel: ObservableObject {
    @Published private(set) var usage: StorageUsage?
    @Published private(set) var clearingCategory: StorageCategory?

    /// Whether the app asks before streaming or downloading on mobile data.
    @Published var warnBeforeUsingData = !Settings.mobileDataAllowed() {
        didSet {
            guard warnBeforeUsingData != oldValue else { return }
            Settings.setMobileDataAllowed(!warnBeforeUsingData, userInitiated: true)
        }
    }

    /// Opens the screen that manages a category, such as Downloaded Files for downloads.
    var onManage: (StorageCategory) -> Void = { _ in }

    /// Called the first time the screen appears.
    var onFirstAppear: () -> Void = {}

    private var hasAppeared = false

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

    func didAppear() {
        if !hasAppeared {
            hasAppeared = true
            Analytics.track(.settingsStorageShown)
            onFirstAppear()
        }
        warnBeforeUsingData = !Settings.mobileDataAllowed()
        reload()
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
