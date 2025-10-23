// Models/TimerSequenceItem.swift
import Foundation

// MARK: - 1. タイマー項目のデータモデル
struct TimerSequenceItem: Identifiable, Hashable {
    let id: UUID
    let name: String
    let duration: TimeInterval
    let youtubeLink: String?

    init(id: UUID = UUID(), name: String, duration: TimeInterval, youtubeLink: String? = nil) {
        self.id = id
        self.name = name
        self.duration = duration
        self.youtubeLink = youtubeLink
    }
}
