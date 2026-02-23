import SwiftUI

struct NowPlayingBar: View {
    @Environment(AppState.self) var appState
    @Binding var showFullView: Bool

    var body: some View {
        VStack(spacing: 0) {
            Divider()

            // Thin progress bar
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * progress, height: 2)
            }
            .frame(height: 2)

            HStack(spacing: 12) {
                Image(systemName: "music.note")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 1) {
                    Text(appState.currentSong?.title ?? "")
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    Text(appState.currentSong?.artist ?? "")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button(action: { appState.audioPlayer?.togglePlayPause() }) {
                    Image(systemName: appState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                }
                .buttonStyle(.plain)

                Button(action: { appState.skipNext() }) {
                    Image(systemName: "forward.fill")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .onTapGesture {
                showFullView = true
            }
        }
        .background(.bar)
    }

    private var progress: Double {
        guard appState.duration > 0 else { return 0 }
        return appState.position / appState.duration
    }
}
