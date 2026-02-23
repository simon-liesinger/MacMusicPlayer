import SwiftUI
import UniformTypeIdentifiers

struct PlaylistView: View {
    @Environment(AppState.self) var appState
    let playlist: Playlist
    @State private var selectedSongIds: Set<UUID> = []
    @State private var showAddSong = false
    @State private var showCopySheet = false

    private var currentPlaylist: Playlist {
        appState.playlists.first(where: { $0.id == playlist.id }) ?? playlist
    }

    var body: some View {
        VStack(spacing: 0) {
            if currentPlaylist.songs.isEmpty {
                emptyState
            } else {
                songList
            }
        }
        .navigationTitle(currentPlaylist.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !currentPlaylist.songs.isEmpty {
                    Button(action: { appState.playSongs(from: currentPlaylist) }) {
                        Label("Play All", systemImage: "play.fill")
                    }
                    Button(action: {
                        appState.shuffleEnabled = true
                        appState.playSongs(from: currentPlaylist)
                    }) {
                        Label("Shuffle", systemImage: "shuffle")
                    }
                }

                if !selectedSongIds.isEmpty {
                    Button(action: { showCopySheet = true }) {
                        Label("Copy to...", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive, action: deleteSelected) {
                        Label("Delete", systemImage: "trash")
                    }
                }

                Button(action: { showAddSong = true }) {
                    Label("Add Song", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddSong) {
            AddSongView(playlistId: currentPlaylist.id)
                .environment(appState)
        }
        .sheet(isPresented: $showCopySheet) {
            copySheet
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note")
                .font(.system(size: 50))
                .foregroundStyle(.secondary)
            Text("No songs yet")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("Add songs or import from Spotify")
                .font(.body)
                .foregroundStyle(.tertiary)
            Button("Add Song") { showAddSong = true }
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var songList: some View {
        List(selection: $selectedSongIds) {
            ForEach(Array(currentPlaylist.songs.enumerated()), id: \.element.id) { index, song in
                SongRow(song: song, index: index + 1, isCurrentSong: isCurrentSong(song))
                    .tag(song.id)
                    .onTapGesture(count: 2) {
                        appState.playSongs(from: currentPlaylist, startIndex: index)
                    }
                    .contextMenu {
                        Button("Play") {
                            appState.playSongs(from: currentPlaylist, startIndex: index)
                        }
                        Divider()
                        Button("Delete", role: .destructive) {
                            appState.removeSong(song.id, fromPlaylistId: currentPlaylist.id)
                        }
                    }
            }
        }
    }

    private func isCurrentSong(_ song: Song) -> Bool {
        appState.currentSong?.id == song.id && appState.currentPlaylist?.id == currentPlaylist.id
    }

    private func deleteSelected() {
        appState.removeSongs(selectedSongIds, fromPlaylistId: currentPlaylist.id)
        selectedSongIds.removeAll()
    }

    private var copySheet: some View {
        VStack(spacing: 16) {
            Text("Copy to Playlist").font(.headline)
            List {
                ForEach(appState.playlists.filter { $0.id != currentPlaylist.id }) { target in
                    Button(action: {
                        appState.copySongs(selectedSongIds, fromPlaylistId: currentPlaylist.id, toPlaylistId: target.id)
                        selectedSongIds.removeAll()
                        showCopySheet = false
                    }) {
                        Label(target.name, systemImage: "music.note.list")
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: 300, height: 200)
            Button("Cancel") { showCopySheet = false }
                .keyboardShortcut(.cancelAction)
        }
        .padding(20)
    }
}

struct SongRow: View {
    let song: Song
    let index: Int
    let isCurrentSong: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text("\(index)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.body)
                    .fontWeight(isCurrentSong ? .semibold : .regular)
                    .foregroundStyle(isCurrentSong ? Color.accentColor : Color.primary)
                Text(song.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if song.duration > 0 {
                Text(formatTime(song.duration))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 2)
    }
}

func formatTime(_ seconds: TimeInterval) -> String {
    let mins = Int(seconds) / 60
    let secs = Int(seconds) % 60
    return String(format: "%d:%02d", mins, secs)
}
