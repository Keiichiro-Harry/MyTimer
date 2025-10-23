// Utilities/Collection+SafeSubscript.swift
import Foundation

// 配列の安全なアクセス
extension Collection {
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}
