import PocketCastsDataModel
import PocketCastsServer
import PocketCastsUtils
import UIKit

class EffectsViewController: SimpleNotificationsViewController {
    @IBOutlet var headingLbl: ThemeableLabel! {
        didSet {
            headingLbl.style = .playerContrast02
            headingLbl.text = L10n.playbackEffects.localizedUppercase
            headingLbl.font = UIFont.font(ofSize: 13, weight: .medium, scalingWith: .title1)
            headingLbl.adjustsFontForContentSizeCategory = true
        }
    }

    @IBOutlet var headingView: UIView!

    @IBOutlet var handleView: ThemeableView! {
        didSet {
            handleView.style = .playerContrast02
        }
    }

    // MARK: - Speed

    @IBOutlet var speedLbl: ThemeableLabel! {
        didSet {
            speedLbl.style = .playerContrast01
            speedLbl.text = L10n.speed
        }
    }

    @IBOutlet var speedBtn: ShiftyRoundButton! {
        didSet {
            speedBtn.buttonTapped = { [weak self] in
                self?.speedTapped()
            }
        }
    }

    @IBOutlet var speedIcon: TintableImageView! {
        didSet {
            speedIcon.tintColor = ThemeColor.playerContrast01()
        }
    }

    // MARK: - Trim Silence

    @IBOutlet var trimSilenceLbl: ThemeableLabel! {
        didSet {
            trimSilenceLbl.style = .playerContrast01
            trimSilenceLbl.text = L10n.trimSilence
        }
    }

    @IBOutlet var trimSilenceDescription: ThemeableLabel! {
        didSet {
            trimSilenceDescription.style = .playerContrast02
        }
    }

    @IBOutlet var trimSilenceSwitch: ThemeableSwitch! {
        didSet {
            trimSilenceSwitch.themeOverride = .dark
        }
    }

    @IBOutlet var trimIcon: TintableImageView! {
        didSet {
            trimIcon.tintColor = ThemeColor.playerContrast01()
        }
    }

    // MARK: - Volume

    @IBOutlet var volumeLbl: ThemeableLabel! {
        didSet {
            volumeLbl.style = .playerContrast01
            volumeLbl.text = L10n.volumeBoost
        }
    }

    @IBOutlet var volumeDescription: ThemeableLabel! {
        didSet {
            volumeDescription.style = .playerContrast02
            volumeDescription.text = Settings.isVoiceBoostNEnabled
                ? L10n.volumeBoostNDescription
                : L10n.volumeBoostDescription
        }
    }

    @IBOutlet var volumeBoostSwitch: ThemeableSwitch! {
        didSet {
            volumeBoostSwitch.themeOverride = .dark
        }
    }

    @IBOutlet var volumeIcon: TintableImageView! {
        didSet {
            volumeIcon.tintColor = ThemeColor.playerContrast01()
        }
    }

    @IBOutlet var clearForPodcastView: UIView!
    @IBOutlet var clearForPodcastImage: PodcastImageView!

    @IBOutlet var divider1: ThemeableView! {
        didSet {
            divider1.style = .playerContrast05
        }
    }

    @IBOutlet var dividerTwo: ThemeableView! {
        didSet {
            dividerTwo.style = .playerContrast05
        }
    }

    @IBOutlet var customEffectsLabel: ThemeableLabel! {
        didSet {
            customEffectsLabel.style = .playerContrast01
        }
    }

