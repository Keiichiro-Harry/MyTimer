import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject var viewModel: TimerViewModel // ViewModel を受け取る

    var body: some View {
        // ViewModel から計算された表示用の文字列を使用
        Text(viewModel.menuBarTitle)
            .monospacedDigit() // 数字の幅を等幅にしてガタつきを防ぐ
        Text("Test 00:00")
    }
}

// Preview (Optional)
struct MenuBarView_Previews: PreviewProvider {
    static var previews: some View {
        MenuBarView()
            .environmentObject(TimerViewModel()) // Preview 用に ViewModel を生成
    }
}
