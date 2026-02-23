import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) var appState
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Text("Settings").font(.headline)

            GroupBox("yt-dlp") {
                HStack {
                    if appState.ytDlpPath.isEmpty {
                        Image(systemName: "xmark.circle")
                            .foregroundStyle(.red)
                        Text("Not found")
                    } else {
                        Image(systemName: "checkmark.circle")
                            .foregroundStyle(.green)
                        Text(appState.ytDlpPath)
                            .font(.caption)
                    }
                    Spacer()
                    Button("Refresh") {
                        appState.findYtDlp()
                    }
                }
                .padding(.vertical, 4)
            }

            GroupBox("Spotify API") {
                VStack(alignment: .leading, spacing: 8) {
                    if appState.isSpotifyApiConfigured {
                        HStack {
                            Image(systemName: "checkmark.circle")
                                .foregroundStyle(.green)
                            Text("Connected")
                            Spacer()
                            Button("Disconnect") {
                                appState.clearSpotifyCredentials()
                            }
                        }
                    } else {
                        Text("Not configured")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Button("Close") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(20)
        .frame(width: 400)
    }
}
