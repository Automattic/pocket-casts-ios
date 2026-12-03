import AudioUnit
import AVFoundation
import PocketCastsDataModel
import PocketCastsUtils
import SJUtils
import UIKit

/// The part of `AVAudioEngine` that `EffectsPlayer` needs to start playback, so tests can stand in an engine that fails to start.
protocol AudioEngineStarting {
    var isRunning: Bool { get }

    func prepare()
    func start() throws
}

extension AVAudioEngine: AudioEngineStarting {}

class EffectsPlayer: PlaybackProtocol, Hashable {
    enum EngineStartError: LocalizedError {
        case notRunning

        var errorDescription: String? {
            "AVAudioEngine reported not running"
        }
    }

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?

    private var timePitch: AVAudioUnitTimePitch?
    private var playbackSpeed = 0 as Double // AVAudioUnitTimePitch seems to not like us querying the rate sometimes, so store that as a separate variable

    private var audioMixerNode: AVAudioMixerNode?

    // for volume boost
    private var highPassFilter: AVAudioUnitEffect?
    private var dynamicsProcessor: AVAudioUnitEffect?
    private var peakLimiter: AVAudioUnitEffect?
    private let useVoiceBoostN = Mutex(false)
    private var audioFileSampleRate: Double = 0

    private var playBufferManager: PlayBufferManager?
    private var audioReadTask: AudioReadTask?
    private var audioPlayTask: AudioPlayTask?
    private var audioFile: AVAudioFile?

    private var effects = PlaybackEffects()

    private let shouldKeepPlaying = Mutex(false)
    private var haveFiredDurationNotification = false

    private let aboutToPlay = Mutex(false)
    private var episodePath: String?
    private var episode: BaseEpisode?
    private var cachedFrameCount = 0 as Int64

    private var seeking = false
    private var lastSeekTime = 0 as TimeInterval

    // this lock is to avoid race conditions where you're destroying the player while in the middle of setting it up (since the play method does its work asynchronously)
    private lazy var playerLock = NSLock()

    private let serialSeekQueue = DispatchQueue(label: "effectsplayer.serial.queue")

    @MainActor
    private lazy var episodeArtwork = EpisodeArtwork()

    // MARK: - PlaybackProtocol Impl

    func loadEpisode(_ episode: BaseEpisode) {
        episodePath = episode.pathToDownloadedFile(pathFinder: DownloadManager.shared)
        let podcastUuid = episode.parentIdentifier()
        let episodeUuid = episode.uuid
        Task { @MainActor in
            episodeArtwork.loadEmbeddedImage(asset: nil, podcastUuid: podcastUuid, episodeUuid: episodeUuid)
        }
        self.episode = episode
    }

    var isReadyToPlay: Bool {
        audioReadTask != nil && audioPlayTask != nil
    }

    var isPlaying: Bool {
        if aboutToPlay.value { return true }

        if let player {
            return player.isPlaying
        }

        return false
    }

