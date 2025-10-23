// Views/TimerEditView.swift
import SwiftUI

// MARK: - 3. 項目追加・編集ビュー
struct TimerEditView: View {
    @State private var name: String
    @State private var durationString: String
    // ★ Add youtubeLink state if you want to edit it here
    // @State private var youtubeLinkString: String

    @Environment(\.dismiss) var dismiss

    var onSave: (String, TimeInterval) -> Void // ★ Adjust if editing youtubeLink

    init(item: TimerSequenceItem? = nil, onSave: @escaping (String, TimeInterval) -> Void) {
        let initialName = item?.name ?? ""
        let initialDuration: String
        // let initialLink: String // ★ Add for link editing

        if let duration = item?.duration {
            initialDuration = String(Int(duration))
        } else {
            initialDuration = ""
        }
        // initialLink = item?.youtubeLink ?? "" // ★ Add for link editing

        self._name = State(initialValue: initialName)
        self._durationString = State(initialValue: initialDuration)
        // self._youtubeLinkString = State(initialValue: initialLink) // ★ Add for link editing

        self.onSave = onSave
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("タイマー設定")) {
                    TextField("項目名 (例: 足の柔軟)", text: $name)
                    TextField("時間（秒） (例: 30)", text: $durationString)
                    // ★ Add TextField for youtubeLinkString here if editing
                    // TextField("YouTube Link (Optional)", text: $youtubeLinkString)
                }
            }
            .padding()
            .frame(minWidth: 300)
            .navigationTitle(name.isEmpty ? "項目を追加" : "項目を編集")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        // ★ Adjust validation and onSave call if editing youtubeLink
                        if let duration = TimeInterval(durationString), !name.isEmpty {
                            onSave(name, duration) // Pass link if editing
                            dismiss()
                        }
                    }
                    .disabled(TimeInterval(durationString) == nil || name.isEmpty)
                }
            }
        }
    }
}
