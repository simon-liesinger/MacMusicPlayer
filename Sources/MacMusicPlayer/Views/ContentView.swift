import SwiftUI

enum DetailDestination: Hashable {
    case playlist(UUID)
    case importSpotify
}

struct ContentView: View {
    @Environment(AppState.self) var appState
    @State private var selection: DetailDestination?
    @State private var showNowPlaying = false

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                SidebarView(selection: $selection)
            } detail: {
                switch selection {
                case .playlist(let id):
                    if let playlist = appState.playlists.first(where: { $0.id == id }) {
                        PlaylistView(playlist: playlist)
                    } else {
                        emptyState
                    }
                case .importSpotify:
                    ImportView(selection: $selection)
                case nil:
                    emptyState
                }
            }

            if appState.currentSong != nil {
                NowPlayingBar(showFullView: $showNowPlaying)
            }
        }
        .sheet(isPresented: $showNowPlaying) {
            NowPlayingView()
                .environment(appState)
        }
        .onReceive(NotificationCenter.default.publisher(for: .importSpotify)) { _ in
            selection = .importSpotify
        }
        .onReceive(NotificationCenter.default.publisher(for: .newPlaylist)) { _ in
            // Post to sidebar to show new playlist sheet
            NotificationCenter.default.post(name: .showNewPlaylistSheet, object: nil)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.house")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            Text("Select a playlist")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Notification.Name {
    static let showNewPlaylistSheet = Notification.Name("showNewPlaylistSheet")
}
