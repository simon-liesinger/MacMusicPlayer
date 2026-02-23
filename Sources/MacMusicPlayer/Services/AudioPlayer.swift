import AVFoundation
import MediaPlayer

class AudioPlayer {
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let mixer = AVAudioMixerNode()
    private var audioFile: AVAudioFile?
    private weak var appState: AppState?
    private var positionTimer: Timer?
    private var sampleRate: Double = 44100
    private var totalFrames: AVAudioFramePosition = 0
    private var startingFrame: AVAudioFramePosition = 0

    init(appState: AppState) {
        self.appState = appState
        setupEngine()
        setupRemoteCommands()
    }

    private func setupEngine() {
        engine.attach(playerNode)
        engine.attach(mixer)
        engine.connect(playerNode, to: mixer, format: nil)
        engine.connect(mixer, to: engine.mainMixerNode, format: nil)
        do {
            try engine.start()
        } catch {
            print("Failed to start audio engine: \(error)")
        }
    }

    func playCurrentSong() {
        guard let state = appState,
              !state.playQueue.isEmpty,
              state.currentSongIndex < state.playQueue.count,
              let playlist = state.currentPlaylist else { return }

        let song = state.playQueue[state.currentSongIndex]
        let fileURL = state.dataStore.absolutePath(for: song, in: playlist)

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            print("File not found: \(fileURL.path)")
            return
        }

        do {
            let file = try AVAudioFile(forReading: fileURL)
            audioFile = file
            sampleRate = file.processingFormat.sampleRate
            totalFrames = file.length
            startingFrame = 0

            playerNode.stop()

            if !engine.isRunning {
                try engine.start()
            }

            playerNode.scheduleFile(file, at: nil) { [weak self] in
                DispatchQueue.main.async {
                    self?.onPlaybackComplete()
                }
            }
            playerNode.play()

            state.currentSong = song
            state.isPlaying = true
            state.duration = Double(totalFrames) / sampleRate
            state.position = 0

            updateNormalization()
            startPositionUpdates()
            updateNowPlayingInfo()
        } catch {
            print("Failed to play \(fileURL.path): \(error)")
        }
    }

    func togglePlayPause() {
        guard let state = appState else { return }
        if state.isPlaying {
            playerNode.pause()
            state.isPlaying = false
        } else {
            if !engine.isRunning {
                try? engine.start()
            }
            playerNode.play()
            state.isPlaying = true
        }
        updateNowPlayingInfo()
    }

    func seek(to time: TimeInterval) {
        guard let file = audioFile, let state = appState else { return }
        let targetFrame = AVAudioFramePosition(time * sampleRate)
        let clampedFrame = max(0, min(targetFrame, totalFrames - 1))
        let remainingFrames = AVAudioFrameCount(totalFrames - clampedFrame)
        guard remainingFrames > 0 else { return }

        let wasPlaying = state.isPlaying
        playerNode.stop()
        startingFrame = clampedFrame

        playerNode.scheduleSegment(file, startingFrame: clampedFrame, frameCount: remainingFrames, at: nil) { [weak self] in
            DispatchQueue.main.async {
                self?.onPlaybackComplete()
            }
        }

        if wasPlaying {
            playerNode.play()
        }
        state.position = time
        updateNowPlayingInfo()
    }

    func stop() {
        playerNode.stop()
        positionTimer?.invalidate()
        positionTimer = nil
        appState?.isPlaying = false
        appState?.currentSong = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func updateNormalization() {
        guard let state = appState else { return }
        if state.normalizeEnabled, let loudness = state.currentSong?.loudnessDb {
            let targetDb: Float = -20.0
            let gainDb = min(max(targetDb - loudness, -6.0), 12.0)
            let linearGain = pow(10.0, gainDb / 20.0)
            mixer.outputVolume = linearGain
        } else {
            mixer.outputVolume = 1.0
        }
    }

    private func onPlaybackComplete() {
        guard let state = appState else { return }
        // Only auto-advance if we're still actually at the end (not from a seek)
        if state.isPlaying {
            state.skipNext()
        }
    }

    private func startPositionUpdates() {
        positionTimer?.invalidate()
        positionTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updatePosition()
        }
    }

    private func updatePosition() {
        guard let state = appState,
              let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else { return }

        let currentFrame = startingFrame + playerTime.sampleTime
        let currentTime = Double(currentFrame) / sampleRate
        state.position = max(0, min(currentTime, state.duration))

        // Periodically update Now Playing info for position sync
        updateNowPlayingInfo()
    }

    // MARK: - Media Keys & Now Playing

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.addTarget { [weak self] _ in
            self?.appState?.audioPlayer?.togglePlayPause()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.appState?.audioPlayer?.togglePlayPause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.appState?.audioPlayer?.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.appState?.skipNext()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.appState?.skipPrevious()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: event.positionTime)
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let state = appState else { return }
        var info = [String: Any]()
        info[MPMediaItemPropertyTitle] = state.currentSong?.title ?? ""
        info[MPMediaItemPropertyArtist] = state.currentSong?.artist ?? ""
        info[MPMediaItemPropertyPlaybackDuration] = state.duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = state.position
        info[MPNowPlayingInfoPropertyPlaybackRate] = state.isPlaying ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