    @IBOutlet var trimSilenceAmountControl: CustomSegmentedControl! {
        didSet {
            let lowAction = SegmentedAction(title: TrimSilenceAmount.low.description)
            let mediumAction = SegmentedAction(title: TrimSilenceAmount.medium.description)
            let highAction = SegmentedAction(title: TrimSilenceAmount.high.description)
            trimSilenceAmountControl.setActions([lowAction, mediumAction, highAction])

            if isCustomPlaybackSettingsEnabled {
                trimSilenceAmountControl.backgroundColor = ThemeColor.playerContrast06()
            } else {
                trimSilenceAmountControl.backgroundColor = .clear
                trimSilenceAmountControl.unselectedBgColor = .clear
            }

            trimSilenceAmountControl.addTarget(self, action: #selector(trimSilenceAmountChanged), for: .valueChanged)
        }
    }

    @IBOutlet weak var playbackSettingsSegmentedControl: UISegmentedControl! {
        didSet {
            let isUserEpisode = PlaybackManager.shared.currentEpisode?.isUserEpisode == true
            let shouldDisplaySegmentedControl = isCustomPlaybackSettingsEnabled && !isUserEpisode
            playbackSettingsSegmentedControl.isHidden = !shouldDisplaySegmentedControl

            playbackSettingsSegmentedControl.setTitle(L10n.playbackEffectAllPodcasts, forSegmentAt: 0)
            playbackSettingsSegmentedControl.setTitle(L10n.playbackEffectThisPodcast, forSegmentAt: 1)

            playbackSettingsSegmentedControl.addTarget(self, action: #selector(playbackSettingsDestinationChanged), for: .valueChanged)
        }
    }

    @IBOutlet var minusBtn: UIButton!
    @IBOutlet var plusBtn: UIButton!

    @IBOutlet weak var speedControlTopConstraint: NSLayoutConstraint! {
        didSet {
            let isUserEpisode = PlaybackManager.shared.currentEpisode?.isUserEpisode == true
            speedControlTopConstraint.isActive = isCustomPlaybackSettingsEnabled && !isUserEpisode
        }
    }

    @IBOutlet var trimSilenceSpeedsToLabelConstraint: NSLayoutConstraint! {
        didSet {
            trimSilenceSpeedsToLabelConstraint.isActive = false
        }
    }

    @IBOutlet var customEffectsToVolumeBoostConstraint: NSLayoutConstraint! {
        didSet {
            customEffectsToVolumeBoostConstraint.isActive = false
        }
    }

    private let analyticsPlaybackHelper = AnalyticsPlaybackHelper.shared

    private var analyticsSource: AnalyticsSource {
        .playerPlaybackEffects
    }

    private var didChangePlaybackSpeed: Bool = false

    private var playbackSpeedDebouncer: Debounce = .init(delay: 1)

    private var isCustomPlaybackSettingsEnabled: Bool {
        #if APPCLIP
        false
        #else
        true
        #endif
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.translatesAutoresizingMaskIntoConstraints = false
        if LiquidGlass.isEnabled {
            overrideUserInterfaceStyle = .dark
            alignDividersWithText()
        }

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: EffectsViewController, _) in
            controller.updateSize()
        }

        updateColors()
        updateControls()
        setupAccessibility()

        if isCustomPlaybackSettingsEnabled {
            playbackSettingsSegmentedControl.selectedSegmentIndex = PlaybackManager.shared.isCurrentEffectGlobal ? 0 : 1
        }
        if let episode = PlaybackManager.shared.currentEpisode as? Episode, let podcast = episode.parentPodcast() {
            clearForPodcastImage.setPodcast(uuid: podcast.uuid, size: .list)
        }

        setPreferredSize()
    }

