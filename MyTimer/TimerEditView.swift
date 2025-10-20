//
//  TimerEditView.swift
//  MyTimer
//
//  Created by Keiichirou Hayashi on 2025/10/20.
//

import SwiftUI

// MARK: - 3. 項目追加・編集ビュー
struct TimerEditView: View {
    // フォームの入力内容
    @State private var name: String
    @State private var durationString: String

    @Environment(\.dismiss) var dismiss
    
    // 保存時に呼ばれる関数 (内容は ContentView 側で決める)
    var onSave: (String, TimeInterval) -> Void
    
    // ★追加: カスタムイニシャライザ
    // item が nil なら「新規追加」、nil でなければ「編集」として動作
    init(item: TimerSequenceItem? = nil, onSave: @escaping (String, TimeInterval) -> Void) {
        
        // 渡された item から初期値を設定
        let initialName = item?.name ?? ""
        
        let initialDuration: String
        if let duration = item?.duration {
            // TimeInterval (例: 60.0) を "60" という文字列に変換
            initialDuration = String(Int(duration))
        } else {
            initialDuration = ""
        }
        
        // @State 変数を初期化
        self._name = State(initialValue: initialName)
        self._durationString = State(initialValue: initialDuration)
        
        // 保存アクションを設定
        self.onSave = onSave
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("タイマー設定")) {
                    TextField("項目名 (例: 足の柔軟)", text: $name)
                    TextField("時間（秒） (例: 30)", text: $durationString)
                }
            }
            .padding()
            .frame(minWidth: 300)
            .navigationTitle(name.isEmpty ? "項目を追加" : "項目を編集") // ★タイトルを動的に変更
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        // 文字列を TimeInterval に変換でき、かつ名前が空でないか
                        if let duration = TimeInterval(durationString), !name.isEmpty {
                            onSave(name, duration) // 保存アクションを実行
                            dismiss()
                        }
                    }
                    .disabled(TimeInterval(durationString) == nil || name.isEmpty)
                }
            }
        }
    }
}
