import AVFoundation
import AVKit
import MediaPlayer
import PocketCastsServer
import PocketCastsUtils
import UIKit

class VideoViewController: SimpleNotificationsViewController, AVPictureInPictureControllerDelegate, UIGestureRecognizerDelegate {
    var willAttachPlayer: (() -> Void)?
    var willDeattachPlayer: (() -> Void)?

    /// Only the full screen button rotates a landscape video on a phone, tapping the video leaves the orientation alone.
    var rotatesToLandscape = false

    /// What the player was in when the video was opened, so opening it doesn't rotate the interface even if the phone is held in landscape.
    var orientationAtPresentation: UIInterfaceOrientation = .portrait

    private var controlsTintColor: UIColor { ThemeColor.contrast01(for: .extraDark) }

    @IBOutlet var routePickerView: PCRoutePickerView! {
        didSet {
            routePickerView.tintColor = controlsTintColor
            routePickerView.activeTintColor = ThemeColor.primaryIcon01Active(for: .extraDark)
            routePickerView.backgroundColor = UIColor.clear
        }
    }

    @IBOutlet var closeBtn: UIButton! {
        didSet {
            closeBtn.tintColor = controlsTintColor
        }
    }

    @IBOutlet var fillScreenBtn: UIButton! {
        didSet {
            fillScreenBtn.tintColor = controlsTintColor
        }
    }

    @IBOutlet var exitFullScreenBtn: UIButton! {
        didSet {
            exitFullScreenBtn.tintColor = controlsTintColor
            exitFullScreenBtn.accessibilityLabel = L10n.playerVideoExitFullScreen
        }
    }

    @IBOutlet var closeFileStackView: UIStackView!
    @IBOutlet var playPauseBtn: PlayPauseButton! {
        didSet {
            playPauseBtn.backgroundColor = UIColor.clear
            playPauseBtn.circleColor = UIColor.clear
            playPauseBtn.playButtonColor = controlsTintColor
        }
    }

    @IBOutlet var skipForwardBtn: SkipButton! {
        didSet {
            skipForwardBtn.skipBack = false
            skipForwardBtn.tintColor = controlsTintColor
            skipForwardBtn.longPressed = { [weak self] in
                self?.skipForwardLongPressed()
            }
        }
    }

    @IBOutlet var skipBackBtn: SkipButton! {
        didSet {
            skipBackBtn.skipBack = true
            skipBackBtn.tintColor = controlsTintColor
        }
    }

    @IBOutlet var timeSlider: TimeSlider! {
        didSet {
            timeSlider.delegate = self
            timeSlider.shouldPopupOnDrag = true
            timeSlider.topOffset = 0
            timeSlider.sidePadding = 38 as CGFloat
        }
    }