    func play(completion: (() -> Void)?) {
        aboutToPlay.value = true
        shouldKeepPlaying.value = true

        DispatchQueue.global().async { [weak self] in
            guard let strongSelf = self, let episode = strongSelf.episode else { return }

            strongSelf.playerLock.lock()

            strongSelf.engine = AVAudioEngine()
            strongSelf.player = AVAudioPlayerNode()
            strongSelf.engine?.attach(strongSelf.player!)

            strongSelf.effects = PlaybackManager.shared.effects
            strongSelf.playBufferManager = PlayBufferManager()

            // Set useVoiceBoostN before setVolumeBoostSettings so bypass is configured correctly
            strongSelf.useVoiceBoostN.value = Settings.isVoiceBoostNEnabled && strongSelf.effects.volumeBoost

            strongSelf.audioMixerNode = strongSelf.createAudioMixerNode()
            strongSelf.engine?.attach(strongSelf.audioMixerNode!)

            // volume boost effects
            strongSelf.highPassFilter = strongSelf.createHighPassUnit()
            strongSelf.engine?.attach(strongSelf.highPassFilter!)

            strongSelf.dynamicsProcessor = strongSelf.createDynamicsProcessorUnit()
            strongSelf.engine?.attach(strongSelf.dynamicsProcessor!)

            strongSelf.peakLimiter = strongSelf.createPeakLimiterUnit()
            strongSelf.engine?.attach(strongSelf.peakLimiter!)
            strongSelf.setVolumeBoostSettings()

            strongSelf.timePitch = strongSelf.createTimePitchUnit()
            strongSelf.playbackSpeed = 1.0
            strongSelf.timePitch?.rate = 1.0
            strongSelf.engine?.attach(strongSelf.timePitch!)

            let fileURL = URL(fileURLWithPath: strongSelf.episodePath!)
            do {
                strongSelf.audioFile = try AVAudioFile(forReading: fileURL, commonFormat: AVAudioCommonFormat.pcmFormatFloat32, interleaved: false)

                // AVAudioFile.length is an expensive operation (often in the seconds) so here we attempt to load a cached value instead
                strongSelf.cachedFrameCount = DataManager.shared.findFrameCount(episode: episode)
                if strongSelf.cachedFrameCount == 0 {
                    // we haven't cached a frame count for this episode, do that now
                    strongSelf.cachedFrameCount = strongSelf.audioFile!.length
                    if strongSelf.cachedFrameCount == 0 {
                        // If don't have a frameCount we cannot use the effect player
                        throw AVError(_nsError: NSError(domain: AVFoundationErrorDomain, code: AVError.fileFailedToParse.rawValue))
                    }
                    DataManager.shared.saveFrameCount(episode: episode, frameCount: strongSelf.cachedFrameCount)
                }
            } catch {
                strongSelf.playerLock.unlock()
                PlaybackManager.shared.playbackDidFail(error: .fileCorrupted(logMessage: error.localizedDescription), fallbackToDefaultPlayer: true)
                return
            }

            // iOS 16 has an issue in which if the conditions below are met, the playback will fail:
            // Audio file has a single channel and spatial audio is enabled
            // In order to prevent this issue, we create a two channel format and inside
            // `AudioReadTask` we convert the mono segments to stereo
            // For more info, see: https://github.com/Automattic/pocket-casts-ios/issues/62
            var format: AVAudioFormat
            if let audioFile = strongSelf.audioFile,
               audioFile.processingFormat.channelCount == 1,
               let twoChannelsFormat = AVAudioFormat(standardFormatWithSampleRate: audioFile.processingFormat.sampleRate, channels: 2) {
                FileLog.shared.addMessage("EffectsPlayer: converting mono to stereo")
                format = twoChannelsFormat
            } else {
                format = strongSelf.audioFile!.processingFormat
            }

            strongSelf.engine?.connect(strongSelf.player!, to: strongSelf.audioMixerNode!, format: format)
            strongSelf.engine?.connect(strongSelf.audioMixerNode!, to: strongSelf.timePitch!, format: format)
            strongSelf.engine?.connect(strongSelf.timePitch!, to: strongSelf.highPassFilter!, format: format)
            strongSelf.engine?.connect(strongSelf.highPassFilter!, to: strongSelf.dynamicsProcessor!, format: format)
            strongSelf.engine?.connect(strongSelf.dynamicsProcessor!, to: strongSelf.peakLimiter!, format: format)
            strongSelf.engine?.connect(strongSelf.peakLimiter!, to: strongSelf.engine!.outputNode, format: format)

            // Store sample rate for AudioReadTask (useVoiceBoostN already set above)
            strongSelf.audioFileSampleRate = strongSelf.audioFile!.fileFormat.sampleRate

            do {
                try strongSelf.startReadAndPlayThreads()
            } catch {
                strongSelf.playerLock.unlock()
                PlaybackManager.shared.playbackDidFail(error: .fileCorrupted(logMessage: error.localizedDescription), fallbackToDefaultPlayer: true)
                return
            }
            do {
                guard let engine = strongSelf.engine else { throw EngineStartError.notRunning }
                try Self.start(engine)
            } catch {
                strongSelf.playerLock.unlock()
                // The file opened and its read and play threads started, so an engine that won't start says nothing about the file.
                // Hand the episode to the default player instead of stopping with the corrupted file message.
                PlaybackManager.shared.playbackDidFail(error: .fileCorrupted(logMessage: error.localizedDescription), fallbackToDefaultPlayer: true)
                return
            }

            do {
                try SJCommonUtils.catchException {
                    strongSelf.player?.play()
                }
            } catch {
                FileLog.shared.addMessage("EffectsPlayer: failed to start playback: \(error)")
                strongSelf.playerLock.unlock()
                PlaybackManager.shared.pause(userInitiated: false)
                completion?()
                return
            }

            strongSelf.playerLock.unlock()

            completion?()

            if strongSelf.haveFiredDurationNotification == false {
                strongSelf.haveFiredDurationNotification = true

                PlaybackManager.shared.playerDidCalculateDuration()
            }

            self?.aboutToPlay.value = false
        }
    }

