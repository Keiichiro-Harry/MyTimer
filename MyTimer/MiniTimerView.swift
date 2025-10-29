import SwiftUI

struct MiniTimerView: View {
    @EnvironmentObject var viewModel: TimerViewModel
    @State private var window: NSWindow? // Window操作用

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // ★ メイン表示と同じロジックで表示内容を決定
            Text(displayItemName)
                .font(.caption)
                .lineLimit(1) // 1行に制限
                .truncationMode(.tail) // 長い場合は末尾を省略(...)

            Text(displayTime)
                .font(.title2.monospacedDigit()) // 少し大きめの等幅フォント
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.5) // 小さくても表示できるように縮小許可

        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(minWidth: 100, maxWidth: 180) // 横幅の範囲を指定
        .fixedSize() // コンテンツに合わせてサイズを決定
        .background( TransparentMaterial() ) // 半透明の背景 (macOS 12+)
        // ★ WindowAccessor を使ってウィンドウを設定
        .background(WindowAccessor(window: $window))
        .onChange(of: window) { // window が取得できたら設定を実行
            configureWindow()
        }
        .onChange(of: viewModel.isRunning) { _ in configureWindow() } // 念のため状態変更時にも再設定
        .onChange(of: viewModel.isWaitingToStart) { _ in configureWindow() }
        // 1秒ごとに currentTime が更新されるたびに configureWindow を呼び出し、OSによる設定リセットに対抗。
        .onChange(of: viewModel.currentTime) { _ in
            configureWindow()
        }
    }

    // --- 表示内容の計算 ---
    private var displayItemName: String {
        if viewModel.isWaitingToStart {
            return "開始まで..."
        } else if let midInfo = viewModel.idleDisplayInfo, viewModel.scheduleMode == .end && viewModel.canStartMidSequence && !viewModel.isRunning {
             // アイドル時 & 終了モード & 途中開始可能
             return "\(midInfo.name) 残り..."
        } else if viewModel.isRunning {
            return viewModel.sequence[safe: viewModel.currentIndex]?.name ?? "完了！ 🎉"
        } else { // アイドル時 (now or start or end未来)
            return viewModel.idleDisplayInfo?.name ?? (viewModel.sequence.isEmpty ? "" : "停止中") // アイドル時は "停止中" など
        }
    }

    private var displayTime: String {
        let timeValue: TimeInterval
        if viewModel.isWaitingToStart {
            timeValue = viewModel.remainingTime // カウントダウン
        } else if let midInfo = viewModel.idleDisplayInfo, viewModel.scheduleMode == .end && viewModel.canStartMidSequence && !viewModel.isRunning {
            timeValue = midInfo.time // 途中開始の残り時間
        } else if viewModel.isRunning {
            timeValue = viewModel.remainingTime // 実行中の残り時間
        } else {
             // アイドル時は最初のアイテムの時間、または 0
            timeValue = viewModel.idleDisplayInfo?.time ?? 0
        }
        return viewModel.formatTime(timeValue) // ViewModelのフォーマット関数を利用
    }


    // --- ウィンドウ設定 ---
    private func configureWindow() {
        guard let window = window else { return }

        // 1. 常に最前面
        window.level = .mainMenu // 他の通常のウィンドウより手前

        // 2. 閉じるボタン無効化、ズームボタン無効化
        window.standardWindowButton(.closeButton)?.isEnabled = false
        window.standardWindowButton(.zoomButton)?.isEnabled = false
        // window.standardWindowButton(.miniaturizeButton)?.isEnabled = true // 最小化は有効

        // 3. タイトルバーを非表示 (ドラッグや最小化もできなくなるため注意)
        // window.titleVisibility = .hidden
        // window.titlebarAppearsTransparent = true
        // window.styleMask.remove(.titled) // タイトルバー自体を削除

        // 4. ウィンドウを移動可能にする (タイトルバー非表示時)
        // window.isMovableByWindowBackground = true

        // 5. 影を消す (任意)
        // window.hasShadow = false

        // 6. 右上に配置 (メインスクリーン基準)
        guard let mainScreen = NSScreen.main else { return }
        let screenRect = mainScreen.visibleFrame // メニューバーやDockを除いた領域
        let windowSize = window.frame.size
        let padding: CGFloat = 20 // 画面端からの余白

        let originX = screenRect.maxX - windowSize.width - padding
        let originY = screenRect.maxY - windowSize.height - padding // macOSの座標系は左下が原点

        window.setFrameOrigin(NSPoint(x: originX, y: originY))

        // 7. アプリが非アクティブでもウィンドウを表示し続ける
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    }
}

// 半透明背景用のビュー (macOS 12+)
struct TransparentMaterial: View {
    var body: some View {
        if #available(macOS 12.0, *) {
            Rectangle()
                .fill(.ultraThinMaterial) // 半透明
                .ignoresSafeArea()
        } else {
            // Fallback for older macOS
            Color.gray.opacity(0.2)
                .ignoresSafeArea()
        }
    }
}

// Preview
struct MiniTimerView_Previews: PreviewProvider {
    static var previews: some View {
        MiniTimerView()
            .environmentObject(TimerViewModel())
    }
}
