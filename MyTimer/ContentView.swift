import SwiftUI
import Foundation
import UniformTypeIdentifiers

// MARK: - 2. メインのタイマービュー
struct ContentView: View {
    
    // --- 状態管理 (State) ---
    @State private var sequence: [TimerSequenceItem] = [
        TimerSequenceItem(name: "足の柔軟", duration: 30),
        TimerSequenceItem(name: "肩の柔軟", duration: 20),
        TimerSequenceItem(name: "ベットメイキング", duration: 60)
    ]
    @State private var currentIndex: Int = 0
    @State private var remainingTime: TimeInterval = 0
    @State private var isRunning: Bool = false

    @State private var isShowingAddSheet = false
    @State private var editingItem: TimerSequenceItem? = nil

    @State private var currentTime: Date = Date()
    // ★
    // currentItemEndTime と totalSequenceEndTime は、
    // タイマー実行中は「絶対的な終了時刻 (ターゲット)」として、
    // 停止中は「予測時刻」として機能するようになります。
    @State private var currentItemEndTime: Date? = nil
    @State private var totalSequenceEndTime: Date? = nil
    
    @State private var selection: TimerSequenceItem.ID?
    @State private var isShowingFileImporter = false

    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // --- 計算プロパティ ---
    private var totalRemainingTime: TimeInterval {
        // (変更なし)
        guard !sequence.isEmpty, currentIndex < sequence.count else { return 0 }
        var total = remainingTime
        let nextIndex = currentIndex + 1
        if nextIndex < sequence.count {
            for i in nextIndex..<sequence.count { total += sequence[i].duration }
        }
        return total
    }

    // --- メインのUI (body) ---
    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                
                // (1. メインタイマー表示 - 変更なし)
                VStack {
                    if currentIndex < sequence.count {
                        Text(sequence[currentIndex].name)
                            .font(.largeTitle)
                            .fontWeight(.medium)
                            .padding(.bottom, 5)

                        Text(formatTime(remainingTime))
                            .font(.system(size: 80, weight: .thin, design: .rounded))
                    } else {
                        Text(sequence.isEmpty ? "項目を追加してください" : "完了！ 🎉")
                            .font(.largeTitle)
                            .fontWeight(.medium)
                            .padding(.vertical, 40)
                    }
                }
                .frame(minHeight: 150)

                // (2. コントロールボタン - 変更なし)
                HStack(spacing: 20) {
                    Button(isRunning ? "一時停止" : "スタート") { toggleTimer() }.font(.title2)
                    Button("リセット") {
                        resetTimer()
                        updateProjectedEndTimes(basedOn: Date())
                    }.font(.title2)
                }
                .padding(.bottom, 10)

