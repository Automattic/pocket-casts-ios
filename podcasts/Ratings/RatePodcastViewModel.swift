import SwiftUI
import PocketCastsDataModel
import PocketCastsServer

@MainActor
class RatePodcastViewModel: ObservableObject {
    @Binding var presented: Bool

    @Binding var dismissAction: DismissAction

    @Published var userCanRate: UserCanRate = .checking

    @Published var userPodcastRating: UserPodcastRating?

    @Published var isSubmitting: Bool = false

    @Published var anErrorOccurred: Bool = false

    @Published var stars: Double = 0 {
        didSet {
            if oldValue != stars {
                HapticsHelper.triggerStarHaptic()
            }
        }
    }

    let podcast: Podcast

    var buttonLabel: String {
        userCanRate == .allowed ? L10n.supportSubmit : L10n.done
    }

    var isButtonEnabled: Bool {
        userCanRate != .allowed || userCanRate == .allowed && stars > 0
    }

    var shouldHideButton: Bool {
        if let userPodcastRating {
            return Double(userPodcastRating.podcastRating) == stars
        }
        return false
    }

    var buttonOpacity: Double {
        if shouldHideButton {
            return 0
        }
        return isButtonEnabled ? 1 : 0.8
    }

    private var onRate: () -> Void

    init(presented: Binding<Bool>, dismissAction: Binding<DismissAction>, podcast: Podcast, onRate: @escaping () -> Void) {
        self._presented = presented
        self._dismissAction = dismissAction
        self.podcast = podcast
        self.onRate = onRate
        checkIfUserCanRatePodcast(id: podcast.id, uuid: podcast.uuid)
    }

    func buttonAction() {
        userCanRate == .allowed ? submit() : dismiss()
    }

    func submit() {
        isSubmitting = true
        Analytics.track(.ratingScreenSubmitTapped, properties: [
            "uuid": podcast.uuid,
            "stars": stars
        ])
        Task { [weak self] in
            guard let self else { return }
            let success = await ApiServerHandler.shared.addRating(uuid: self.podcast.uuid, rating: Int(self.stars))
            self.isSubmitting = false
            if success {
                self.onRate()
                self.dismiss(trackingEvent: false)
                Toast.show(L10n.ratingThankYou)
            }
        }
    }

    func dismiss(trackingEvent: Bool = true) {
        if !trackingEvent {
            dismissAction = .default
        }
        presented = false
    }

    private func checkIfUserCanRatePodcast(id: Int64, uuid: String) {
        Task { [weak self] in
            guard let self else { return }
            guard let userCanRate = await Self.userCanRate(podcastId: id) else { return }
            if userCanRate == .allowed,
               let userPodcastRating = await ApiServerHandler.shared.getRating(uuid: uuid) {
                self.stars = Double(userPodcastRating.podcastRating)
                self.userPodcastRating = userPodcastRating
            }
            let event: AnalyticsEvent = userCanRate == .allowed ? .ratingScreenShown : .notAllowedToRateScreenShown
            Analytics.track(event, properties: ["uuid": uuid])
            self.userCanRate = userCanRate
            self.setDismissAction()
        }
    }

    @concurrent
    nonisolated private static func userCanRate(podcastId: Int64) async -> UserCanRate? {
        // Some podcasts can have just one episode.
        // Let's use the episode count to compute the requirement to rate
        let episodeCount = DataManager.shared.findEpisodeCount(podcastId: podcastId)

        // This shouldn't be necessary, but just in case it's empty we return
        guard episodeCount > 0 else { return nil }
        let playedEpisodesCount = await DataManager.shared.findPlayedEpisodesCount(podcastId: podcastId)

        // If the episode count is 1 -> requirement to rate is 1
        // If the episode count is > 1 -> requirement to rate is 2
        let requirementToRate = min(episodeCount, Constants.Values.numberOfEpisodesListenedRequiredToRate)
        return playedEpisodesCount < requirementToRate ? .disallowed : .allowed
    }

    private func setDismissAction() {
        let dismissEvent: AnalyticsEvent = userCanRate == .allowed ? .ratingScreenDismissed : .notAllowedToRateScreenDismissed
        dismissAction = .dismissAndTracking(dismissEvent)
    }

    enum UserCanRate {
        case checking
        case allowed
        case disallowed
    }

    enum DismissAction {
        case dismissAndTracking(AnalyticsEvent)
        case `default`
    }
}