    @IBOutlet var timeElapsed: ThemeableLabel! {
        didSet {
            timeElapsed.style = .playerContrast02
            timeElapsed.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: UIFont.Weight.medium)
        }
    }

    @IBOutlet var timeRemaining: ThemeableLabel! {
        didSet {
            timeRemaining.style = .playerContrast02
            timeRemaining.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: UIFont.Weight.medium)
        }
    }

    var controlsDisabled = false
    var showHideTimer: Timer?
    var controlsShowing = true

    @IBOutlet var videoPlayerView: VideoPlayerView! {
        didSet {
            let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(videoViewDoubleTapped))
            doubleTapGesture.numberOfTapsRequired = 2

            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(videoViewTapped))
            tapGesture.numberOfTapsRequired = 1
            tapGesture.require(toFail: doubleTapGesture)

            let panGesture = UIPanGestureRecognizer(target: self, action: #selector(panGestureRecognizerHandler(_:)))
            panGesture.delegate = self
            videoPlayerView.addGestureRecognizer(doubleTapGesture)
            videoPlayerView.addGestureRecognizer(tapGesture)
            videoPlayerView.addGestureRecognizer(panGesture)
        }
    }

    @IBOutlet var pipButton: UIButton! {
        didSet {
            pipButton.tintColor = controlsTintColor
        }
    }

    #if APPCLIP
    @IBOutlet var castButton: UIButton! {
        didSet {
            castButton.tintColor = controlsTintColor
        }
    }
    #else
    @IBOutlet var castButton: PCGoogleCastButton! {
        didSet {
            castButton.tintColor = controlsTintColor
        }
    }
    #endif

    private var pipController: AVPictureInPictureController?
    @IBOutlet var controlsOverlay: UIView! {
        didSet {
            let panGesture = UIPanGestureRecognizer(target: self, action: #selector(panGestureRecognizerHandler(_:)))
            panGesture.delegate = self
            controlsOverlay.addGestureRecognizer(panGesture)

            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(videoViewTapped))
            controlsOverlay.addGestureRecognizer(tapGesture)
        }
    }

    deinit {
        teardownPictureInPicturePlayback()
    }

    override var prefersStatusBarHidden: Bool {
        true
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .black

        let skipBackAmount = Settings.skipBackTime
        skipBackBtn.skipAmount = skipBackAmount

        let skipFwdAmount = Settings.skipForwardTime
        skipForwardBtn.skipAmount = skipFwdAmount
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        attachPlayer()

        update()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        wasHeldInLandscape = UIDevice.current.orientation.isLandscape
        addUiNotificationObservers()
        if PlaybackManager.shared.isPlaying {
            startHideControlsTimer()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        willDeattachPlayer?()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        stopObservingVideoSize()
        videoPlayerView.player = nil
        removeAllCustomObservers()
    }

    // MARK: - Actions

    @IBAction func closeTapped(_ sender: Any) {
        dismiss(animated: true, completion: nil)
    }

    @IBAction func fillScreenTapped(_ sender: Any) {
        toggleFillScreen()
    }

    @IBAction func skipBackTapped(_ sender: Any) {
        if PlaybackManager.shared.isPlaying { startHideControlsTimer() }

        PlaybackManager.shared.skipBack()
    }

    @IBAction func playPauseTapped(_ sender: Any) {
        let currentlyPlaying = PlaybackManager.shared.isPlaying
        HapticsHelper.triggerPlayPauseHaptic()
        if currentlyPlaying {
            PlaybackManager.shared.pause()
            stopHideControlsTimer()
        } else {
            PlaybackManager.shared.play()
            startHideControlsTimer()
        }
    }

    @IBAction func skipForwardTapped(_ sender: Any) {
        if PlaybackManager.shared.isPlaying { startHideControlsTimer() }
        PlaybackManager.shared.skipForward()
    }

    private func skipForwardLongPressed() {
        guard let episode = PlaybackManager.shared.currentEpisode else { return }

        let options = OptionsPicker(title: nil, themeOverride: .dark)

        let markPlayedOption = OptionAction(label: L10n.markPlayedShort, icon: nil) {
            AnalyticsEpisodeHelper.shared.currentSource = .videoPlayerSkipForwardLongPress
            EpisodeManager.markAsPlayed(episode: episode, fireNotification: true)
        }
        options.addAction(action: markPlayedOption)

        if PlaybackManager.shared.queue.upNextCount() > 0 {
            let skipToNextAction = OptionAction(label: L10n.nextEpisode, icon: nil) {
                let currentlyPlayingEpisode = PlaybackManager.shared.currentEpisode
                PlaybackManager.shared.removeIfPlayingOrQueued(episode: currentlyPlayingEpisode, fireNotification: true, userInitiated: true)
            }
            options.addAction(action: skipToNextAction)
        }

        options.present(from: self)
    }

    // MARK: - Picture In Picture

    @IBAction func pictureInPictureTapped(_ sender: Any) {
        guard let pipController else { return }

        if pipController.isPictureInPictureActive {
            pipController.stopPictureInPicture()
        } else {
            pipController.startPictureInPicture()
        }
    }

    private func setupPictureInPicturePlayback() {
        if let videoPlayerView, AVPictureInPictureController.isPictureInPictureSupported() {
            pipController = AVPictureInPictureController(playerLayer: videoPlayerView.playerLayer)
            pipController?.delegate = self
            pipButton.isHidden = false
        } else {
            pipButton.isHidden = true
        }
    }

    private func teardownPictureInPicturePlayback() {
        if let pipController {
            pipController.delegate = nil
        }

        pipController = nil
    }

    // MARK: - AVPictureInPictureControllerDelegate

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        disableControls()
    }

    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        enableControls()
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        print("PiP Did Fail")
    }

    // MARK: - Event Handling

    private func addUiNotificationObservers() {
        addCustomObserver(Constants.Notifications.playbackProgress, selector: #selector(progressUpdated))
        addCustomObserver(Constants.Notifications.chapterSelectionChanged, selector: #selector(progressUpdated))
        addCustomObserver(Constants.Notifications.playbackStarted, selector: #selector(update))
        addCustomObserver(Constants.Notifications.videoPlaybackEngineSwitched, selector: #selector(videoPlaybackEngineSwitched))
        addCustomObserver(Constants.Notifications.playbackPaused, selector: #selector(update))
        addCustomObserver(Constants.Notifications.playbackEnded, selector: #selector(playbackFinished))
        addCustomObserver(Constants.Notifications.playbackTrackChanged, selector: #selector(trackChanged))
        addCustomObserver(Constants.Notifications.googleCastStatusChanged, selector: #selector(update))
        addCustomObserver(UIDevice.orientationDidChangeNotification, selector: #selector(deviceOrientationDidChange))
    }

    @objc private func playbackFinished() {
        dismiss(animated: true, completion: nil)
    }

    @objc private func progressUpdated() {
        if timeSlider.isScrubbing() || PlaybackManager.shared.isSeeking { return }

        updateUpTo(upTo: PlaybackManager.shared.currentTime, duration: PlaybackManager.shared.duration, moveSlider: true)
    }

    @objc private func trackChanged() {
        guard PlaybackManager.shared.currentEpisode != nil, PlaybackManager.shared.isCurrentEpisodeVideo else {
            dismiss(animated: true, completion: nil)
            return
        }

        // if we're on a different video we need to attach the new player, the old will most likely have been replaced in the transition
        attachPlayer()
        update()
    }

    @objc private func videoPlaybackEngineSwitched() {
        // grab the new player and attach it
        attachPlayer()
        update()
    }

    // MARK: - Updates

    @objc private func update() {
        updatePlayPauseButton()
        progressUpdated()
        updateFillScreenBtn()
    }

    private func updateFillScreenBtn() {
        let imageName = videoPlayerView.gravity == .resizeAspect ? "video-expand" : "video-collapse"
        fillScreenBtn.setImage(UIImage(named: imageName), for: .normal)
    }

    private func updatePlayPauseButton() {
        playPauseBtn.isPlaying = PlaybackManager.shared.isPlaying
    }

    func updateUpTo(upTo: TimeInterval, duration: TimeInterval, moveSlider: Bool) {
        let remaining = max(0, duration - upTo - PlaybackManager.shared.deselectedChapterDuration(after: upTo))
        updateTimeLabels(upTo: upTo, remaining: remaining)

        if moveSlider {
            timeSlider.totalDuration = duration
            timeSlider.currentTime = upTo
        }
    }

    private func attachPlayer() {
        willAttachPlayer?()
        videoPlayerView.player = PlaybackManager.shared.internalPlayerForVideoPlayback()
        observeVideoSize()
        setupPictureInPicturePlayback()
    }

    private func updateTimeLabels(upTo: TimeInterval, remaining: TimeInterval) {
        timeElapsed.text = TimeFormatter.shared.playTimeFormat(time: upTo)
        timeRemaining.text = "-\(TimeFormatter.shared.playTimeFormat(time: remaining))"
    }

    func toggleFillScreen() {
        videoPlayerView.gravity = videoPlayerView.gravity == .resizeAspect ? .resizeAspectFill : .resizeAspect
        updateFillScreenBtn()
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }

    // MARK: - Orientation

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        isLandscapeVideoOnPhone ? .landscape : .allButUpsideDown
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        isLandscapeVideoOnPhone ? preferredLandscapeOrientation : orientationAtPresentation
    }

    private var isLandscapeVideoOnPhone: Bool {
        rotatesToLandscape && isLandscapeVideo && (traitCollection.horizontalSizeClass == .compact || traitCollection.verticalSizeClass == .compact)
    }

    /// Asked for before we're presented, while the player is still attached to the video in the player.
    private lazy var isLandscapeVideo = Self.isLandscape(currentVideoSize) ?? false

    /// Matches the way the device is being held, if it's already being held in landscape.
    /// `UIDeviceOrientation` and `UIInterfaceOrientation` name the two landscapes opposite ways.
    private var preferredLandscapeOrientation: UIInterfaceOrientation {
        UIDevice.current.orientation == .landscapeRight ? .landscapeLeft : .landscapeRight
    }

    private var currentVideoSize: CGSize? {
        (videoPlayerView?.player ?? PlaybackManager.shared.internalPlayerForVideoPlayback())?.currentItem?.presentationSize
    }

    private var videoSizeObserver: NSKeyValueObservation?
    private weak var observedItem: AVPlayerItem?

    /// A stream's size isn't known until the item is ready, and `attachPlayer` runs again for every
    /// track change, so watch each new item until it tells us how big it is.
    private func observeVideoSize() {
        let item = videoPlayerView.player?.currentItem

        guard item !== observedItem else { return }

        observedItem = item
        videoSizeObserver = item?.observe(\.presentationSize, options: [.initial, .new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.updateSupportedOrientations()
            }
        }
    }

    private func stopObservingVideoSize() {
        videoSizeObserver = nil
        observedItem = nil
    }

    private func updateSupportedOrientations() {
        guard let isLandscapeVideo = Self.isLandscape(currentVideoSize) else { return }

        // We know this item's size now, `observedItem` keeps us from watching it again.
        videoSizeObserver = nil

        guard isLandscapeVideo != self.isLandscapeVideo else { return }

        self.isLandscapeVideo = isLandscapeVideo
        setNeedsUpdateOfSupportedInterfaceOrientations()
        presentingViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    static var isPlayingLandscapeVideo: Bool {
        isLandscape(PlaybackManager.shared.internalPlayerForVideoPlayback()?.currentItem?.presentationSize) ?? false
    }

    private var wasHeldInLandscape = false

    @objc private func deviceOrientationDidChange() {
        let orientation = UIDevice.current.orientation

        if orientation.isLandscape {
            wasHeldInLandscape = true
        } else if orientation == .portrait, wasHeldInLandscape, isLandscapeVideoOnPhone, pipController?.isPictureInPictureActive != true {
            dismiss(animated: true)
        }
    }

    private static func isLandscape(_ videoSize: CGSize?) -> Bool? {
        guard let videoSize, videoSize.width > 0, videoSize.height > 0 else { return nil }

        return videoSize.width > videoSize.height
    }

    // MARK: - Swipe to close

    // The closeOverlay and controlOverlay are anchored to the safe area
    // when we move the view the overlays flicker
    // To prevent this, anchor to the view instead of the safe area
    var initialTouchPoint = CGPoint.zero

    private static let pullDownThreshold: CGFloat = 100

    /// The zoom transition brings its own interactive dismissal, so we leave the swipe to it.
    private var usesZoomTransition: Bool {
        if #available(iOS 18.0, *) {
            return preferredTransition != nil
        }

        return false
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if timeSlider.isScrubbing() { return false }

        guard let recognizer = gestureRecognizer as? UIPanGestureRecognizer else { return true }

        if usesZoomTransition { return false }

        let velocity = recognizer.velocity(in: view)
        let vertical = abs(velocity.y) > abs(velocity.x)

        if !vertical { return false }

        return velocity.y > 0 // we are only looking for swipe down gestures
    }

    @IBOutlet var closeToViewTopConstraint: NSLayoutConstraint!
    @IBOutlet var closeToSafeTopConstraint: NSLayoutConstraint!

    @IBAction func panGestureRecognizerHandler(_ sender: UIPanGestureRecognizer) {
        let touchPoint = sender.location(in: view?.window)

        if sender.state == UIGestureRecognizer.State.began {
            initialTouchPoint = touchPoint

            closeToViewTopConstraint.constant = closeFileStackView.frame.minY
            closeToSafeTopConstraint.isActive = false
            closeToViewTopConstraint.isActive = true
        } else if sender.state == UIGestureRecognizer.State.changed {
            if touchPoint.y - initialTouchPoint.y > 0 {
                view.frame = CGRect(x: 0, y: touchPoint.y - initialTouchPoint.y, width: view.frame.size.width, height: view.frame.size.height)
            }
        } else if sender.state == UIGestureRecognizer.State.ended || sender.state == UIGestureRecognizer.State.cancelled {
            if touchPoint.y - initialTouchPoint.y > VideoViewController.pullDownThreshold {
                videoPlayerView.isHidden = true
                dismiss(animated: true, completion: nil)
            } else {
                UIView.animate(withDuration: 0.3, animations: {
                    self.view.frame = CGRect(x: 0, y: 0, width: self.view.frame.size.width, height: self.view.frame.size.height)
                }, completion: { (_: Bool) in
                    self.view.frame = CGRect(x: 0, y: 0, width: self.view.frame.size.width, height: self.view.frame.size.height)
                    self.closeToSafeTopConstraint.isActive = true
                    self.closeToViewTopConstraint.isActive = false
                })
            }
        }
    }
}