    func pause() {
        shouldKeepPlaying.value = false
        aboutToPlay.value = false

        PlaybackManager.shared.playerDidRequestTermination()
    }

    var playbackRate: Double {
        playbackSpeed
    }

    func setPlaybackRate(_ rate: Double) {
        if let timePitch {
            playbackSpeed = rate
            timePitch.rate = Float(rate)
        }
    }

    func seekTo(_ time: TimeInterval, completion: (() -> Void)?) {
        guard let readOperation = audioReadTask else { return }

        serialSeekQueue.async { [weak self] in
            guard let self else { return }

            lastSeekTime = max(0.1, time)
            seeking = true
            readOperation.seekTo(time, completion: { [weak self] seekedToEnd in
                if !seekedToEnd {
                    completion?()
                } else if !(self?.playBufferManager?.haveNotifiedPlayer.value ?? false) {
                    self?.playBufferManager?.haveNotifiedPlayer.value = true
                    FileLog.shared.addMessage("EffectsPlayer seeked passed end of episode, calling finished playing")
                    PlaybackManager.shared.playerDidFinishPlayingEpisode()
                }

                self?.seeking = false
            })
        }
    }

    var currentTime: TimeInterval {
        if seeking {
            return lastSeekTime
        }

        if let audioFile, let curFrame = currentFrame() {
            return Double(curFrame) / audioFile.fileFormat.sampleRate
        }

        return -1
    }

    private func currentFrame() -> AVAudioFramePosition? {
        if let audioPlayTask {
            return audioPlayTask.lastFrameRendered()
        }

        return nil
    }

    var duration: TimeInterval {
        if let audioFile {
            return (Double(cachedFrameCount) / audioFile.fileFormat.sampleRate)
        }

        return -1
    }

    func effectsDidChange() {
        effects = PlaybackManager.shared.effects

        audioReadTask?.setTrimSilence(effects.trimSilence)
        playbackSpeed = effects.playbackSpeed
        timePitch?.rate = Float(playbackSpeed)

        // Update VoiceBoostN flag for dynamic switching
        let shouldUseVoiceBoostN = Settings.isVoiceBoostNEnabled && effects.volumeBoost
        if shouldUseVoiceBoostN != useVoiceBoostN.value {
            useVoiceBoostN.value = shouldUseVoiceBoostN
            FileLog.shared.addMessage("[EffectsPlayer] VoiceBoostN flag changed to \(shouldUseVoiceBoostN)")
        }

        setVolumeBoostSettings()
    }

    func endPlayback(permanent: Bool) {
        playerLock.lock()
        defer { playerLock.unlock() }

        shouldKeepPlaying.value = false
        aboutToPlay.value = false

        audioReadTask?.shutdown()
        audioPlayTask?.shutdown()
        playBufferManager?.removeAll()

        if isPlaying {
            player?.pause()
        }

        player?.stop()

        engine?.stop()
    }

