import Foundation

enum SpotifyError: LocalizedError {
    case invalidUrl
    case fetchFailed(Int)
    case parseError
    case noTracks

    var errorDescription: String? {
        switch self {
        case .invalidUrl: return "Invalid Spotify playlist URL"
        case .fetchFailed(let code): return "Failed to fetch playlist (HTTP \(code))"
        case .parseError: return "Failed to parse playlist data"
        case .noTracks: return "No tracks found in playlist"
        }
    }
}

class SpotifyScraper {
    private weak var appState: AppState?
    private let spotifyApi: SpotifyApi
    var lastApiError: String?

    private let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    init(appState: AppState) {
        self.appState = appState
        self.spotifyApi = SpotifyApi(appState: appState)
    }

    func getPlaylistTracks(url: String) async throws -> (name: String, tracks: [TrackInfo]) {
        guard let playlistId = extractPlaylistId(from: url) else {
            throw SpotifyError.invalidUrl
        }

        // Try API first if configured
        if spotifyApi.isConfigured {
            do {
                lastApiError = nil
                let result = try await spotifyApi.getPlaylistTracks(playlistId: playlistId)
                if !result.tracks.isEmpty {
                    return result
                }
            } catch {
                lastApiError = error.localizedDescription
            }
        }

        // Fall back to HTML scraping
        return try await scrapePlaylistFromHtml(playlistId: playlistId)
    }

    private func extractPlaylistId(from url: String) -> String? {
        // Handle: https://open.spotify.com/playlist/{id}?...
        let patterns = [
            #"open\.spotify\.com/playlist/([a-zA-Z0-9]+)"#,
            #"spotify:playlist:([a-zA-Z0-9]+)"#
        ]
        for pattern in patterns {
            if let range = url.range(of: pattern, options: .regularExpression) {
                let match = String(url[range])
                if let idRange = match.range(of: #"[a-zA-Z0-9]+$"#, options: .regularExpression) {
                    return String(match[idRange])
                }
            }
        }
        return nil
    }

    private func scrapePlaylistFromHtml(playlistId: String) async throws -> (name: String, tracks: [TrackInfo]) {
        let url = URL(string: "https://open.spotify.com/playlist/\(playlistId)")!
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
            throw SpotifyError.fetchFailed(httpResponse.statusCode)
        }

        guard let html = String(data: data, encoding: .utf8) else {
            throw SpotifyError.parseError
        }

        // Try initialState base64 JSON
        if let result = try? parseInitialState(from: html, playlistId: playlistId) {
            return result
        }

