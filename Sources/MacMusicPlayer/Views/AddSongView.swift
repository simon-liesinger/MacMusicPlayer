import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

struct AddSongView: View {
    @Environment(AppState.self) var appState
    @Environment(\.dismiss) var dismiss
    let playlistId: UUID
    @State private var searchQuery = ""
    @State private var isSearching = false
    @State private var statusMessage = ""
    @State private var statusIcon = ""
    @State private var downloadProgress: Double = 0

    var body: some View {
        VStack(spacing: 20) {
            Text("Add Song").font(.headline)

            // Local file import
            GroupBox("From Files") {
                HStack(spacing: 12) {
                    Button("Import Files...") { importFiles() }
                    Button("Import Folder...") { importFolder() }
                }
                .padding(.vertical, 4)
            }

            // Online search
            GroupBox("Search Online") {
                VStack(spacing: 8) {
                    if appState.ytDlpPath.isEmpty {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                            Text("yt-dlp not found. Install with: brew install yt-dlp")
                                .font(.caption)
                        }
                    }

                    HStack {
                        TextField("Song name or YouTube URL", text: $searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { searchAndDownload() }
                        Button("Search & Download") { searchAndDownload() }
                            .disabled(searchQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearching || appState.ytDlpPath.isEmpty)
                    }

                    if !statusMessage.isEmpty {
                        HStack {
                            if isSearching {
                                ProgressView()
                                    .scaleEffect(0.7)
                                    .frame(width: 16, height: 16)
                            } else if !statusIcon.isEmpty {
                                Image(systemName: statusIcon)
                                    .foregroundStyle(statusIcon == "checkmark.circle.fill" ? .green : .red)
                            }
                            Text(statusMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if downloadProgress > 0 && downloadProgress < 1 {
                        ProgressView(value: downloadProgress)
                    }
                }
                .padding(.vertical, 4)
            }

            Button("Done") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(20)
        .frame(width: 450)
    }

    private func searchAndDownload() {
        let query = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }

        isSearching = true
        statusMessage = "Searching..."
        statusIcon = ""
        downloadProgress = 0

        Task {
            do {
                let dm = DownloadManager(appState: appState)

                // Determine if it's a URL or search query
                let downloadUrl: String
                let trackTitle: String
                if query.hasPrefix("http") {
                    downloadUrl = query
                    statusMessage = "Downloading..."
                    trackTitle = query
                } else {
                    let (title, url) = try await dm.searchTrack(query: query)
                    downloadUrl = url
                    trackTitle = title
                    statusMessage = "Downloading: \(title)..."
                }

                guard let playlist = appState.playlists.first(where: { $0.id == playlistId }) else { return }
                let safeFilename = trackTitle
                    .replacingOccurrences(of: "/", with: "-")
                    .replacingOccurrences(of: ":", with: "-")
                    .prefix(100)
                let outputDir = appState.dataStore.playlistMusicDir(for: playlist)
                let outputPath = outputDir.appendingPathComponent("\(safeFilename).mp3").path

                try await dm.downloadTrack(url: downloadUrl, outputPath: outputPath) { pct, _ in
                    downloadProgress = pct
                }

                // Extract metadata
                let fileURL = URL(fileURLWithPath: outputPath)
                let metadata = extractMetadata(from: fileURL)

                let song = Song(
                    title: metadata.title,
                    artist: metadata.artist,
                    filePath: fileURL.lastPathComponent,
                    duration: metadata.duration
                )
                appState.addSong(song, toPlaylistId: playlistId)

                statusMessage = "Added: \(metadata.title)"
                statusIcon = "checkmark.circle.fill"
                downloadProgress = 1
                searchQuery = ""
            } catch {
                statusMessage = error.localizedDescription
                statusIcon = "xmark.circle.fill"
            }
            isSearching = false
        }
    }

    private func importFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, .mp3, .wav, .aiff]
        panel.canChooseDirectories = false

        guard panel.runModal() == .OK else { return }
        importURLs(panel.urls)
    }

    private func importFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        let audioExtensions = ["mp3", "m4a", "wav", "aiff", "flac", "aac", "ogg", "wma"]
        let enumerator = FileManager.default.enumerator(at: folderURL, includingPropertiesForKeys: nil)
        var urls: [URL] = []
        while let url = enumerator?.nextObject() as? URL {
            if audioExtensions.contains(url.pathExtension.lowercased()) {
                urls.append(url)
            }
        }
        importURLs(urls)
    }

    private func importURLs(_ urls: [URL]) {
        guard let playlist = appState.playlists.first(where: { $0.id == playlistId }) else { return }

        for url in urls {
            do {
                let destURL = try appState.dataStore.importFile(from: url, to: playlist, fileName: url.lastPathComponent)
                let metadata = extractMetadata(from: url)
                let song = Song(
                    title: metadata.title,
                    artist: metadata.artist,
                    filePath: destURL.lastPathComponent,
                    duration: metadata.duration
                )
                appState.addSong(song, toPlaylistId: playlistId)
            } catch {
                print("Failed to import \(url.lastPathComponent): \(error)")
            }
        }
        statusMessage = "Imported \(urls.count) file(s)"
        statusIcon = "checkmark.circle.fill"
    }
}

func extractMetadata(from url: URL) -> (title: String, artist: String, duration: TimeInterval) {
    let asset = AVAsset(url: url)
    let title = asset.commonMetadata.first(where: { $0.commonKey == .commonKeyTitle })?.stringValue
        ?? url.deletingPathExtension().lastPathComponent
    let artist = asset.commonMetadata.first(where: { $0.commonKey == .commonKeyArtist })?.stringValue
        ?? "Unknown"

    let duration = asset.duration.seconds

    return (title, artist, duration)
}
