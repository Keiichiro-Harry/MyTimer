import SwiftUI
import Foundation
import UniformTypeIdentifiers
import AppKit

// MARK: - 2. メインのタイマービュー
struct ContentView: View {

    // --- 状態管理 (State) ---
    @State private var sequence: [TimerSequenceItem] = [
        TimerSequenceItem(name: "足の柔軟", duration: 30, youtubeLink: nil),
        TimerSequenceItem(name: "肩の柔軟", duration: 20, youtubeLink: nil),
        TimerSequenceItem(name: "ベットメイキング", duration: 60, youtubeLink: nil)
    ]
    @State private var currentIndex: Int = 0
    @State private var remainingTime: TimeInterval = 0 // 実行中の残り時間、または開始までの時間
    @State private var isRunning: Bool = false

    @State private var isShowingAddSheet = false
    @State private var editingItem: TimerSequenceItem? = nil

    @State private var currentTime: Date = Date()
    @State private var currentItemEndTime: Date? = nil
    @State private var totalSequenceEndTime: Date? = nil

    @State private var selection: TimerSequenceItem.ID?
    @State private var isShowingFileImporter = false

    @State private var scheduleMode: ScheduleMode = .now // Uses enum from ScheduleMode.swift
    @State private var targetTime: Date = {
        let now = Date()
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        components.minute = (components.minute ?? 0) + 1
        return Calendar.current.date(from: components) ?? now.addingTimeInterval(60)
    }()
    @State private var isWaitingToStart: Bool = false // 実際に予約がセットされ、開始を待っている状態
    @State private var scheduledStartTime: Date? = nil

    // ★アイドル時の表示用 (名前/残り時間)
    @State private var idleDisplayInfo: (name: String, time: TimeInterval)? = nil

    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // --- 計算プロパティ ---

    private var totalSequenceDuration: TimeInterval {
        return sequence.reduce(0) { $0 + $1.duration }
    }

    private var totalRemainingTimeWhileRunning: TimeInterval {
        guard !sequence.isEmpty, currentIndex < sequence.count else { return 0 }
        var total = remainingTime
        let nextIndex = currentIndex + 1
        if nextIndex < sequence.count {
            for i in nextIndex..<sequence.count { total += sequence[i].duration }
        }
        return total
    }

    private var startOfToday: Date {
        Calendar.current.startOfDay(for: Date())
    }

    private var minimumValidTime: Date {
        let now = Date()
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        components.minute = (components.minute ?? 0) + 1
        return Calendar.current.date(from: components) ?? now.addingTimeInterval(60)
    }

    private var dayOffset: Int {
        let today = Calendar.current.startOfDay(for: Date())
        let targetDate = Calendar.current.startOfDay(for: targetTime)
        return Calendar.current.dateComponents([.day], from: today, to: targetDate).day ?? 0
    }

    private var showYear: Bool {
        let projectedEndTime = calculateProjectedEndTime()
        guard let endTime = projectedEndTime else { return false }
        let currentYear = Calendar.current.component(.year, from: currentTime)
        let endYear = Calendar.current.component(.year, from: endTime)
        return currentYear != endYear
    }

    private var calculatedScheduledStartTime: Date? {
        guard scheduleMode == .end else { return nil }
        return targetTime.addingTimeInterval(-totalSequenceDuration)
    }

    private var canStartMidSequence: Bool {
        guard scheduleMode == .end, let calculatedStart = calculatedScheduledStartTime, calculatedStart <= currentTime else {
            return false
        }
        let timeLeft = targetTime.timeIntervalSince(currentTime)
        return timeLeft > 0
    }


