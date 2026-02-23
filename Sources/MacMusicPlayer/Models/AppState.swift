import Foundation
import SwiftUI

@Observable
class AppState {
    // Data
    var playlists: [Playlist] = []
    let dataStore = DataStore()

    // Player state
    var isPlaying = false
    var currentSong: Song?
    var currentPlaylist: Playlist?
    var currentSongIndex = 0
    var playQueue: [Song] = []
    var originalQueue: [Song] = []
    var position: TimeInterval = 0
    var duration: TimeInterval = 0
    var shuffleEnabled = false
    var repeatEnabled = true
    var normalizeEnabled = false

    // Import state
    var importTracks: [TrackInfo] = []
    var importPlaylistName = ""
    var importError: String?
    var isImporting = false
    var isFetchingPlaylist = false

    // Download state
    var isDownloading = false
    var downloadCurrentTrack = 0
    var downloadTotalTracks = 0
    var downloadTrackName = ""
    var downloadStatus = ""
    var downloadProgress: Double = 0

    // Settings
    var ytDlpPath: String = ""
    var spotifyClientId: String = ""
    var spotifyClientSecret: String = ""

    // Audio player (set after init)
    var audioPlayer: AudioPlayer?

    init() {
        playlists = dataStore.loadPlaylists()
        loadSettings()
        findYtDlp()
    }

    // MARK: - Playlist CRUD

    func createPlaylist(name: String) {
        let playlist = Playlist(name: name)
        playlists.append(playlist)
        save()
    }

    func renamePlaylist(id: UUID, to name: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[idx].name = name
        save()
    }

    func deletePlaylist(id: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        let playlist = playlists[idx]
        if currentPlaylist?.id == id {
            audioPlayer?.stop()
            currentSong = nil
            currentPlaylist = nil
        }
        dataStore.deletePlaylistFiles(for: playlist)
        playlists.remove(at: idx)
        save()
    }