    private func alignDividersWithText() {
        for divider in [divider1, dividerTwo].compactMap({ $0 }) {
            divider.superview?.constraints.first { $0.firstItem === divider && $0.firstAttribute == .leading }?.isActive = false
            divider.leadingAnchor.constraint(equalTo: trimSilenceLbl.leadingAnchor).isActive = true
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        handleView.isHidden = modalPresentationStyle == .popover
        setPreferredSize()
    }

    private func setPreferredSize() {
        if modalPresentationStyle == .popover {
            preferredContentSize = view.systemLayoutSizeFitting(
                CGSize(width: Constants.Values.maxWidthForPopups, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            )
            return
        }

        let computedSize = view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)

        // if the trim silence view is hidden, allow enough space for it to appear
        if !PlaybackManager.shared.effects.trimSilence.isEnabled() {
            let additionalHeightRequired: CGFloat = view.bounds.width < 340 ? 100 : 50
            preferredContentSize = CGSize(width: computedSize.width, height: computedSize.height + additionalHeightRequired)
        } else {
            preferredContentSize = computedSize
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        addCustomObserver(Constants.Notifications.playbackTrackChanged, selector: #selector(updateControls))
        addCustomObserver(Constants.Notifications.playbackEffectsChanged, selector: #selector(updateControls))
        addCustomObserver(Constants.Notifications.themeChanged, selector: #selector(updateColors))

        if isCustomPlaybackSettingsEnabled {
            analyticsPlaybackHelper.currentSource = analyticsSource
            analyticsPlaybackHelper.viewDidAppear(currentSettings: currentPlaybackSettings())
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        removeAllCustomObservers()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        if isCustomPlaybackSettingsEnabled {
            PlaybackManager.shared.applyCurrentEffect()
            return
        }

        guard didChangePlaybackSpeed else {
            return
        }

        analyticsPlaybackHelper.currentSource = analyticsSource

        let speed = PlaybackManager.shared.effects.playbackSpeed
        analyticsPlaybackHelper.playbackSpeedChanged(to: speed)
    }

    @IBAction func minusTapped(_ sender: Any) {
        didChangePlaybackSpeed = true
        PlaybackManager.shared.decreasePlaybackSpeed()

        if isCustomPlaybackSettingsEnabled {
            trackPlaybackSpeedChanged()
        }
    }

    @IBAction func plusTapped(_ sender: Any) {
        didChangePlaybackSpeed = true
        PlaybackManager.shared.increasePlaybackSpeed()

        if isCustomPlaybackSettingsEnabled {
            trackPlaybackSpeedChanged()
        }
    }

    @IBAction func trimSilenceChanged(_ sender: UISwitch) {
        let effects = PlaybackManager.shared.effects
        if sender.isOn {
            effects.trimSilence = .low
        } else {
            effects.trimSilence = .off
        }

        PlaybackManager.shared.changeEffects(effects)

        analyticsPlaybackHelper.currentSource = analyticsSource
        if isCustomPlaybackSettingsEnabled {
            analyticsPlaybackHelper.trimSilenceToggled(enabled: sender.isOn, currentSettings: currentPlaybackSettings())
        } else {
            analyticsPlaybackHelper.trimSilenceToggled(enabled: sender.isOn)
        }
    }

    @objc private func trimSilenceAmountChanged() {
        let effects = PlaybackManager.shared.effects
        let amount = trimSilenceIndexToAmount(trimSilenceAmountControl.selectedIndex)
        effects.trimSilence = amount

        PlaybackManager.shared.changeEffects(effects)

        analyticsPlaybackHelper.currentSource = analyticsSource
        if isCustomPlaybackSettingsEnabled {
            analyticsPlaybackHelper.trimSilenceAmountChanged(amount: amount, currentSettings: currentPlaybackSettings())
        } else {
            analyticsPlaybackHelper.trimSilenceAmountChanged(amount: amount)
        }
    }

    @objc private func playbackSettingsDestinationChanged() {
        let applyLocalSettings = playbackSettingsSegmentedControl.selectedSegmentIndex == 1
        PlaybackManager.shared.overrideEffectsToggled(applyLocalSettings: applyLocalSettings)
        updateControls()
        analyticsPlaybackHelper.currentSource = analyticsSource
        analyticsPlaybackHelper.effectSettingsChanged(currentSettings: currentPlaybackSettings())
    }

    @IBAction func volumeBoostChanged(_ sender: UISwitch) {
        let effects = PlaybackManager.shared.effects
        effects.volumeBoost = sender.isOn

        PlaybackManager.shared.changeEffects(effects)

        analyticsPlaybackHelper.currentSource = analyticsSource
        if isCustomPlaybackSettingsEnabled {
            analyticsPlaybackHelper.volumeBoostToggled(enabled: sender.isOn, currentSettings: currentPlaybackSettings())
        } else {
            analyticsPlaybackHelper.volumeBoostToggled(enabled: sender.isOn)
        }
    }

    @IBAction func clearForPodcastTapped(_ sender: Any) {
        guard let episode = PlaybackManager.shared.currentEpisode as? Episode, let podcast = episode.parentPodcast() else { return }

        podcast.overrideGlobalEffects = false
        DataManager.shared.save(podcast: podcast)
        PlaybackManager.shared.effectsChangedExternally()
        updateClearView()
    }

    private func trackPlaybackSpeedChanged() {
        playbackSpeedDebouncer.call { [weak self] in
            guard let self else { return }
            analyticsPlaybackHelper.currentSource = analyticsSource
            let speed = PlaybackManager.shared.effects.playbackSpeed
            analyticsPlaybackHelper.playbackSpeedChanged(to: speed, currentSettings: currentPlaybackSettings())
        }
    }

    @objc private func updateControls() {
        let volumeBoostAvailable = PlaybackManager.shared.isVolumeBoostAvailable
        trimSilenceSwitch.isEnabled = PlaybackManager.shared.isSilenceRemovalAvailable
        volumeBoostSwitch.isEnabled = volumeBoostAvailable

        let effects = PlaybackManager.shared.effects
        // When the effect isn't available (e.g. HLS) show it as off rather than on-but-disabled.
        volumeBoostSwitch.isOn = volumeBoostAvailable && effects.volumeBoost
        updateRemoveSilenceViews()
        updateSpeedBtn()
        updateClearView()
    }

    private func updateClearView() {
        // We don't need a clear view if the FF is enbaled
        if isCustomPlaybackSettingsEnabled {
            return
        }
        guard let episode = PlaybackManager.shared.currentEpisode as? Episode, let podcast = episode.parentPodcast() else {
            clearForPodcastView.isHidden = true
            customEffectsToVolumeBoostConstraint.isActive = false

            return
        }

        customEffectsToVolumeBoostConstraint.isActive = podcast.overrideGlobalEffects
        clearForPodcastView.isHidden = !podcast.overrideGlobalEffects
    }

    private func updateRemoveSilenceViews() {
        let effects = PlaybackManager.shared.effects
        // When the effect isn't available (e.g. HLS) show it as off rather than on-but-disabled.
        let isEnabled = PlaybackManager.shared.isSilenceRemovalAvailable && effects.trimSilence.isEnabled()
        trimSilenceSwitch.isOn = isEnabled

        trimSilenceSpeedsToLabelConstraint.isActive = isEnabled
        let wasHidden = trimSilenceAmountControl.isHidden
        UIView.animate(withDuration: 0.3) {
            self.trimSilenceAmountControl.alpha = isEnabled ? 1 : 0
            self.view.layoutIfNeeded()
        }

        // Hide from accessibility when not enabled to prevent VoiceOver getting stuck
        trimSilenceAmountControl.isAccessibilityElement = isEnabled
        trimSilenceAmountControl.accessibilityElementsHidden = !isEnabled
        trimSilenceAmountControl.isHidden = !isEnabled

        trimSilenceAmountControl.selectedIndex = trimSilenceAmountToIndex(effects.trimSilence)

        // Update accessibility order when trim silence state changes
        setupAccessibilityOrder(trimSilenceEnabled: isEnabled)
        if isEnabled && wasHidden {
            UIAccessibility.post(notification: .layoutChanged, argument: trimSilenceAmountControl)
        }

        let timeSaved = StatsManager.shared.timeSavedDynamicSpeedInclusive()
        if timeSaved < 60 {
            trimSilenceDescription.text = L10n.playerEffectsTrimSilenceDetails
        } else {
            let timeFormatted = DateFormatHelper.shared.longElapsedTime(timeSaved)
            trimSilenceDescription.text = L10n.playerEffectsTrimSilenceProgress(timeFormatted)
        }
    }

    private func speedTapped() {
        didChangePlaybackSpeed = true
        PlaybackManager.shared.toggleDefinedPlaybackSpeed()

        if isCustomPlaybackSettingsEnabled {
            trackPlaybackSpeedChanged()
        }
    }

    private func updateSpeedBtn() {
        let effects = PlaybackManager.shared.effects
        // HLS can't play above 2x, so never show a higher speed even if the stored global/podcast speed
        // is higher. The applied rate is already capped in DefaultPlayer; this keeps the display honest
        // without persisting a change to the user's non-HLS preference.
        var displaySpeed = effects.playbackSpeed
        if let episode = PlaybackManager.shared.currentEpisode, EpisodeManager.willPlayViaHLS(episode) {
            displaySpeed = min(displaySpeed, 2)
        }
        speedBtn.fillColor = ThemeColor.playerContrast01()
        speedBtn.isOn = (displaySpeed != 1)
        speedBtn.buttonTitle = "  " + L10n.playbackSpeed(displaySpeed.localized())
        speedBtn.strokeColor = speedBtn.isOn ? ThemeColor.playerContrast01() : ThemeColor.playerContrast02()
        speedBtn.textColor = speedBtn.isOn ? PlayerColorHelper.playerBackgroundColor01() : ThemeColor.playerContrast01()
        speedBtn.accessibilityLabel = L10n.accessibilityPlayerEffectsPlaybackSpeed(displaySpeed.localized(.spellOut))

        // Post accessibility notification for speed changes
        UIAccessibility.post(notification: .announcement, argument: speedBtn.accessibilityLabel)
    }

    @objc private func updateColors() {
        view.backgroundColor = PlayerColorHelper.sheetBackgroundColor
        headingView.backgroundColor = PlayerColorHelper.sheetHeaderColor
        volumeBoostSwitch.onTintColor = PlayerColorHelper.playerHighlightColor02(for: .dark)
        trimSilenceSwitch.onTintColor = PlayerColorHelper.playerHighlightColor02(for: .dark)

        if isCustomPlaybackSettingsEnabled {
            trimSilenceAmountControl.lineColor = .clear
            trimSilenceAmountControl.unselectedItemColor = ThemeColor.playerContrast02()
            trimSilenceAmountControl.selectedBgColor = ThemeColor.playerContrast01()
            trimSilenceAmountControl.selectedItemColor = PlayerColorHelper.playerBackgroundColor01()

            playbackSettingsSegmentedControl.backgroundColor = ThemeColor.playerContrast06()
            playbackSettingsSegmentedControl.selectedSegmentTintColor = ThemeColor.playerContrast01()

            let normalAttribute = [NSAttributedString.Key.foregroundColor: ThemeColor.playerContrast02(), .font: UIFont.font(ofSize: 14, weight: .medium, scalingWith: .largeTitle)]
            playbackSettingsSegmentedControl.setTitleTextAttributes(normalAttribute, for: .normal)
            let selectedAttribute = [NSAttributedString.Key.foregroundColor: PlayerColorHelper.playerBackgroundColor01(), .font: UIFont.font(ofSize: 14, weight: .medium, scalingWith: .largeTitle)]
            playbackSettingsSegmentedControl.setTitleTextAttributes(selectedAttribute, for: .selected)
        } else {
            trimSilenceAmountControl.lineColor = ThemeColor.playerContrast02()
            trimSilenceAmountControl.unselectedItemColor = ThemeColor.playerContrast01()
            trimSilenceAmountControl.selectedBgColor = ThemeColor.playerContrast01()
            trimSilenceAmountControl.selectedItemColor = PlayerColorHelper.playerBackgroundColor01()
        }

        updateSpeedBtn()

        divider1.applySystemSeparatorStyle()
        dividerTwo.applySystemSeparatorStyle()

        minusBtn.tintColor = ThemeColor.playerContrast01()
        plusBtn.tintColor = ThemeColor.playerContrast01()
    }

    private func trimSilenceAmountToIndex(_ amount: TrimSilenceAmount) -> Int {
        switch amount {
        case .low, .off:
            return 0
        case .medium:
            return 1
        case .high:
            return 2
        }
    }

    private func trimSilenceIndexToAmount(_ index: Int) -> TrimSilenceAmount {
        if index == 1 {
            return .medium
        } else if index == 2 {
            return .high
        } else {
            return .low
        }
    }

    private func currentPlaybackSettings() -> String {
        playbackSettingsSegmentedControl.selectedSegmentIndex == 0 ? "global" : "local"
    }

    @IBAction func closeTapped(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }

    // MARK: - Orientation

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        .portrait
    }

    // MARK: - Accessibility

    private func setupAccessibility() {
        // Speed control buttons
        minusBtn.accessibilityLabel = "Decrease Speed"//L10n.accessibilityPlayerEffectsDecreaseSpeed
        plusBtn.accessibilityLabel = "Increase Speed"//L10n.accessibilityPlayerEffectsIncreaseSpeed

        // Switches
        trimSilenceSwitch.accessibilityLabel = L10n.trimSilence
        volumeBoostSwitch.accessibilityLabel = L10n.volumeBoost

        // Trim silence amount control accessibility is handled by the custom control itself
        trimSilenceAmountControl.accessibilityLabel = L10n.trimSilence + " amount"
        trimSilenceAmountControl.accessibilityHint = "Swipe up or down to change"

        playbackSettingsSegmentedControl.accessibilityLabel = "Playback Effects Settings"

        // Set accessibility hints
        trimSilenceSwitch.accessibilityHint = L10n.playerEffectsTrimSilenceDetails
        volumeBoostSwitch.accessibilityHint = Settings.isVoiceBoostNEnabled
            ? L10n.volumeBoostNDescription
            : L10n.volumeBoostDescription

        // Configure view to allow VoiceOver navigation
        view.accessibilityViewIsModal = true
        setupAccessibilityOrder()
    }

    private func setupAccessibilityOrder(trimSilenceEnabled: Bool? = nil) {
        let isTrimSilenceEnabled = trimSilenceEnabled ?? trimSilenceSwitch.isOn
        // Create explicit accessibility navigation order
        var accessibilityElements: [Any] = []

        // Always include these elements in order
        if !playbackSettingsSegmentedControl.isHidden {
            accessibilityElements.append(playbackSettingsSegmentedControl!)
        }

        accessibilityElements.append(speedBtn!)
        accessibilityElements.append(minusBtn!)
        accessibilityElements.append(plusBtn!)
        accessibilityElements.append(trimSilenceSwitch!)

        // Only include trim silence amount control when it's enabled and visible
        if isTrimSilenceEnabled && !trimSilenceAmountControl.isHidden {
            accessibilityElements.append(trimSilenceAmountControl!)
        }

        accessibilityElements.append(volumeBoostSwitch!)

        view.accessibilityElements = accessibilityElements
    }

    private func updateSize() {
        let iconMetric = UIFontMetrics(forTextStyle: .largeTitle)
        let iconSize = max(24, iconMetric.scaledValue(for: 24))
        trimIcon.updateSizeConstraints(to: iconSize)
        speedIcon.updateSizeConstraints(to: iconSize)
        volumeIcon.updateSizeConstraints(to: iconSize)

        let timerSize = max(36, iconMetric.scaledValue(for: 36))
        speedBtn.updateSizeConstraints(width: 70, height: timerSize)

        updateColors()
    }
}
