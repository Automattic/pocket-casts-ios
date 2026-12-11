#if DEBUG
import Foundation
import Intents
import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import SwiftUI

/// Switches a debug build between the production and staging servers.
///
/// Local data belongs to the server it came from, so a switch signs out and deletes the database, downloads, artwork,
/// Siri donations and settings, keeping only the feature flag overrides and the analytics opt-out. The developer menu saves
/// the choice and closes the app, and the next launch applies it before anything reads that data. A launch with
/// `PC_SERVER=staging` or `PC_SERVER=production` in its environment applies it right away. The choice stays until the
/// next switch, including across Debug and Staging builds, which share a bundle ID.
enum ServerEnvironmentSwitch {
    private static let selectedKey = "ServerEnvironment"
    private static let requestedKey = "ServerEnvironmentRequested"
    private static let launchVariable = "PC_SERVER"

    /// Runs first at launch, before anything reads local data or makes a request.
    static func prepareForLaunch() {
        let defaults = UserDefaults.standard
        let selected = defaults.string(forKey: selectedKey).flatMap(ServerEnvironment.init) ?? .buildDefault
        let launchValue = ProcessInfo.processInfo.environment[launchVariable]
        let launched = launchValue.flatMap(ServerEnvironment.init)
        if let launchValue, launched == nil {
            FileLog.shared.addMessage("ServerEnvironmentSwitch: unknown \(launchVariable) value \(launchValue)")
        }
        let requested = launched ?? defaults.string(forKey: requestedKey).flatMap(ServerEnvironment.init)
        defaults.removeObject(forKey: requestedKey)

        if let requested, requested != selected {
            deleteLocalData()
            defaults.set(requested.rawValue, forKey: selectedKey)
            FileLog.shared.addMessage("ServerEnvironmentSwitch: switched from \(selected.rawValue) to \(requested.rawValue)")
        }
        ServerEnvironment.current = requested ?? selected
    }

    /// Saves the choice and closes the app. The next launch applies it.
    static func switchOnNextLaunch(to environment: ServerEnvironment) {
        UserDefaults.standard.set(environment.rawValue, forKey: requestedKey)
        UserDefaults.standard.synchronize()
        exit(0)
    }

    private static func deleteLocalData() {
        SyncManager.clearTokensFromKeyChain()

        let fileManager = FileManager.default
        let documents = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents")
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let databaseFiles = (DataManager.databaseFilePaths() + [DataManager.pathToDbBackup()]).map(URL.init(fileURLWithPath:))
        let dataFolders = [
            documents.appendingPathComponent("podcasts_non_backed_up"),
            documents.appendingPathComponent("podcasts_buffered"),
            documents.appendingPathComponent("custom_images"),
            documents.appendingPathComponent("artworkv3"),
            caches.appendingPathComponent("temp_download"),
            WhatsNewReadStateStore.defaultDirectory
        ]
        for url in databaseFiles + dataFolders {
            try? fileManager.removeItem(at: url)
        }

        if let domain = Bundle.main.bundleIdentifier {
            let defaults = UserDefaults.standard
            let featureFlags = FeatureFlagOverrideStore()
            let kept = (defaults.persistentDomain(forName: domain) ?? [:]).filter { key, _ in
                featureFlags.isOverrideKey(key) || key == Constants.UserDefaults.analyticsOptOut
            }
            defaults.setPersistentDomain(kept, forName: domain)
        }
        let groupId = SharedConstants.GroupUserDefaults.groupContainerId
        UserDefaults(suiteName: groupId)?.removePersistentDomain(forName: groupId)

        INInteraction.deleteAll()
    }
}

struct ServerEnvironmentPicker: View {
    @State private var requested: ServerEnvironment?

    var body: some View {
        Picker("Server", selection: selection) {
            ForEach(ServerEnvironment.allCases, id: \.self) { environment in
                Text(environment.rawValue.capitalized)
            }
        }
        .alert("Switch to \(requested?.rawValue.capitalized ?? "")?", isPresented: isConfirming, presenting: requested) { environment in
            Button("Wipe Data and Switch", role: .destructive) {
                ServerEnvironmentSwitch.switchOnNextLaunch(to: environment)
            }
            Button(L10n.cancel, role: .cancel) {}
        } message: { _ in
            Text("This signs you out, deletes all local data and settings, and closes the app. Open it again to use the new server.")
        }
    }

    private var selection: Binding<ServerEnvironment> {
        Binding(get: { ServerEnvironment.current }, set: { requested = $0 == ServerEnvironment.current ? nil : $0 })
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { requested != nil }, set: { if !$0 { requested = nil } })
    }
}
#endif
