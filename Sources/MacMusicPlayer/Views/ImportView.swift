import SwiftUI

struct ImportView: View {
    @Environment(AppState.self) var appState
    @Binding var selection: DetailDestination?
    @State private var spotifyUrl = ""
    @State private var showApiSetup = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // URL Input
                GroupBox("Spotify Playlist URL") {
                    HStack {
                        TextField("https://open.spotify.com/playlist/...", text: $spotifyUrl)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { fetchPlaylist() }
                        Button("Fetch") { fetchPlaylist() }
                            .disabled(spotifyUrl.trimmingCharacters(in: .whitespaces).isEmpty || appState.isFetchingPlaylist)
                    }
                    .padding(.vertical, 4)
                }

                if appState.isFetchingPlaylist {
                    ProgressView("Fetching playlist...")
                }

                if let error = appState.importError {
                    GroupBox {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                            Text(error)
                                .foregroundStyle(.red)
                        }
                    }
                }

                // Track results
                if !appState.importTracks.isEmpty {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(appState.importPlaylistName)
                                    .font(.headline)
                                Spacer()
                                Text("\(appState.importTracks.count) tracks found")
                                    .foregroundStyle(.secondary)
                            }

                            // API warning if 30+ tracks
                            if appState.importTracks.count >= 30 && !appState.isSpotifyApiConfigured {
                                HStack {
                                    Image(systemName: "info.circle")
                                        .foregroundStyle(.blue)
                                    Text("This playlist may have more tracks. Set up Spotify API credentials to fetch all tracks.")
                                        .font(.caption)
                                    Button("Set up") { showApiSetup = true }
                                        .font(.caption)
                                }
                                .padding(8)
                                .background(.blue.opacity(0.1))
                                .cornerRadius(6)
                            }

                            if appState.isSpotifyApiConfigured {
                                HStack {
                                    Image(systemName: "checkmark.circle")
                                        .foregroundStyle(.green)
                                    Text("Spotify API connected")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Button("Disconnect") {
                                        appState.clearSpotifyCredentials()
                                    }
                                    .font(.caption)
                                }
                            }

                            Divider()

                            // Track list preview
                            ForEach(Array(appState.importTracks.prefix(20).enumerated()), id: \.element.id) { idx, track in
                                HStack {
                                    Text("\(idx + 1)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 25, alignment: .trailing)
                                    Text(track.name)
                                        .lineLimit(1)
                                    Text("- \(track.artist)")
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .font(.caption)
                            }
                            if appState.importTracks.count > 20 {
                                Text("... and \(appState.importTracks.count - 20) more")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Download options
                    if !appState.isDownloading {
                        HStack(spacing: 12) {
                            Button("Download as New Playlist") {
                                downloadAsNew()
                            }

                            if !appState.playlists.isEmpty {
                                Menu("Add to Existing Playlist") {
                                    ForEach(appState.playlists) { playlist in
                                        Button(playlist.name) {
                                            downloadToExisting(playlist)
                                        }
                                    }
                                }
                            }
                        }

                        if appState.ytDlpPath.isEmpty {
                            HStack {
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundStyle(.orange)
                                Text("yt-dlp required for downloading. Install with: brew install yt-dlp")
                                    .font(.caption)
                            }
                        }
                    }
                }

                // Download progress
                if appState.isDownloading {
                    downloadProgressView
                }
            }
            .padding()
        }
        .navigationTitle("Import from Spotify")
        .sheet(isPresented: $showApiSetup) {
            apiSetupSheet
        }
    }

    private var downloadProgressView: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ProgressView()
                        .scaleEffect(0.7)
                    Text("Downloading \(appState.downloadCurrentTrack)/\(appState.downloadTotalTracks)")
                        .font(.headline)
                }
                Text(appState.downloadTrackName)
                    .font(.body)
                    .lineLimit(1)
                Text(appState.downloadStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if appState.downloadProgress > 0 {
                    ProgressView(value: appState.downloadProgress)
                }
            }
        }
    }

    private var apiSetupSheet: some View {
        VStack(spacing: 16) {
            Text("Spotify API Credentials").font(.headline)
            Text("Create an app at developer.spotify.com to get these. Requires Spotify Premium for playlist access.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 8) {
                TextField("Client ID", text: .init(
                    get: { appState.spotifyClientId },
                    set: { appState.spotifyClientId = $0 }
                ))
                .textFieldStyle(.roundedBorder)

                SecureField("Client Secret", text: .init(
                    get: { appState.spotifyClientSecret },
                    set: { appState.spotifyClientSecret = $0 }
                ))
                .textFieldStyle(.roundedBorder)
            }
            .frame(width: 300)

            HStack {
                Button("Cancel") { showApiSetup = false }
                    .keyboardShortcut(.cancelAction)
                Button("Save & Re-fetch") {
                    appState.saveSpotifyCredentials(
                        clientId: appState.spotifyClientId,
                        clientSecret: appState.spotifyClientSecret
                    )
                    showApiSetup = false
                    fetchPlaylist()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(appState.spotifyClientId.isEmpty || appState.spotifyClientSecret.isEmpty)
            }
        }
        .padding(20)
    }

    private func fetchPlaylist() {
        let url = spotifyUrl.trimmingCharacters(in: .whitespaces)
        guard !url.isEmpty else { return }

        appState.isFetchingPlaylist = true
        appState.importError = nil
        appState.importTracks = []

        Task {
            do {
                let scraper = SpotifyScraper(appState: appState)
                let (name, tracks) = try await scraper.getPlaylistTracks(url: url)
                await MainActor.run {
                    appState.importPlaylistName = name
                    appState.importTracks = tracks
                    appState.isFetchingPlaylist = false
                }
            } catch {
                await MainActor.run {
                    appState.importError = error.localizedDescription
                    appState.isFetchingPlaylist = false
                }
            }
        }
    }

    private func downloadAsNew() {
        let name = appState.importPlaylistName.isEmpty ? "Imported Playlist" : appState.importPlaylistName
        appState.createPlaylist(name: name)
        guard let playlist = appState.playlists.last else { return }
        startDownload(to: playlist)
    }

    private func downloadToExisting(_ playlist: Playlist) {
        startDownload(to: playlist)
    }

    private func startDownload(to playlist: Playlist) {
        let tracks = appState.importTracks
        guard !tracks.isEmpty else { return }

        appState.isDownloading = true
        appState.downloadCurrentTrack = 0
        appState.downloadTotalTracks = tracks.count

        Task {
            let dm = DownloadManager(appState: appState)
            var downloaded = 0
            var failed = 0

            for (index, track) in tracks.enumerated() {
                await MainActor.run {
                    appState.downloadCurrentTrack = index + 1
                    appState.downloadTrackName = "\(track.name) - \(track.artist)"
                    appState.downloadStatus = "Searching..."
                    appState.downloadProgress = 0
                }

                do {
                    let query = "\(track.name) \(track.artist)"
                    let (_, videoUrl) = try await dm.searchTrack(query: query)

                    await MainActor.run {
                        appState.downloadStatus = "Downloading..."
                    }

                    let safeFilename = "\(track.name) - \(track.artist)"
                        .replacingOccurrences(of: "/", with: "-")
                        .replacingOccurrences(of: ":", with: "-")
                        .prefix(100)
                    let outputDir = appState.dataStore.playlistMusicDir(for: playlist)
                    let outputPath = outputDir.appendingPathComponent("\(safeFilename).mp3").path

                    try await dm.downloadTrack(url: videoUrl, outputPath: outputPath) { pct, _ in
                        appState.downloadProgress = pct
                    }

                    let song = Song(
                        title: track.name,
                        artist: track.artist,
                        filePath: URL(fileURLWithPath: outputPath).lastPathComponent,
                        duration: TimeInterval(track.durationMs) / 1000.0,
                        artworkUrl: track.artworkUrl
                    )
                    await MainActor.run {
                        appState.addSong(song, toPlaylistId: playlist.id)
                    }
                    downloaded += 1
                } catch {
                    failed += 1
                    await MainActor.run {
                        appState.downloadStatus = "Failed: \(error.localizedDescription)"
                    }
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }

            await MainActor.run {
                appState.isDownloading = false
                appState.downloadStatus = "Done: \(downloaded) downloaded, \(failed) failed"
                appState.importTracks = []
                selection = .playlist(playlist.id)
            }
        }
    }
}