                // (3. 時刻情報表示 - 変更なし)
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: "clock.fill")
                        Text("現在時刻")
                        Spacer()
                        Text(currentTime.formatted(.dateTime.hour().minute().second()))
                            .fontWeight(.bold)
                    }
                    HStack {
                        Image(systemName: "hourglass.bottomhalf.fill")
                        Text("項目終了時刻")
                        Spacer()
                        if let endTime = currentItemEndTime {
                            Text(endTime.formatted(.dateTime.hour().minute().second()))
                                .fontWeight(.bold)
                                .foregroundColor(.blue)
                        } else {
                            Text("---").fontWeight(.bold).foregroundColor(.secondary)
                        }
                    }
                    HStack {
                        Image(systemName: "flag.checkered.2.crossed")
                        Text("全体終了時刻")
                        Spacer()
                        if let totalEndTime = totalSequenceEndTime {
                            Text(totalEndTime.formatted(.dateTime.hour().minute().second()))
                                .fontWeight(.bold)
                                .foregroundColor(.green)
                        } else {
                            Text("---").fontWeight(.bold).foregroundColor(.secondary)
                        }
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.12))
                .cornerRadius(10)
                .padding(.horizontal)

                // (4. シーケンスリスト - 変更なし)
                List(selection: $selection) {
                    Section(header: Text("タイマーシーケンス")) {
                        ForEach(sequence) { item in
                            HStack {
                                if item.id == sequence[safe: currentIndex]?.id {
                                    Image(systemName: "arrow.right.circle.fill")
                                        .foregroundColor(.blue)
                                }
                                Text(item.name)
                                Spacer()
                                Text(formatTime(item.duration))
                                    .foregroundColor(.secondary)
                            }
                            .tag(item.id)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                if isRunning {
                                    if let index = sequence.firstIndex(where: { $0.id == item.id }) {
                                        // ★ジャンプ時もターゲット時刻を再設定
                                        currentIndex = index
                                        remainingTime = sequence[index].duration
                                        // ターゲット時刻を「今」基準で再計算
                                        let now = Date()
                                        currentItemEndTime = now.addingTimeInterval(remainingTime)
                                        totalSequenceEndTime = now.addingTimeInterval(totalRemainingTime)
                                    }
                                } else {
                                    editingItem = item
                                }
                            }
                        }
                        .onMove(perform: moveItem)
                    }
                }
            }
            .navigationTitle("連続タイマー")
            // (ツールバー - 変更なし)
            .toolbar {
                ToolbarItem {
                    Button {
                        isShowingFileImporter = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                ToolbarItem {
                    Button {
                        isShowingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem {
                    Button {
                        deleteSelectedItem()
                    } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(selection == nil)
                }
            }
            // (シート - 変更なし)
            .sheet(isPresented: $isShowingAddSheet) {
                TimerEditView(item: nil) { (name, duration) in
                    let newItem = TimerSequenceItem(name: name, duration: duration)
                    sequence.append(newItem)
                    if !isRunning {
                        resetTimer()
                        updateProjectedEndTimes(basedOn: Date())
                    }
                }
            }
            .sheet(item: $editingItem) { item in
                TimerEditView(item: item) { (newName, newDuration) in
                    updateItem(id: item.id, newName: newName, newDuration: newDuration)
                }
            }
            // (ファイルインポーター - 変更なし)
            .fileImporter(
                isPresented: $isShowingFileImporter,
                allowedContentTypes: [UTType.commaSeparatedText, UTType.plainText],
                onCompletion: { result in
                    switch result {
                    case .success(let url):
                        importCSV(from: url)
                    case .failure(let error):
                        print("Error importing file: \(error.localizedDescription)")
                    }
                }
            )
            // ★ onReceive がメインの処理ロジックになります
            .onReceive(timer) { newTime in
                currentTime = newTime
                
                if isRunning {
                    // ★タイマー作動中
                    // スリープからの復帰を考慮した
                    // 状態更新関数を呼ぶ
                    updateRunningTimerState()
                } else {
                    // ★タイマー停止中
                    // 予測時刻を計算・表示する
                    updateProjectedEndTimes(basedOn: newTime)
                }
            }
            .onAppear {
                resetTimer()
                updateProjectedEndTimes(basedOn: Date())
            }
        }
    }

    // --- ヘルパー関数群 ---
    
    // ★ 予測時刻を計算 (停止中に使用)
    private func updateProjectedEndTimes(basedOn time: Date) {
        guard !sequence.isEmpty, currentIndex < sequence.count else {
            currentItemEndTime = nil
            totalSequenceEndTime = nil
            return
        }
        currentItemEndTime = time.addingTimeInterval(remainingTime)
        totalSequenceEndTime = time.addingTimeInterval(totalRemainingTime)
    }
    
    // ★ (変更なし) CSVインポート
    private func importCSV(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }
        do {
            let fileContent = try String(contentsOf: url, encoding: .utf8)
            let newSequence = parseCSV(content: fileContent)
            if !newSequence.isEmpty {
                DispatchQueue.main.async {
                    self.sequence = newSequence
                    self.resetTimer()
                    self.updateProjectedEndTimes(basedOn: Date())
                }
            }
        } catch {
            print("Failed to read file: \(error.localizedDescription)")
        }
    }

    // ★ (修正) CSV解析
        private func parseCSV(content: String) -> [TimerSequenceItem] {
            var items: [TimerSequenceItem] = []
            // あらゆる改行コードで分割
            let lines = content.components(separatedBy: .newlines)
            
            for line in lines {
                if line.isEmpty { continue } // 空行を無視
                
                // クォーテーションを削除
                let cleanedLine = line.replacingOccurrences(of: "\"", with: "")
                
                let columns = cleanedLine.split(separator: ",").map { String($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                
                if columns.count == 2 {
                    let name = columns[0]
                    
                    // ↓↓↓ ★★★ この行が抜けていました ★★★ ↓↓↓
                    let durationString = columns[1]
                    // ↑↑↑ ★★★ この行を追加 ★★★ ↑↑↑
                    
                    if let duration = TimeInterval(durationString) {
                        items.append(TimerSequenceItem(name: name, duration: duration))
                    }
                }
            }
            return items
        }
    
    // ★ (変更なし) 並び替え
    private func moveItem(from source: IndexSet, to destination: Int) {
        sequence.move(fromOffsets: source, toOffset: destination)
        resetTimer()
        updateProjectedEndTimes(basedOn: Date())
    }
    
    // ★ (変更なし) 編集
    private func updateItem(id: UUID, newName: String, newDuration: TimeInterval) {
        if let index = sequence.firstIndex(where: { $0.id == id }) {
            sequence[index] = TimerSequenceItem(id: id, name: newName, duration: newDuration)
            resetTimer()
            updateProjectedEndTimes(basedOn: Date())
        }
    }

    // ★ (変更なし) 削除
    private func deleteSelectedItem() {
        guard let selectedID = selection else { return }
        if let indexToRemove = sequence.firstIndex(where: { $0.id == selectedID }) {
            sequence.remove(at: indexToRemove)
            selection = nil
            resetTimer()
            updateProjectedEndTimes(basedOn: Date())
        }
    }

    // ★ (変更なし) リセット
    private func resetTimer() {
        isRunning = false
        currentIndex = 0
        remainingTime = sequence.first?.duration ?? 0
    }

    // ★ 削除: 以前の updateTimer() は不要になり、
    // updateRunningTimerState() に置き換わります。

    // ★ 追加: スリープ復帰を処理するタイマー更新ロジック
    private func updateRunningTimerState() {
        guard isRunning else { return }
        
        // 1. ターゲットとなる終了時刻を取得
        guard var targetItemEndTime = currentItemEndTime else {
            // ターゲット時刻がない (バグなど)
            resetTimer()
            return
        }
        
        // 2. 「キャッチアップ・ループ」
        // 現在時刻 (currentTime) がターゲット時刻を過ぎている間、
        // そのタイマーはスリープ中に完了したとみなし、
        // 次のタイマーに進める処理を繰り返します。
        while currentTime > targetItemEndTime {
            let nextIndex = currentIndex + 1
            
            if nextIndex < sequence.count {
                // --- 次のタイマーがある ---
                // 次のアイテムの持続時間を取得
                let durationOfNextItem = sequence[nextIndex].duration
                
                // ★重要:
                // 次のターゲット時刻 = (完了した)ターゲット時刻 + 次の持続時間
                let newTargetItemEndTime = targetItemEndTime.addingTimeInterval(durationOfNextItem)

                // 状態を更新
                currentIndex = nextIndex
                targetItemEndTime = newTargetItemEndTime // ループの次の周回のため
                self.currentItemEndTime = newTargetItemEndTime // UIに反映
                self.totalSequenceEndTime = targetItemEndTime.addingTimeInterval(totalRemainingTime) //全体も更新

            } else {
                // --- 全シーケンス完了 ---
                resetTimer()
                updateProjectedEndTimes(basedOn: Date())
                return // ループと関数を抜ける
            }
        }
        
        // 3. ループが終了した
        // (currentTime <= targetItemEndTime)
        // = 現在の `currentIndex` が正しく実行中である
        
        // UI用の「残り時間」を計算して反映
        self.remainingTime = targetItemEndTime.timeIntervalSince(currentTime)
    }

    // ★ 削除: goToNextTimer() は updateRunningTimerState の
    // ループ処理に統合されたため不要になります。

    // ★ スタート・ストップ (ロジック修正)
    private func toggleTimer() {
        if sequence.isEmpty { isRunning = false; return }
        if currentIndex >= sequence.count {
            resetTimer()
        }
        
        // 状態を反転
        isRunning.toggle()
        
        if isRunning {
            // ★ START または RESUME (再開)
            // 「今」を基準に、現在の「残り時間」を使って
            // ターゲットとなる終了時刻を計算し、「ロック」します。
            let now = Date()
            currentItemEndTime = now.addingTimeInterval(remainingTime)
            totalSequenceEndTime = now.addingTimeInterval(totalRemainingTime)
        }
        // ★ PAUSE (一時停止)
        // 何もしません。`remainingTime` は最後に計算された値が
        // 保持されているので、`isRunning` が false になるだけでOK。
        // `onReceive` が `updateProjectedEndTimes` を呼び出し、
        // 自動的に「予測時刻」の表示に切り替わります。
    }

    // ★ (変更なし) フォーマット
    private func formatTime(_ time: TimeInterval) -> String {
        let totalSeconds = Int(time)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// (extension と Preview - 変更なし)
extension Collection {
    subscript(safe index: Index) -> Element? {
        return indices.contains(index) ? self[index] : nil
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
