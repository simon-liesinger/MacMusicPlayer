import SwiftUI

struct NowPlayingView: View {
    @Environment(AppState.self) var appState
    @Environment(\.dismiss) var dismiss
    @State private var isSeeking = false
    @State private var seekPosition: TimeInterval = 0

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.down")
                        .font(.title3)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: {
                    appState.normalizeEnabled.toggle()
                    appState.audioPlayer?.updateNormalization()
                }) {
                    Image(systemName: appState.normalizeEnabled ? "speaker.wave.3.fill" : "speaker.wave.3")
                        .foregroundStyle(appState.normalizeEnabled ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help("Volume Normalization")
            }
            .padding(.horizontal)

            Spacer()

            // Album art placeholder
            RoundedRectangle(cornerRadius: 12)
                .fill(.quaternary)
                .frame(width: 250, height: 250)
                .overlay {
                    Image(systemName: "music.note")
                        .font(.system(size: 80))
                        .foregroundStyle(.tertiary)
                }

            // Song info
            VStack(spacing: 4) {
                Text(appState.currentSong?.title ?? "Not Playing")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(appState.currentSong?.artist ?? "")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal)

            // Seek slider
            VStack(spacing: 4) {
                Slider(
                    value: .init(
                        get: { isSeeking ? seekPosition : appState.position },
                        set: { newValue in
                            isSeeking = true
                            seekPosition = newValue
                        }
                    ),
                    in: 0...max(appState.duration, 1),
                    onEditingChanged: { editing in
                        if !editing {
                            appState.audioPlayer?.seek(to: seekPosition)
                            isSeeking = false
                        }
                    }
                )

                HStack {
                    Text(formatTime(isSeeking ? seekPosition : appState.position))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                    Text(formatTime(appState.duration))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 32)

            // Playback controls
            HStack(spacing: 32) {
                Button(action: { appState.toggleShuffle() }) {
                    Image(systemName: "shuffle")
                        .font(.title3)
                        .foregroundStyle(appState.shuffleEnabled ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)

                Button(action: { appState.skipPrevious() }) {
                    Image(systemName: "backward.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(!appState.hasPrevious)

                Button(action: { appState.audioPlayer?.togglePlayPause() }) {
                    Image(systemName: appState.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 50))
                }
                .buttonStyle(.plain)

                Button(action: { appState.skipNext() }) {
                    Image(systemName: "forward.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(!appState.hasNext)

                Button(action: { appState.toggleRepeat() }) {
                    Image(systemName: "repeat")
                        .font(.title3)
                        .foregroundStyle(appState.repeatEnabled ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }

            Spacer()
        }
        .padding()
        .frame(width: 400, height: 550)
    }
}
