import SwiftUI

// MARK: - 3. 項目追加・編集ビュー
struct TimerEditView: View {
    @State private var name: String
    @State private var durationString: String
    @State private var youtubeLinkString: String // ★ 追加: Link input

    @Environment(\.dismiss) var dismiss

    // ★ 修正: onSave に String? (Link) を追加
    var onSave: (String, TimeInterval, String?) -> Void

    // ★ 修正: イニシャライザ
    init(item: TimerSequenceItem? = nil, onSave: @escaping (String, TimeInterval, String?) -> Void) {
        let initialName = item?.name ?? ""
        let initialDuration: String
        let initialLink: String // ★ 追加

        if let duration = item?.duration {
            initialDuration = String(Int(duration))
        } else {
            initialDuration = ""
        }
        initialLink = item?.youtubeLink ?? "" // ★ 追加: リンクの初期値

        // Initialize @State variables
        self._name = State(initialValue: initialName)
        self._durationString = State(initialValue: initialDuration)
        self._youtubeLinkString = State(initialValue: initialLink) // ★ 追加

        self.onSave = onSave
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("タイマー設定")) {
                    TextField("項目名 (例: 足の柔軟)", text: $name)
                    TextField("時間（秒） (例: 30)", text: $durationString)
                    // ★ 追加: YouTube Link TextField
                    TextField("YouTube Link (Optional)", text: $youtubeLinkString)
                        .lineLimit(1) // Keep it single line
                }
            }
            .padding()
            .frame(minWidth: 350, minHeight: 200) // Adjust size slightly
            .navigationTitle(name.isEmpty ? "項目を追加" : "項目を編集")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        // ★ 修正: onSave に link を渡す
                        if let duration = TimeInterval(durationString), !name.isEmpty {
                            // Link is empty -> pass nil, otherwise pass the string
                            let linkToSave = youtubeLinkString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : youtubeLinkString
                            onSave(name, duration, linkToSave)
                            dismiss()
                        }
                    }
                    // Link being empty is okay, so no change to disabled needed
                    .disabled(TimeInterval(durationString) == nil || name.isEmpty)
                }
            }
        }
    }
}