        // Fallback to meta tags
        return try parseMetaTags(from: html)
    }

    private func parseInitialState(from html: String, playlistId: String) throws -> (name: String, tracks: [TrackInfo]) {
        let pattern = #"<script\s+id="initialState"\s+type="text/plain">\s*([A-Za-z0-9+/=\s]+?)\s*</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let base64Range = Range(match.range(at: 1), in: html) else {
            throw SpotifyError.parseError
        }

        let base64Str = String(html[base64Range]).replacingOccurrences(of: "\\s", with: "", options: .regularExpression)
        guard let jsonData = Data(base64Encoded: base64Str),
              let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw SpotifyError.parseError
        }

        return try extractTracksFromState(json, playlistId: playlistId)
    }

    private func extractTracksFromState(_ json: [String: Any], playlistId: String? = nil) throws -> (name: String, tracks: [TrackInfo]) {
        guard let entities = json["entities"] as? [String: Any],
              let items = entities["items"] as? [String: Any] else {
            throw SpotifyError.parseError
        }

        // Find the playlist entity by key pattern (matching Android's approach)
        var playlistEntity: [String: Any]?

        // Try exact key first
        if let pid = playlistId {
            playlistEntity = items["spotify:playlist:\(pid)"] as? [String: Any]
        }

        // Fallback: search for any playlist key
        if playlistEntity == nil {
            for (key, value) in items {
                if key.hasPrefix("spotify:playlist:"), let obj = value as? [String: Any] {
                    playlistEntity = obj
                    break
                }
            }
        }

        guard let entity = playlistEntity else {
            throw SpotifyError.parseError
        }

        // Get playlist name
        let playlistName = entity["name"] as? String
            ?? (entity["content"] as? [String: Any])?["name"] as? String
            ?? "Playlist"

        // Get track items - try different paths
        let trackItems = findTrackItems(entity)
        if trackItems.isEmpty {
            throw SpotifyError.noTracks
        }

        var tracks: [TrackInfo] = []
        for item in trackItems {
            if let track = extractTrackInfo(item) {
                tracks.append(track)
            }
        }

        if tracks.isEmpty {
            throw SpotifyError.noTracks
        }

        return (playlistName, tracks)
    }

    private func findTrackItems(_ playlistEntity: [String: Any]) -> [[String: Any]] {
        // Path: content.items[]
        if let content = playlistEntity["content"] as? [String: Any],
           let items = content["items"] as? [[String: Any]], !items.isEmpty {
            return items
        }

        // Path: tracks.items[]
        if let tracks = playlistEntity["tracks"] as? [String: Any],
           let items = tracks["items"] as? [[String: Any]], !items.isEmpty {
            return items
        }

        return []
    }

    private func extractTrackInfo(_ item: [String: Any]) -> TrackInfo? {
        // Try multiple paths: itemV2.data, item.data, track, data
        let trackData: [String: Any]? =
            (item["itemV2"] as? [String: Any])?["data"] as? [String: Any]
            ?? (item["item"] as? [String: Any])?["data"] as? [String: Any]
            ?? item["track"] as? [String: Any]
            ?? item["data"] as? [String: Any]

        guard let data = trackData, let name = data["name"] as? String else { return nil }

        let artist = extractArtists(data)
        if artist.isEmpty { return nil }

        // Duration: try multiple paths
        let durationMs: Int =
            (data["duration"] as? [String: Any])?["totalMilliseconds"] as? Int
            ?? data["duration_ms"] as? Int
            ?? data["durationMs"] as? Int
            ?? 0

        let artworkUrl = extractArtworkUrl(data)

        return TrackInfo(name: name, artist: artist, durationMs: durationMs, artworkUrl: artworkUrl)
    }

    private func extractArtists(_ trackData: [String: Any]) -> String {
        // Path: artists.items[].profile.name
        if let artistsObj = trackData["artists"] as? [String: Any],
           let items = artistsObj["items"] as? [[String: Any]], !items.isEmpty {
            let names = items.compactMap { ($0["profile"] as? [String: Any])?["name"] as? String }
            if !names.isEmpty { return names.joined(separator: ", ") }
        }

        // Path: artists[] (direct array with name field)
        if let artistsArray = trackData["artists"] as? [[String: Any]], !artistsArray.isEmpty {
            let names = artistsArray.compactMap { $0["name"] as? String }
            if !names.isEmpty { return names.joined(separator: ", ") }
        }

        return ""
    }

    private func extractArtworkUrl(_ trackData: [String: Any]) -> String? {
        let album = trackData["albumOfTrack"] as? [String: Any]
            ?? trackData["album"] as? [String: Any]

        if let album = album {
            // Path: coverArt.sources[].url
            if let coverArt = album["coverArt"] as? [String: Any],
               let sources = coverArt["sources"] as? [[String: Any]], !sources.isEmpty {
                // Prefer medium resolution (~300px)
                let medium = sources.first { src in
                    guard let w = src["width"] as? Int else { return false }
                    return w >= 200 && w <= 400
                }
                return (medium ?? sources.first)?["url"] as? String
            }

            // Path: images[].url
            if let images = album["images"] as? [[String: Any]], !images.isEmpty {
                return images.first?["url"] as? String
            }
        }

        return nil
    }

    private func parseMetaTags(from html: String) throws -> (name: String, tracks: [TrackInfo]) {
        // Get playlist name from og:title
        var playlistName = "Spotify Playlist"
        if let range = html.range(of: #"<meta\s+property="og:title"\s+content="([^"]+)""#, options: .regularExpression) {
            let match = String(html[range])
            if let contentRange = match.range(of: #"content="([^"]+)""#, options: .regularExpression) {
                let content = String(match[contentRange])
                playlistName = content
                    .replacingOccurrences(of: "content=\"", with: "")
                    .replacingOccurrences(of: "\"", with: "")
            }
        }

        // Try to find track data in JSON-LD
        let tracks = parseJsonLd(from: html)
        if !tracks.isEmpty {
            return (playlistName, tracks)
        }

        throw SpotifyError.noTracks
    }

    private func parseJsonLd(from html: String) -> [TrackInfo] {
        guard let range = html.range(of: #"<script\s+type="application/ld\+json">\s*(\{[\s\S]*?\})\s*</script>"#, options: .regularExpression) else {
            return []
        }

        let match = String(html[range])
        guard let jsonStart = match.firstIndex(of: "{"),
              let jsonEnd = match.lastIndex(of: "}") else { return [] }

        let jsonStr = String(match[jsonStart...jsonEnd])
        guard let data = jsonStr.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tracks = json["track"] as? [[String: Any]] else { return [] }

        return tracks.compactMap { track -> TrackInfo? in
            guard let name = track["name"] as? String else { return nil }
            let artist = (track["byArtist"] as? [String: Any])?["name"] as? String ?? "Unknown"
            let durationStr = track["duration"] as? String ?? ""
            let durationMs = parseDuration(durationStr)
            return TrackInfo(name: name, artist: artist, durationMs: durationMs)
        }
    }

    private func parseDuration(_ iso8601: String) -> Int {
        // Parse ISO 8601 duration like PT3M45S
        var minutes = 0
        var seconds = 0
        if let mRange = iso8601.range(of: #"(\d+)M"#, options: .regularExpression) {
            let str = String(iso8601[mRange]).replacingOccurrences(of: "M", with: "")
            minutes = Int(str) ?? 0
        }
        if let sRange = iso8601.range(of: #"(\d+)S"#, options: .regularExpression) {
            let str = String(iso8601[sRange]).replacingOccurrences(of: "S", with: "")
            seconds = Int(str) ?? 0
        }
        return (minutes * 60 + seconds) * 1000
    }
}
