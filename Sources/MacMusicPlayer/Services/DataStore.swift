import Foundation

class DataStore {
    private let fileManager = FileManager.default

    var appSupportDir: URL {
        let url = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacMusicPlayer")
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    var musicBaseDir: URL {
        let url = fileManager.urls(for: .musicDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacMusicPlayer")
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var playlistsFile: URL {
        appSupportDir.appendingPathComponent("playlists.json")
    }

    func loadPlaylists() -> [Playlist] {
        guard fileManager.fileExists(atPath: playlistsFile.path) else { return [] }
        do {
            let data = try Data(contentsOf: playlistsFile)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([Playlist].self, from: data)
        } catch {
            print("Failed to load playlists: \(error)")
            return []
        }
    }

    func savePlaylists(_ playlists: [Playlist]) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(playlists)
            try data.write(to: playlistsFile, options: .atomic)
        } catch {
            print("Failed to save playlists: \(error)")
        }
    }

    func playlistMusicDir(for playlist: Playlist) -> URL {
        let safeName = playlist.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let url = musicBaseDir.appendingPathComponent(safeName)
        try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func deletePlaylistFiles(for playlist: Playlist) {
        let dir = playlistMusicDir(for: playlist)
        try? fileManager.removeItem(at: dir)
    }

    func importFile(from sourceURL: URL, to playlist: Playlist, fileName: String) throws -> URL {
        let destDir = playlistMusicDir(for: playlist)
        let destURL = destDir.appendingPathComponent(fileName)
        if fileManager.fileExists(atPath: destURL.path) {
            try fileManager.removeItem(at: destURL)
        }
        try fileManager.copyItem(at: sourceURL, to: destURL)
        return destURL
    }

    func absolutePath(for song: Song, in playlist: Playlist) -> URL {
        playlistMusicDir(for: playlist).appendingPathComponent(song.filePath)
    }
}
