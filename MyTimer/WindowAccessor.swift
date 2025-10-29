import SwiftUI
import AppKit

// SwiftUIビュー階層からNSWindowを取得するためのヘルパー
struct WindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // ビューが表示された直後に実行されるように DispatchQueue.main.async を使用
        DispatchQueue.main.async {
            self.window = view.window
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        // 必要であれば更新処理を記述
    }
}