    func addSong(_ song: Song, toPlaylistId id: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == id }) else { return }
        var newSong = song
        newSong.orderIndex = playlists[idx].songs.count
        playlists[idx].songs.append(newSong)
        save()
    }

    func removeSong(_ songId: UUID, fromPlaylistId playlistId: UUID) {
        guard let pIdx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[pIdx].songs.removeAll { $0.id == songId }
        reindexSongs(playlistId: playlistId)
        save()
    }

    func removeSongs(_ songIds: Set<UUID>, fromPlaylistId playlistId: UUID) {
        guard let pIdx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[pIdx].songs.removeAll { songIds.contains($0.id) }
        reindexSongs(playlistId: playlistId)
        save()
    }

    func copySongs(_ songIds: Set<UUID>, fromPlaylistId: UUID, toPlaylistId: UUID) {
        guard let srcIdx = playlists.firstIndex(where: { $0.id == fromPlaylistId }),
              let dstIdx = playlists.firstIndex(where: { $0.id == toPlaylistId }) else { return }
        let srcPlaylist = playlists[srcIdx]
        let dstPlaylist = playlists[dstIdx]
        let songsToCopy = srcPlaylist.songs.filter { songIds.contains($0.id) }

        for song in songsToCopy {
            let srcFile = dataStore.absolutePath(for: song, in: srcPlaylist)
            if let destURL = try? dataStore.importFile(from: srcFile, to: dstPlaylist, fileName: song.filePath) {
                var newSong = song
                newSong.id = UUID()
                newSong.filePath = destURL.lastPathComponent
                newSong.orderIndex = playlists[dstIdx].songs.count
                playlists[dstIdx].songs.append(newSong)
            }
        }
        save()
    }

    private func reindexSongs(playlistId: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        for i in playlists[idx].songs.indices {
            playlists[idx].songs[i].orderIndex = i
        }
    }

    func save() {
        dataStore.savePlaylists(playlists)
    }

    // MARK: - Player

    func playSongs(from playlist: Playlist, startIndex: Int = 0) {
        guard !playlist.songs.isEmpty else { return }
        currentPlaylist = playlist
        originalQueue = playlist.songs
        playQueue = shuffleEnabled ? shuffledQueue(keeping: startIndex) : playlist.songs
        currentSongIndex = shuffleEnabled ? 0 : startIndex
        audioPlayer?.playCurrentSong()
    }

    func playFromQueue(index: Int) {
        currentSongIndex = index
        audioPlayer?.playCurrentSong()
    }

    var hasNext: Bool {
        if repeatEnabled { return !playQueue.isEmpty }
        return currentSongIndex < playQueue.count - 1
    }

    var hasPrevious: Bool {
        if repeatEnabled { return !playQueue.isEmpty }
        return currentSongIndex > 0
    }

    func skipNext() {
        guard !playQueue.isEmpty else { return }
        if currentSongIndex < playQueue.count - 1 {
            currentSongIndex += 1
        } else if repeatEnabled {
            currentSongIndex = 0
        } else {
            return
        }
        audioPlayer?.playCurrentSong()
    }

    func skipPrevious() {
        guard !playQueue.isEmpty else { return }
        if position > 3 {
            audioPlayer?.seek(to: 0)
            return
        }
        if currentSongIndex > 0 {
            currentSongIndex -= 1
        } else if repeatEnabled {
            currentSongIndex = playQueue.count - 1
        } else {
            return
        }
        audioPlayer?.playCurrentSong()
    }

    func toggleShuffle() {
        shuffleEnabled.toggle()
        guard !playQueue.isEmpty else { return }
        if shuffleEnabled {
            let current = playQueue[currentSongIndex]
            var rest = playQueue
            rest.remove(at: currentSongIndex)
            rest.shuffle()
            playQueue = [current] + rest
            currentSongIndex = 0
        } else {
            let current = playQueue[currentSongIndex]
            playQueue = originalQueue
            currentSongIndex = playQueue.firstIndex(of: current) ?? 0
        }
    }

    func toggleRepeat() {
        repeatEnabled.toggle()
    }

    private func shuffledQueue(keeping startIndex: Int) -> [Song] {
        let current = originalQueue[startIndex]
        var rest = originalQueue
        rest.remove(at: startIndex)
        rest.shuffle()
        return [current] + rest
    }

    // MARK: - Settings

    func loadSettings() {
        spotifyClientId = UserDefaults.standard.string(forKey: "spotify_client_id") ?? ""
        spotifyClientSecret = UserDefaults.standard.string(forKey: "spotify_client_secret") ?? ""
    }

    func saveSpotifyCredentials(clientId: String, clientSecret: String) {
        spotifyClientId = clientId.trimmingCharacters(in: .whitespaces)
        spotifyClientSecret = clientSecret.trimmingCharacters(in: .whitespaces)
        UserDefaults.standard.set(spotifyClientId, forKey: "spotify_client_id")
        UserDefaults.standard.set(spotifyClientSecret, forKey: "spotify_client_secret")
    }

    func clearSpotifyCredentials() {
        spotifyClientId = ""
        spotifyClientSecret = ""
        UserDefaults.standard.removeObject(forKey: "spotify_client_id")
        UserDefaults.standard.removeObject(forKey: "spotify_client_secret")
    }

    var isSpotifyApiConfigured: Bool {
        !spotifyClientId.isEmpty && !spotifyClientSecret.isEmpty
    }

    func findYtDlp() {
        let candidates = [
            "/opt/homebrew/bin/yt-dlp",
            "/usr/local/bin/yt-dlp",
            "/usr/bin/yt-dlp"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                ytDlpPath = path
                return
            }
        }
        // Try `which`
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = ["yt-dlp"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !output.isEmpty && FileManager.default.isExecutableFile(atPath: output) {
                ytDlpPath = output
            }
        } catch {}
    }
}
