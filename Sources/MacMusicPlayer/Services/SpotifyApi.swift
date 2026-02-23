import Foundation

class SpotifyApi {
    private weak var appState: AppState?
    private var accessToken: String?
    private var tokenExpiresAt: Date = .distantPast

    init(appState: AppState) {
        self.appState = appState
    }

    var isConfigured: Bool {
        guard let state = appState else { return false }
        return !state.spotifyClientId.isEmpty && !state.spotifyClientSecret.isEmpty
    }

    private func getAccessToken() async throws -> String {
        if let token = accessToken, Date() < tokenExpiresAt.addingTimeInterval(-60) {
            return token
        }

        guard let state = appState else { throw SpotifyApiError.notConfigured }
        let clientId = state.spotifyClientId
        let clientSecret = state.spotifyClientSecret
        guard !clientId.isEmpty, !clientSecret.isEmpty else { throw SpotifyApiError.notConfigured }

        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"

        let credentials = "\(clientId):\(clientSecret)"
        let base64Creds = Data(credentials.utf8).base64EncodedString()
        request.setValue("Basic \(base64Creds)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "grant_type=client_credentials".data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
            throw SpotifyApiError.authFailed(httpResponse.statusCode)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["access_token"] as? String,
              let expiresIn = json["expires_in"] as? Int else {
            throw SpotifyApiError.invalidResponse
        }

        accessToken = token
        tokenExpiresAt = Date().addingTimeInterval(TimeInterval(expiresIn))
        return token
    }

    func getPlaylistTracks(playlistId: String) async throws -> (name: String, tracks: [TrackInfo]) {
        let token = try await getAccessToken()

        let fields = "name,tracks.items(track(name,artists(name),duration_ms,album(images))),tracks.next,tracks.total"
        let urlStr = "https://api.spotify.com/v1/playlists/\(playlistId)?fields=\(fields)"
        guard let url = URL(string: urlStr.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlStr) else {
            throw SpotifyApiError.invalidUrl
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
            throw SpotifyApiError.requestFailed(httpResponse.statusCode)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SpotifyApiError.invalidResponse
        }

        let playlistName = json["name"] as? String ?? "Spotify Playlist"
        var tracks: [TrackInfo] = []

        guard let tracksObj = json["tracks"] as? [String: Any] else {
            throw SpotifyApiError.invalidResponse
        }

        // Parse initial page
        tracks.append(contentsOf: parseTracksPage(tracksObj))

        // Paginate
        var nextUrl = tracksObj["next"] as? String
        while let nextUrlStr = nextUrl, let url = URL(string: nextUrlStr) {
            var pageRequest = URLRequest(url: url)
            pageRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (pageData, _) = try await URLSession.shared.data(for: pageRequest)
            guard let pageJson = try? JSONSerialization.jsonObject(with: pageData) as? [String: Any] else { break }
            tracks.append(contentsOf: parseTracksPage(pageJson))
            nextUrl = pageJson["next"] as? String
        }

        return (playlistName, tracks)
    }

    private func parseTracksPage(_ json: [String: Any]) -> [TrackInfo] {
        guard let items = json["items"] as? [[String: Any]] else { return [] }
        return items.compactMap { item -> TrackInfo? in
            guard let track = item["track"] as? [String: Any],
                  let name = track["name"] as? String else { return nil }

            let artists = (track["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
            let artist = artists.joined(separator: ", ")
            let durationMs = track["duration_ms"] as? Int ?? 0

            var artworkUrl: String?
            if let album = track["album"] as? [String: Any],
               let images = album["images"] as? [[String: Any]],
               let first = images.first,
               let url = first["url"] as? String {
                artworkUrl = url
            }

            return TrackInfo(name: name, artist: artist.isEmpty ? "Unknown" : artist, durationMs: durationMs, artworkUrl: artworkUrl)
        }
    }
}

enum SpotifyApiError: LocalizedError {
    case notConfigured
    case authFailed(Int)
    case requestFailed(Int)
    case invalidUrl
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Spotify API not configured"
        case .authFailed(let code): return "Spotify auth failed (HTTP \(code)). Check your credentials."
        case .requestFailed(let code): return "Spotify API request failed (HTTP \(code))"
        case .invalidUrl: return "Invalid Spotify URL"
        case .invalidResponse: return "Invalid response from Spotify API"
        }
    }
}
