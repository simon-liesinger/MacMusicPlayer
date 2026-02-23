import Foundation

struct Song: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var artist: String
    var filePath: String
    var duration: TimeInterval = 0
    var artworkUrl: String?
    var orderIndex: Int = 0
    var loudnessDb: Float?
}
