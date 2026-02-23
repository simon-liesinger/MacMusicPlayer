import Foundation

struct Playlist: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var spotifyUrl: String?
    var createdAt: Date = Date()
    var songs: [Song] = []
}
