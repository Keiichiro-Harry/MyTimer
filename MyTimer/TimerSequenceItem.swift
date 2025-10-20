//
//  TimerSequenceItem.swift
//  MyTimer
//
//  Created by Keiichirou Hayashi on 2025/10/20.
//

import Foundation

// MARK: - 1. タイマー項目のデータモデル
struct TimerSequenceItem: Identifiable, Hashable {
    let id: UUID // ← `let id = UUID()` から変更
    let name: String
    let duration: TimeInterval
    
    // ★追加: 明示的なイニシャライザ
    // id を引数として受け取れるようにし、
    // 省略された場合は UUID() を自動で割り当てる
    init(id: UUID = UUID(), name: String, duration: TimeInterval) {
        self.id = id
        self.name = name
        self.duration = duration
    }
}
