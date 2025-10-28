import Foundation

// ★ New struct for templates
struct TimerTemplate: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String // Make it var if you want to allow renaming later
    let items: [TimerSequenceItem]

    init(id: UUID = UUID(), name: String, items: [TimerSequenceItem]) {
        self.id = id
        self.name = name
        self.items = items
    }
}