    var supportsGoogleCast: Bool {
        false
    }

    // we only ever play downloaded content, so we're never buffering or worry about future buffer
    var isBuffering: Bool {
        false
    }

    var futureBufferAvailable: TimeInterval {
        duration - currentTime
    }

    var shouldBePlaying: Bool {
        shouldKeepPlaying.value
    }

    var internalPlayerForVideoPlayback: AVPlayer? {
        nil
    }

    // MARK: - Handle interruptions

    func interruptionDidStart() {
        // AVAudioEngine doesn't handle interruptions as natively as AVPlayer, so we pause manually here to spin things down
        pause()
    }

    func routeDidChange(shouldPause: Bool) {
        shouldKeepPlaying.withLock { $0 = $0 && !shouldPause }

        // when this is called, the engine has detected an interruption like a route change. Because this happens on things like bluetooth connect, and not just disconnect, we deal with it here.
        // The audio engine has shut down at this point, so we call pause to destroy all our current state and play to restore it all if we should still be playing
        if shouldKeepPlaying.value, !PlaybackManager.shared.isInterruptionInProgress {
            PlaybackManager.shared.pause(userInitiated: false)
            PlaybackManager.shared.play(userInitiated: false)
        } else if !shouldKeepPlaying.value {
            PlaybackManager.shared.pause(userInitiated: false)
        }
    }

    // MARK: - Helper methods

    /// Starts the engine, trying again when an attempt throws or leaves the engine stopped.
    /// Throws what the last attempt failed with.
    static func start(_ engine: AudioEngineStarting, attempts: Int = 2) throws {
        var lastError: Error = EngineStartError.notRunning

        for attempt in 1 ... max(attempts, 1) {
            do {
                engine.prepare()
                try engine.start()

                // there seem to be cases where the above call succeeds but the engine isn't actually started. Handle that here
                guard engine.isRunning else { throw EngineStartError.notRunning }

                if attempt > 1 {
                    FileLog.shared.addMessage("EffectsPlayer: engine started on attempt \(attempt)")
                }
                return
            } catch {
                lastError = error
                FileLog.shared.addMessage("EffectsPlayer: engine failed to start, attempt \(attempt) of \(attempts): \(error.localizedDescription)")
            }
        }

        throw lastError
    }

    private func startReadAndPlayThreads() throws {
        // just in case there are any running
        audioReadTask?.shutdown()
        audioPlayTask?.shutdown()

        guard let audioFile, let player, let playBufferManager else { return }
        let requiredStartTime = PlaybackManager.shared.requiredStartingPosition()
        audioReadTask = try AudioReadTask(trimSilence: effects.trimSilence, audioFile: audioFile, outputFormat: audioFile.processingFormat, bufferManager: playBufferManager, playPositionHint: requiredStartTime, frameCount: cachedFrameCount, useVoiceBoostN: { [weak self] in self?.useVoiceBoostN.value ?? false }, sampleRate: audioFileSampleRate)
        audioPlayTask = AudioPlayTask(player: player, bufferManager: playBufferManager)

        audioReadTask?.startup()
        audioPlayTask?.startup()

        PlaybackManager.shared.playerDidFinishPreparing()
    }

