import SwiftUI

@main
struct MacMusicPlayerApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .frame(minWidth: 800, minHeight: 500)
                .onAppear {
                    if appState.audioPlayer == nil {
                        appState.audioPlayer = AudioPlayer(appState: appState)
                    }
                }
        }
        .defaultSize(width: 1000, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Playlist") {
                    NotificationCenter.default.post(name: .newPlaylist, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Import from Spotify...") {
                    NotificationCenter.default.post(name: .importSpotify, object: nil)
                }
                .keyboardShortcut("i", modifiers: .command)

                Divider()

                Button("Open Files...") {
                    NotificationCenter.default.post(name: .openFiles, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
            }

            CommandMenu("Playback") {
                Button("Play / Pause") {
                    appState.audioPlayer?.togglePlayPause()
                }
                .keyboardShortcut(" ", modifiers: [])

                Button("Next Track") {
                    appState.skipNext()
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)

                Button("Previous Track") {
                    appState.skipPrevious()
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)

                Divider()

                Button("Shuffle") {
                    appState.toggleShuffle()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Button("Repeat") {
                    appState.toggleRepeat()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Divider()

                Button("Volume Normalization") {
                    appState.normalizeEnabled.toggle()
                    appState.audioPlayer?.updateNormalization()
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])
            }
        }
    }
}

extension Notification.Name {
    static let newPlaylist = Notification.Name("newPlaylist")
    static let importSpotify = Notification.Name("importSpotify")
    static let openFiles = Notification.Name("openFiles")
}
