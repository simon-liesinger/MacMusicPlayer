import Foundation

struct TrackInfo: Identifiable {
    let id = UUID()
    var name: String
    var artist: String
    var durationMs: Int = 0
    var artworkUrl: String?
}
