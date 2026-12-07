import Foundation

extension NSNotification.Name {
    /// When a user logs via login or account creation
    static let userSignedIn = NSNotification.Name("User.SignedOrCreatedAccount")

    /// When the requirement for having an account or not to see End Of Year Stats changes
    static let eoyRegistrationNotRequired = NSNotification.Name("EOY.RegistrationNotRequired")

    /// When the updated onboarding flow dismisses
    static let onboardingFlowDidDismiss = NSNotification.Name("Onboarding.didDismiss")

    /// When the episode artwork is loaded
    static let episodeEmbeddedArtworkLoaded = NSNotification.Name(rawValue: "PCEpisodeEmbeddedArtworkLoaded")

    /// When artwork that wasn't cached finishes downloading
    static let artworkDownloaded = NSNotification.Name("Artwork.Downloaded")

    static let tableViewReorderWillBegin = NSNotification.Name("TableView.ReorderWillBegin")
    static let tableViewReorderDidEnd = NSNotification.Name("TableView.ReorderDidEnd")

    static let whatsNewDismissed = NSNotification.Name("WhatsNew.Dismissed")
}
