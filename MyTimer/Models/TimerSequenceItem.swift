import Foundation

// ★ Add Codable conformance
struct TimerSequenceItem: Identifiable, Hashable, Codable {
    let id: UUID
    let name: String
    let duration: TimeInterval
    let youtubeLink: String?

    // Add CodingKeys if property names differ from JSON keys (not needed here)
    // enum CodingKeys: String, CodingKey {
    //    case id, name, duration, youtubeLink
    // }

    // Initializer remains the same
    init(id: UUID = UUID(), name: String, duration: TimeInterval, youtubeLink: String? = nil) {
        self.id = id
        self.name = name
        self.duration = duration
        self.youtubeLink = youtubeLink
    }
}