    private func setVolumeBoostSettings() {
        let shouldBypassLegacy = !effects.volumeBoost || useVoiceBoostN.value
        if shouldBypassLegacy {
            // Bypass existing effects when VoiceBoostN handles it or volumeBoost off
            peakLimiter?.bypass = true
            highPassFilter?.bypass = true
            dynamicsProcessor?.bypass = true
            if effects.volumeBoost && useVoiceBoostN.value {
                FileLog.shared.addMessage("[EffectsPlayer] Volume boost enabled with VoiceBoostN - bypassing legacy AudioUnit chain")
            } else if !effects.volumeBoost {
                FileLog.shared.addMessage("[EffectsPlayer] Volume boost disabled - bypassing all effects")
            }
        } else {
            setFloatParameter(highPassFilter?.audioUnit, key: kHipassParam_CutoffFrequency, value: 180)
            setFloatParameter(highPassFilter?.audioUnit, key: kHipassParam_Resonance, value: 0)
            highPassFilter?.bypass = false

            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_Threshold, value: -41)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_HeadRoom, value: 40)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_ExpansionRatio, value: 1)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_ExpansionThreshold, value: -100)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_AttackTime, value: 0.05)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_ReleaseTime, value: 0.2)

            // This variable was renamed in Xcode 13, iOS 15. Include this check so it still compiles in Xcode 12
            #if swift(<5.5)
                setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_MasterGain, value: 0)
            #else
                setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_OverallGain, value: 0)
            #endif

            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_CompressionAmount, value: 0)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_InputAmplitude, value: -120)
            setFloatParameter(dynamicsProcessor?.audioUnit, key: kDynamicsProcessorParam_OutputAmplitude, value: -120)
            dynamicsProcessor?.bypass = false

            setFloatParameter(peakLimiter?.audioUnit, key: kLimiterParam_AttackTime, value: 0.002)
            setFloatParameter(peakLimiter?.audioUnit, key: kLimiterParam_DecayTime, value: 0.005)
            setFloatParameter(peakLimiter?.audioUnit, key: kLimiterParam_PreGain, value: 11)
            peakLimiter?.bypass = false
        }
    }

    // MARK: - Audio Units

    private func setFloatParameter(_ audioUnit: AudioUnit?, key: AudioUnitParameterID, value: Float) {
        if let audioUnit {
            AudioUnitSetParameter(audioUnit, key, kAudioUnitScope_Global, 0, value, 0)
        }
    }

    private func createAudioMixerNode() -> AVAudioMixerNode {
        return AVAudioMixerNode()
    }

    private func createTimePitchUnit() -> AVAudioUnitTimePitch {
        var componentDescription = AudioComponentDescription()
        componentDescription.componentType = kAudioUnitType_FormatConverter
        componentDescription.componentSubType = kAudioUnitSubType_AUiPodTimeOther
        componentDescription.componentManufacturer = kAudioUnitManufacturer_Apple

        return AVAudioUnitTimePitch(audioComponentDescription: componentDescription)
    }

    private func createHighPassUnit() -> AVAudioUnitEffect {
        var componentDescription = AudioComponentDescription()
        componentDescription.componentType = kAudioUnitType_Effect
        componentDescription.componentSubType = kAudioUnitSubType_HighPassFilter
        componentDescription.componentManufacturer = kAudioUnitManufacturer_Apple

        return AVAudioUnitEffect(audioComponentDescription: componentDescription)
    }

    private func createDynamicsProcessorUnit() -> AVAudioUnitEffect {
        var componentDescription = AudioComponentDescription()
        componentDescription.componentType = kAudioUnitType_Effect
        componentDescription.componentSubType = kAudioUnitSubType_DynamicsProcessor
        componentDescription.componentManufacturer = kAudioUnitManufacturer_Apple

        return AVAudioUnitEffect(audioComponentDescription: componentDescription)
    }

    private func createPeakLimiterUnit() -> AVAudioUnitEffect {
        var componentDescription = AudioComponentDescription()
        componentDescription.componentType = kAudioUnitType_Effect
        componentDescription.componentSubType = kAudioUnitSubType_PeakLimiter
        componentDescription.componentManufacturer = kAudioUnitManufacturer_Apple

        return AVAudioUnitEffect(audioComponentDescription: componentDescription)
    }

    // MARK: Hashable

    static func == (lhs: EffectsPlayer, rhs: EffectsPlayer) -> Bool {
        ObjectIdentifier(lhs) == ObjectIdentifier(rhs)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }

    // MARK: - Volume

    func setVolume(_ volume: Float) {
        audioMixerNode?.outputVolume = volume
    }

    var currentAudioLevel: Float {
        // TODO: needs to be implemented here
        return 0
    }
}