    // --- メインのUI (body) ---
    var body: some View {
        NavigationView {
            VStack(spacing: 16) {

                // --- 1. メインタイマー表示 ---
                VStack {
                    if isWaitingToStart {
                        Text("開始まで...")
                            .font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                        Text(formatTime(remainingTime))
                            .font(.system(size: 80, weight: .thin, design: .rounded))

                    } else if let midInfo = idleDisplayInfo, scheduleMode == .end && canStartMidSequence && !isRunning {
                         // ★修正: アイドル時 & 終了モード & 途中開始可能 -> idleDisplayInfo を表示
                         Text(midInfo.name)
                            .font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                         Text(formatTime(midInfo.time))
                            .font(.system(size: 80, weight: .thin, design: .rounded))

                    } else if isRunning || (!isRunning && !isWaitingToStart) {
                        let nameToShow = isRunning ? (sequence[safe: currentIndex]?.name ?? "完了！ 🎉") : (idleDisplayInfo?.name ?? (sequence.isEmpty ? "項目を追加してください" : "完了！ 🎉"))
                        let timeToShow = isRunning ? remainingTime : (idleDisplayInfo?.time ?? 0)

                        Text(nameToShow)
                            .font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)

                        // 完了表示の条件を調整
                        let isCompleteDisplay = !isRunning && !isWaitingToStart && scheduleMode == .now && currentIndex >= sequence.count

                        if !isCompleteDisplay {
                             Text(formatTime(timeToShow))
                                .font(.system(size: 80, weight: .thin, design: .rounded))
                        } else {
                             Spacer().frame(height: 80 + 10)
                        }
                    }
                }
                .frame(minHeight: 150)


                // --- 2. コントロールエリア ---
                HStack(spacing: 8) {
                    Button(buttonLabel) {
                        handleStartButtonPressed()
                    }
                    .font(.title2)
                    .frame(minWidth: 120)
                    .disabled(isRunning) // 実行中のみ無効

                    Picker("", selection: $scheduleMode) {
                        ForEach(ScheduleMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                    .fixedSize()
                    .onChange(of: scheduleMode) { _ in
                        resetPickersToDefault()
                        idleDisplayInfo = calculateIdleDisplay()
                    }
                    .disabled(isRunning || isWaitingToStart)

                    if !isRunning && !isWaitingToStart {
                         Spacer()
                    }

                    if !isRunning && !isWaitingToStart {
                        Text(datePickerLabel)
                            .frame(minWidth: 60, alignment: .trailing)
                            .opacity(scheduleMode == .now ? 0.5 : 1.0)
                        Stepper("", onIncrement: {
                            if let newDate = Calendar.current.date(byAdding: .day, value: 1, to: targetTime) {
                                targetTime = newDate
                                validateAndCorrectTargetTime()
                                idleDisplayInfo = calculateIdleDisplay() // 日付変更時も表示更新
                            }
                        }, onDecrement: {
                            let today = startOfToday
                            if let newDate = Calendar.current.date(byAdding: .day, value: -1, to: targetTime) {
                                targetTime = (newDate < today) ? today : newDate
                                validateAndCorrectTargetTime()
                                idleDisplayInfo = calculateIdleDisplay() // 日付変更時も表示更新
                            }
                        })
                        .labelsHidden().frame(width: 30)
                        .disabled(scheduleMode == .now)
                        .opacity(scheduleMode == .now ? 0.5 : 1.0)
                        DatePicker("", selection: $targetTime, displayedComponents: [.hourAndMinute])
                            .datePickerStyle(.stepperField).labelsHidden().frame(width: 90)
                            .onChange(of: targetTime) { _ in
                                validateAndCorrectTargetTime()
                                idleDisplayInfo = calculateIdleDisplay() // 時刻変更時も表示更新
                            }
                            .disabled(scheduleMode == .now)
                            .opacity(scheduleMode == .now ? 0.5 : 1.0)
                    } else if isRunning {
                         Spacer()
                         Button("リセット") {
                             resetTimer()
                             updateProjectedEndTimes()
                         }.font(.title2)
                    } else { // isWaitingToStart == true
                         Spacer()
                         Button("リセット") {
                              resetTimer()
                              updateProjectedEndTimes()
                         }.font(.title2)
                         .keyboardShortcut(.cancelAction)
                    }
                }
                .padding(.horizontal)
                .frame(height: 40)


                // --- 3. 時刻情報表示 ---
                VStack(spacing: 10) {
                    HStack {
                        Image(systemName: "clock.fill")
                        Text("現在時刻")
                        Spacer()
                        Text(formatDateTime(currentTime))
                            .fontWeight(.bold)
                    }
                    HStack {
                        Image(systemName: "hourglass.bottomhalf.fill")
                        Text(itemEndTimeLabel)
                        Spacer()
                        if canStartMidSequence && scheduleMode == .end && !isWaitingToStart && !isRunning,
                           let midStartCalc = calculateMidSequenceStart()
                        {
                             Text("\(midStartCalc.name) @")
                                 .foregroundColor(.secondary)
                             Text(formatDateTime(midStartCalc.itemEndTime))
                                 .fontWeight(.bold)
                                 .foregroundColor(.orange)
                        }
                        else if let time = itemEndTimeValue {
                             Text(formatDateTime(time))
                                 .fontWeight(.bold)
                                 .foregroundColor(itemEndTimeColor)
                        }
                        else {
                            Text("---").fontWeight(.bold).foregroundColor(.secondary)
                        }
                    }
                    HStack {
                        Image(systemName: "flag.checkered.2.crossed")
                        Text(totalEndTimeLabel)
                        Spacer()
                        if let time = totalEndTimeValue {
                            Text(formatDateTime(time))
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

                // --- 4. シーケンスリスト ---
                List(selection: $selection) {
                    Section(header: Text("タイマーシーケンス")) {
                        ForEach(sequence) { item in
                            HStack {
                                if !isWaitingToStart && isRunning && item.id == sequence[safe: currentIndex]?.id { // 実行中のみハイライト
                                    Image(systemName: "arrow.right.circle.fill")
                                        .foregroundColor(.blue)
                                }
                                if item.youtubeLink != nil {
                                    Image(systemName: "play.tv.fill")
                                        .foregroundColor(.red)
                                }
                                Text(item.name)
                                Spacer()
                                Text(formatTime(item.duration))
                                    .foregroundColor(.secondary)
                            }
                            .tag(item.id)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                if isRunning && !isWaitingToStart {
                                    if let index = sequence.firstIndex(where: { $0.id == item.id }) {
                                        jumpToTimer(at: index)
                                    }
                                } else if !isWaitingToStart {
                                    editingItem = item
                                }
                            }
                        }
                        .onMove(perform: moveItem)
                    }
                }
            }
            .padding()
            .navigationTitle("連続タイマー")
            // --- ツールバー ---
            .toolbar {
                ToolbarItem {
                    Button { isShowingFileImporter = true } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                }
                ToolbarItem {
                    Button { isShowingAddSheet = true } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem {
                    Button { deleteSelectedItem() } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(selection == nil)
                }
            }
            // --- シート ---
            .sheet(isPresented: $isShowingAddSheet) {
                TimerEditView(item: nil) { (name, duration) in
                    let newItem = TimerSequenceItem(name: name, duration: duration, youtubeLink: nil)
                    sequence.append(newItem)
                    if !isRunning && !isWaitingToStart {
                        resetTimer()
                        updateProjectedEndTimes()
                        idleDisplayInfo = calculateIdleDisplay() // 追加後更新
                    }
                }
            }
            .sheet(item: $editingItem) { item in
                TimerEditView(item: item) { (newName, newDuration) in
                    updateItem(id: item.id, newName: newName, newDuration: newDuration, oldLink: item.youtubeLink)
                }
            }
            // --- ファイルインポーター ---
            .fileImporter(
                isPresented: $isShowingFileImporter,
                allowedContentTypes: [UTType.commaSeparatedText, UTType.plainText]
            ) { result in
                    switch result {
                    case .success(let url): importCSV(from: url)
                    case .failure(let error): print("Error importing file: \(error.localizedDescription)")
                    }
            }
            // --- タイマーイベント ---
            .onReceive(timer) { newTime in
                currentTime = newTime

                if isWaitingToStart {
                    guard let start = scheduledStartTime else {
                        resetTimer(); return
                    }
                    if currentTime >= start {
                        isWaitingToStart = false
                        scheduledStartTime = nil
                        resetTimer()
                        toggleTimer()
                    } else {
                        remainingTime = start.timeIntervalSince(currentTime) // 更新は countdown のみ
                        updateProjectedEndTimes()
                    }
                } else if isRunning {
                    updateRunningTimerState() // 実際のタイマー進行
                    updateProjectedEndTimes()
                } else {
                    // アイドル時
                    updateProjectedEndTimes()
                    validateAndCorrectTargetTime()
                    idleDisplayInfo = calculateIdleDisplay() // 毎秒アイドル表示を更新
                }
            }
            // --- 起動時処理 ---
            .onAppear {
                resetTimer()
                updateProjectedEndTimes()
                idleDisplayInfo = calculateIdleDisplay()
            }
        }
    }

    // --- UI表示用の計算プロパティ群 ---

    private var buttonLabel: String {
        if isWaitingToStart { return "予約をキャンセル" }
        if isRunning { return "一時停止" }
        switch scheduleMode {
            case .now: return "スタート"
            case .start: return "予約スタート"
            case .end:
                if canStartMidSequence {
                    return "途中スタート"
                } else {
                    return "予約スタート"
                }
        }
    }

    private var datePickerLabel: String {
         "\(dayOffset) 日後 (\(formattedDate(from: targetTime)))"
    }

    private var itemEndTimeLabel: String {
        if isWaitingToStart { return "予約開始時刻" }
        if !isRunning {
            switch scheduleMode {
                case .now: return "項目終了時刻"
                case .start: return "予約開始時刻"
                case .end:
                    if canStartMidSequence { return "途中開始" }
                    else { return "予約開始時刻" }
            }
        } else {
            return "項目終了時刻"
        }
    }

    private var itemEndTimeValue: Date? {
        if isWaitingToStart { return scheduledStartTime }
        if !isRunning {
            switch scheduleMode {
                case .now: return calculateProjectedItemEndTime()
                case .start: return targetTime
                case .end: return calculatedScheduledStartTime
            }
        } else {
            return currentItemEndTime
        }
    }

    private var itemEndTimeColor: Color {
        if isWaitingToStart { return .purple }
        if !isRunning {
             switch scheduleMode {
                 case .now: return .blue
                 case .start: return .purple
                 case .end: return .purple
             }
         } else {
             return .blue
         }
    }

    private var totalEndTimeLabel: String {
        if isWaitingToStart { return "予約終了時刻" }
        if !isRunning && scheduleMode != .now { return "予約終了時刻" }
        return "全体終了時刻"
    }

    private var totalEndTimeValue: Date? {
         calculateProjectedEndTime()
    }


    // --- ヘルパー関数群 ---

    private func resetPickersToDefault() {
        targetTime = minimumValidTime
    }

    private func handleStartButtonPressed() {
        idleDisplayInfo = nil // ボタン押下時はクリア

        if isWaitingToStart {
            resetTimer() // isWaitingToStart=false, idleDisplayInfo更新
            updateProjectedEndTimes()
        } else if isRunning {
            toggleTimer() // isRunning=false, idleDisplayInfo更新
        } else {
            switch scheduleMode {
            case .now:
                resetTimer() // idleDisplayInfo更新
                toggleTimer() // isRunning=true
            case .start:
                validateAndCorrectTargetTime()
                scheduleStart() // isWaitingToStart=true, remainingTime更新
            case .end:
                validateAndCorrectTargetTime()
                if canStartMidSequence {
                    // 途中スタート
                    let timeLeft = targetTime.timeIntervalSince(currentTime)
                    let timeToSkip = totalSequenceDuration - timeLeft
                    let (index, remaining) = findMidpoint(skip: timeToSkip)
                    
                    // 状態をセットして即時スタート
                    currentIndex = index
                    remainingTime = remaining // toggleTimerがこれを使う
                    toggleTimer() // isRunning = true
                } else {
                    // 予約実行
                    scheduleStart() // isWaitingToStart=true, remainingTime更新
                }
            }
        }
    }

    // ★修正: アイドル時の表示内容計算ロジック
    private func calculateIdleDisplay() -> (name: String, time: TimeInterval)? {
        guard !isRunning, !isWaitingToStart else { return nil } // アイドル時のみ計算

        switch scheduleMode {
        case .now:
            let name = sequence[safe: currentIndex]?.name ?? (sequence.isEmpty ? "項目を追加してください" : "完了！ 🎉")
            let time = sequence[safe: currentIndex]?.duration ?? 0
            return (name, time)

        case .start:
            if targetTime > currentTime {
                 return ("開始まで...", targetTime.timeIntervalSince(currentTime))
            } else {
                 // 過去時刻 (バリデーションでほぼ防がれる) -> now相当の表示
                 let name = sequence.first?.name ?? (sequence.isEmpty ? "項目を追加してください" : "完了！ 🎉")
                 let time = sequence.first?.duration ?? 0
                 return (name, time)
            }

        case .end:
            if let calculatedStart = calculatedScheduledStartTime, calculatedStart > currentTime {
                // 未来に開始
                return ("開始まで...", calculatedStart.timeIntervalSince(currentTime))
            } else if canStartMidSequence {
                // 途中開始
                let timeLeft = targetTime.timeIntervalSince(currentTime)
                let timeToSkip = totalSequenceDuration - timeLeft
                let (index, remaining) = findMidpoint(skip: timeToSkip)
                if index < sequence.count {
                    return ("\(sequence[index].name) 残り...", remaining)
                } else {
                     return ("完了！ 🎉", 0)
                }
            } else {
                 // 終了時刻も過ぎている
                 return ("完了！ 🎉", 0)
            }
        }
    }


    private func calculateProjectedEndTime() -> Date? {
        if isWaitingToStart, let start = scheduledStartTime {
            return start.addingTimeInterval(totalSequenceDuration)
        }
        else if isRunning, let itemEnd = currentItemEndTime {
             return itemEnd.addingTimeInterval(totalRemainingTimeWhileRunning - remainingTime)
        }
        else if !isRunning && scheduleMode == .start {
            return targetTime.addingTimeInterval(totalSequenceDuration)
        }
        else if !isRunning && scheduleMode == .end {
            return targetTime
        }
        else if !isRunning && scheduleMode == .now && !sequence.isEmpty && currentIndex < sequence.count {
            // ★ アイドル時は remainingTime ではなく totalRemainingTimeWhileRunning で計算
             return currentTime.addingTimeInterval(totalRemainingTimeWhileRunning)
        }
        else {
             return nil
        }
    }

    private func calculateProjectedItemEndTime() -> Date? {
        // ★ アイドル時 & now モードのみ計算
        guard !isRunning, !isWaitingToStart, scheduleMode == .now, !sequence.isEmpty, currentIndex < sequence.count else {
            return nil
        }
         // ★ アイドル時は remainingTime ではなく、最初のアイテムの duration で計算
        let firstItemDuration = sequence.first?.duration ?? 0
        return currentTime.addingTimeInterval(firstItemDuration)
    }


    private func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        if showYear {
            formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        } else {
            formatter.dateFormat = "MM/dd HH:mm:ss"
        }
        return formatter.string(from: date)
    }

    private func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter()
        let isSameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
        if isSameYear {
            formatter.dateFormat = "MM/dd"
        } else {
            formatter.dateFormat = "yyyy/MM/dd"
        }
        return formatter.string(from: date)
    }

    private func validateAndCorrectTargetTime() {
        let minTime = minimumValidTime
        if targetTime < minTime {
            var targetComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: targetTime)
            let minComponents = Calendar.current.dateComponents([.hour, .minute], from: minTime)
            if Calendar.current.isDate(targetTime, inSameDayAs: minTime) {
                 targetComponents.hour = minComponents.hour
                 targetComponents.minute = minComponents.minute
                 if let correctedDate = Calendar.current.date(from: targetComponents) {
                      // targetTime が直接変更されると onChange が無限ループする可能性があるため
                      // 異なる値の場合のみ代入
                      if targetTime != correctedDate {
                           targetTime = correctedDate
                      }
                 } else {
                      if targetTime != minTime { targetTime = minTime }
                 }
            }
       }
    }

    private func scheduleStart() {
        guard !sequence.isEmpty else { return }
        let now = Date()

        if scheduleMode == .start {
            guard targetTime > now else {
                resetTimer(); toggleTimer(); return
            }
            scheduledStartTime = targetTime

        } else { // scheduleMode == .end (かつ calculatedStartTime > now)
            guard let calculatedStart = calculatedScheduledStartTime, calculatedStart > now else {
                 print("Error: scheduleStart called unexpectedly for past end time.")
                 resetTimer(); toggleTimer(); return
            }
            scheduledStartTime = calculatedStart
        }

        isWaitingToStart = true
        isRunning = false
        currentIndex = 0
        remainingTime = scheduledStartTime?.timeIntervalSince(now) ?? 0 // ここで countdown 時間をセット
        updateProjectedEndTimes()
    }

    private func findMidpoint(skip timeToSkip: TimeInterval) -> (index: Int, remaining: TimeInterval) {
        var elapsed: TimeInterval = 0
        for (i, item) in sequence.enumerated() {
            let itemEndTime = elapsed + item.duration
            if timeToSkip < itemEndTime {
                let timeElapsedInThisItem = timeToSkip - elapsed
                let timeRemainingInThisItem = item.duration - timeElapsedInThisItem
                return (i, timeRemainingInThisItem)
            }
            elapsed = itemEndTime
        }
        return (sequence.count, 0)
    }

    private func openVideoInBrowser(urlString: String?) {
        guard var urlString = urlString, !urlString.isEmpty else { return }
        if urlString.contains("youtube.com/watch") && !urlString.contains("autoplay=1") {
            urlString += "&autoplay=1"
        }
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private func jumpToTimer(at index: Int) {
        guard index < sequence.count else { return }
        currentIndex = index
        remainingTime = sequence[index].duration
        if isRunning {
            let now = Date()
            currentItemEndTime = now.addingTimeInterval(remainingTime)
            if let link = sequence[safe: index]?.youtubeLink {
                openVideoInBrowser(urlString: link)
            }
        }
         updateProjectedEndTimes()
    }

    private func updateProjectedEndTimes() {
        let baseTime = currentTime
        guard !sequence.isEmpty else {
            currentItemEndTime = nil; totalSequenceEndTime = nil; return
        }
        if isWaitingToStart, let start = scheduledStartTime {
             currentItemEndTime = start
             totalSequenceEndTime = start.addingTimeInterval(totalSequenceDuration)
        }
        else if isRunning {
             guard currentIndex < sequence.count else {
                  // 実行中に完了した場合
                  currentItemEndTime = nil
                  totalSequenceEndTime = currentItemEndTime // 完了時刻を totalEndTime に保持（直前の計算値）
                  return
             }
              if let itemEnd = self.currentItemEndTime { // Use the target end time set during state update
                    totalSequenceEndTime = itemEnd.addingTimeInterval(totalRemainingTimeWhileRunning - remainingTime)
              } else { // Fallback if currentItemEndTime is somehow nil
                   totalSequenceEndTime = baseTime.addingTimeInterval(totalRemainingTimeWhileRunning)
              }
              // currentItemEndTime は updateRunningTimerState で更新される
        }
        else if !isWaitingToStart && scheduleMode == .now {
             guard currentIndex < sequence.count else {
                  currentItemEndTime = nil; totalSequenceEndTime = nil; return
             }
             // ★ アイドル時は remainingTime (最初のアイテムの duration) で計算
             currentItemEndTime = baseTime.addingTimeInterval(remainingTime)
             totalSequenceEndTime = baseTime.addingTimeInterval(totalSequenceDuration) // 全体の長さで計算
        }
        else if !isWaitingToStart && scheduleMode == .start {
             currentItemEndTime = targetTime
             totalSequenceEndTime = targetTime.addingTimeInterval(totalSequenceDuration)
        }
        else if !isWaitingToStart && scheduleMode == .end {
             if let calculatedStart = calculatedScheduledStartTime, calculatedStart > baseTime {
                  currentItemEndTime = calculatedStart // 未来開始の予約開始時刻
             } else if let midStartInfo = calculateMidSequenceStart() {
                  currentItemEndTime = midStartInfo.itemEndTime // 途中開始アイテムの予測終了時刻
             } else {
                  currentItemEndTime = nil // 過去時刻
             }
             totalSequenceEndTime = targetTime // 指定された終了時刻
        }
        else {
            currentItemEndTime = nil; totalSequenceEndTime = nil
        }
    }


    private func importCSV(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }
        do {
            let fileContent = try String(contentsOf: url, encoding: .utf8)
            let newSequence = parseCSV(content: fileContent)
            if !newSequence.isEmpty {
                DispatchQueue.main.async {
                    self.sequence = newSequence
                    self.resetTimer() // idleDisplayInfo も更新される
                    self.updateProjectedEndTimes()
                }
            }
        } catch {
            print("Failed to read file: \(error.localizedDescription)")
        }
    }

    private func parseCSV(content: String) -> [TimerSequenceItem] {
        var items: [TimerSequenceItem] = []
        let lines = content.components(separatedBy: .newlines)
        for line in lines {
            if line.isEmpty { continue }
            let cleanedLine = line.replacingOccurrences(of: "\"", with: "")
            let columns = cleanedLine.split(separator: ",").map { String($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            guard columns.count >= 2 else { continue }
            let name = columns[0]
            let durationString = columns[1]
            let youtubeLink: String? = (columns.count >= 3 && !columns[2].isEmpty) ? columns[2] : nil
            if let duration = TimeInterval(durationString) {
                items.append(TimerSequenceItem(name: name, duration: duration, youtubeLink: youtubeLink))
            }
        }
        return items
    }

    private func moveItem(from source: IndexSet, to destination: Int) {
        sequence.move(fromOffsets: source, toOffset: destination)
        resetTimer() // idleDisplayInfo も更新される
        updateProjectedEndTimes()
    }

    private func updateItem(id: UUID, newName: String, newDuration: TimeInterval, oldLink: String?) {
        if let index = sequence.firstIndex(where: { $0.id == id }) {
            sequence[index] = TimerSequenceItem(id: id, name: newName, duration: newDuration, youtubeLink: oldLink)
            resetTimer() // idleDisplayInfo も更新される
            updateProjectedEndTimes()
        }
    }

    private func deleteSelectedItem() {
        guard let selectedID = selection else { return }
        if let indexToRemove = sequence.firstIndex(where: { $0.id == selectedID }) {
            sequence.remove(at: indexToRemove)
            selection = nil
            resetTimer() // idleDisplayInfo も更新される
            updateProjectedEndTimes()
        }
    }

    private func resetTimer() {
        isRunning = false
        isWaitingToStart = false
        scheduledStartTime = nil
        currentIndex = 0
        remainingTime = sequence.first?.duration ?? 0
        resetPickersToDefault()
        idleDisplayInfo = calculateIdleDisplay() // リセット時にアイドル表示を計算
    }

    private func updateRunningTimerState() {
        guard isRunning else { return }
        guard var targetItemEndTime = currentItemEndTime else {
            print("Warning: targetItemEndTime became nil during running state. Resetting timer.")
            resetTimer()
            updateProjectedEndTimes()
            return
        }

        var didAdvance = false

        while currentTime > targetItemEndTime {
            let nextIndex = currentIndex + 1
            if nextIndex < sequence.count {
                let durationOfNextItem = sequence[nextIndex].duration
                let newTargetItemEndTime = targetItemEndTime.addingTimeInterval(durationOfNextItem)

                currentIndex = nextIndex
                targetItemEndTime = newTargetItemEndTime
                self.currentItemEndTime = newTargetItemEndTime // ★ 実行中のターゲット時刻を更新
                didAdvance = true
            } else {
                 // --- 全シーケンス完了 ---
                 // isRunning を false にし、表示を更新するために resetTimer を呼ぶ
                 resetTimer()
                 updateProjectedEndTimes() // 完了時の時刻表示を更新
                 return // 処理終了
            }
        }

        // while ループを抜けた = 現在のアイテムはまだ実行中
        self.remainingTime = max(0, targetItemEndTime.timeIntervalSince(currentTime))

        if didAdvance {
            // スリープ復帰判定ロジック
            let fullDuration = sequence[safe: currentIndex]?.duration ?? 0
            if (fullDuration - self.remainingTime) < 2.0 {
                if let link = sequence[safe: currentIndex]?.youtubeLink {
                    openVideoInBrowser(urlString: link)
                }
            } else {
                print("スリープ復帰を検出。動画再生をスキップ: \(sequence[safe: currentIndex]?.name ?? "")")
            }
        }
    }

    private func toggleTimer() {
        guard !isWaitingToStart else { return }
        if sequence.isEmpty { isRunning = false; return }

        // 完了状態からのスタート時のみリセット
        if !isRunning && currentIndex >= sequence.count {
             resetTimer()
             // resetTimer 内で idleDisplayInfo が更新される
        } else {
            // 実行 <=> 一時停止 の切り替え
            isRunning.toggle()
            idleDisplayInfo = nil // タイマーが動き出したらアイドル表示は不要
        }


        if isRunning {
            // START or RESUME
            let now = Date()
            // ターゲット終了時刻を再設定
            self.currentItemEndTime = now.addingTimeInterval(remainingTime)

            // (再開時は動画を開かない。開始時またはジャンプ時のみ)
            // この toggleTimer は再開時にも呼ばれるため、ここでは動画を開かない。
            // 最初のスタートは handleStartButtonPressed 内の toggleTimer 呼び出し前で処理。
             if let link = sequence[safe: currentIndex]?.youtubeLink, remainingTime == sequence[safe: currentIndex]?.duration {
                  // If resuming exactly at the beginning (or very close), open video
                  // This handles the case where start button is pressed in idle mode
                  openVideoInBrowser(urlString: link)
             }

        }
        updateProjectedEndTimes()
    }


    private func formatTime(_ time: TimeInterval) -> String {
        let totalSeconds = Int(max(0, time)) // Ensure non-negative
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

     private func calculateMidSequenceStart() -> (index: Int, name: String, itemEndTime: Date)? {
          guard scheduleMode == .end, let calculatedStart = calculatedScheduledStartTime, calculatedStart <= currentTime else {
               return nil
          }
          let now = currentTime
          let timeLeft = targetTime.timeIntervalSince(now)
          guard timeLeft > 0 else { return nil }
          let timeToSkip = totalSequenceDuration - timeLeft
          let (index, remaining) = findMidpoint(skip: timeToSkip)
          guard index < sequence.count else { return nil }
          let itemName = sequence[index].name
          let itemEndTime = now.addingTimeInterval(remaining)
          return (index, itemName, itemEndTime)
     }

}

// MARK: - Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
