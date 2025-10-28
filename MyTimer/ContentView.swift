import SwiftUI
import Foundation
import UniformTypeIdentifiers
import AppKit

// MARK: - 2. メインのタイマービュー
struct ContentView: View {

    // --- State ---
    @State private var sequence: [TimerSequenceItem] = [ // Default sequence
        TimerSequenceItem(name: "Default Item 1", duration: 10),
        TimerSequenceItem(name: "Default Item 2", duration: 20)
    ]
    @State private var currentIndex: Int = 0
    @State private var remainingTime: TimeInterval = 0
    @State private var isRunning: Bool = false
    @State private var isShowingAddSheet = false
    @State private var editingItem: TimerSequenceItem? = nil
    @State private var currentTime: Date = Date()
    @State private var currentItemEndTime: Date? = nil
    @State private var totalSequenceEndTime: Date? = nil
    @State private var selection: TimerSequenceItem.ID? // For sequence list
    @State private var templateSelection: TimerTemplate.ID? // For template list selection
    @State private var isShowingFileImporter = false
    @State private var scheduleMode: ScheduleMode = .now
    @State private var targetTime: Date = ContentView.defaultTargetTime()
    @State private var isWaitingToStart: Bool = false
    @State private var scheduledStartTime: Date? = nil
    @State private var idleDisplayInfo: (name: String, time: TimeInterval)? = nil
    @AppStorage("timerTemplates") private var templatesData: Data = Data()
    @State private var savedTemplates: [TimerTemplate] = []
    @State private var showingSaveAlert = false
    @State private var newTemplateName: String = ""
    @State private var showingDuplicateNameAlert = false
    @State private var loadedTemplateId: UUID? = nil

    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    // --- Computed Properties ---
    private var totalSequenceDuration: TimeInterval { sequence.reduce(0) { $0 + $1.duration } }
    private var totalRemainingTimeWhileRunning: TimeInterval {
        guard !sequence.isEmpty, currentIndex < sequence.count else { return 0 }
        var total = remainingTime; let nextIndex = currentIndex + 1
        if nextIndex < sequence.count { for i in nextIndex..<sequence.count { total += sequence[i].duration } }
        return total
    }
    private var startOfToday: Date { Calendar.current.startOfDay(for: Date()) }
    private var minimumValidTime: Date { ContentView.defaultTargetTime() }
    private var dayOffset: Int { Calendar.current.dateComponents([.day], from: startOfToday, to: Calendar.current.startOfDay(for: targetTime)).day ?? 0 }
    private var showYear: Bool {
        guard let endTime = calculateProjectedEndTime() else { return false }
        return Calendar.current.component(.year, from: currentTime) != Calendar.current.component(.year, from: endTime)
    }
    private var calculatedScheduledStartTime: Date? { scheduleMode == .end ? targetTime.addingTimeInterval(-totalSequenceDuration) : nil }
    private var canStartMidSequence: Bool {
        guard scheduleMode == .end, let start = calculatedScheduledStartTime, start <= currentTime else { return false }
        return targetTime.timeIntervalSince(currentTime) > 0
    }
    private var buttonLabel: String {
        if isWaitingToStart { return "予約をキャンセル" }
        if isRunning { return "一時停止" }
        switch scheduleMode {
        case .now: return "スタート"
        case .start: return "予約スタート"
        case .end: return canStartMidSequence ? "途中スタート" : "予約スタート"
        }
    }
    private var datePickerLabel: String {
        let datePart = formattedDate(from: targetTime); switch dayOffset {
        case 0: return "今日 \(datePart)"; case 1: return "明日 \(datePart)"; default: return "\(dayOffset)日後 \(datePart)"
        }
    }
    private var itemEndTimeLabel: String {
        if isWaitingToStart { return "予約開始時刻" }; if !isRunning { switch scheduleMode {
        case .now: return "項目終了時刻"; case .start: return "予約開始時刻"; case .end: return canStartMidSequence ? "途中開始" : "予約開始時刻" } }
        else { return "項目終了時刻" }
    }
    private var itemEndTimeValue: Date? {
        if isWaitingToStart { return scheduledStartTime }; if !isRunning { switch scheduleMode {
        case .now: return calculateProjectedItemEndTime(); case .start: return targetTime; case .end: return calculatedScheduledStartTime } }
        else { return currentItemEndTime }
    }
    private var itemEndTimeColor: Color {
        if isWaitingToStart { return .purple }; if !isRunning { switch scheduleMode {
        case .now: return .blue; case .start: return .purple; case .end: return .purple } }
        else { return .blue }
    }
    private var totalEndTimeLabel: String {
        if isWaitingToStart { return "予約終了時刻" }; if !isRunning && scheduleMode != .now { return "予約終了時刻" }; return "全体終了時刻"
    }
    private var totalEndTimeValue: Date? { calculateProjectedEndTime() }
    private var currentSequenceHeader: String {
        if let id = loadedTemplateId, let name = savedTemplates.first(where: { $0.id == id })?.name { return "Current Sequence (\(name))" }
        else { return "Current Sequence" }
    }


    // --- Body ---
    var body: some View {
        NavigationSplitView {
            // --- サイドバー (Templates List) ---
            List(selection: $templateSelection) {
                Section("Templates") {
                    if savedTemplates.isEmpty {
                         Text("No templates saved yet.").foregroundColor(.secondary)
                    } else {
                        ForEach(savedTemplates) { template in
                            Text(template.name)
                                .tag(template.id)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { loadTemplate(template) }
                                // ★★★ コンテキストメニューを追加 ★★★
                                .contextMenu {
                                    Button(role: .destructive) { // 赤文字の削除ボタン
                                        deleteSingleTemplate(template) // ID指定で削除
                                    } label: {
                                        Label("Delete Template", systemImage: "trash")
                                    }
                                }
                        }
                        // .onDelete はキーボード削除用 (削除してもOK)
                        .onDelete(perform: deleteTemplateByOffset)
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            .toolbar { // Sidebar Toolbar
                ToolbarItem(placement: .primaryAction) {
                    Button { showingSaveAlert = true } label: { Label("Save Sequence", systemImage: "square.and.arrow.down.on.square") }
                        .help("Save current sequence as template").disabled(sequence.isEmpty || isRunning || isWaitingToStart)
                }
            }

        } detail: {
            // --- 詳細ビュー ---
            VStack(spacing: 16) {
                // (1. Main Timer Display)
                VStack {
                    if isWaitingToStart {
                        Text("開始まで...").font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                        Text(formatTime(remainingTime)).font(.system(size: 80, weight: .thin, design: .rounded))
                    } else if let midInfo = idleDisplayInfo, scheduleMode == .end && canStartMidSequence && !isRunning {
                         Text(midInfo.name).font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                         Text(formatTime(midInfo.time)).font(.system(size: 80, weight: .thin, design: .rounded))
                    } else if isRunning || (!isRunning && !isWaitingToStart) {
                        let nameToShow = isRunning ? (sequence[safe: currentIndex]?.name ?? "完了！ 🎉") : (idleDisplayInfo?.name ?? (sequence.isEmpty ? "..." : "完了！ 🎉"))
                        let timeToShow = isRunning ? remainingTime : (idleDisplayInfo?.time ?? 0)
                        Text(nameToShow).font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                        let isCompleteDisplay = !isRunning && !isWaitingToStart && scheduleMode == .now && currentIndex >= sequence.count
                        if !isCompleteDisplay { Text(formatTime(timeToShow)).font(.system(size: 80, weight: .thin, design: .rounded)) }
                        else { Spacer().frame(height: 80 + 10) }
                    }
                }.frame(minHeight: 150)

                // (2. Control Area)
                HStack(spacing: 8) {
                    Button(buttonLabel) { handleStartButtonPressed() }
                        .font(.title2).frame(minWidth: 120).disabled(isRunning)

                    Picker("", selection: $scheduleMode) {
                        ForEach(ScheduleMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                    }
                    .pickerStyle(SegmentedPickerStyle()).fixedSize()
                    // ★ 修正: onChange 構文
                    .onChange(of: scheduleMode) { // oldValue is implicitly ignored
                        resetPickersToDefault()
                        idleDisplayInfo = calculateIdleDisplay()
                    }
                    .disabled(isRunning || isWaitingToStart)

                    if !isRunning && !isWaitingToStart { Spacer() }

                    if !isRunning && !isWaitingToStart {
                        Text(datePickerLabel)
                            .frame(minWidth: 60, alignment: .trailing).opacity(scheduleMode == .now ? 0.5 : 1.0)
                        Stepper("", onIncrement: {
                            if let newDate = Calendar.current.date(byAdding: .day, value: 1, to: targetTime) {
                                targetTime = newDate; validateAndCorrectTargetTime(); idleDisplayInfo = calculateIdleDisplay()
                            }
                        }, onDecrement: {
                            let today = startOfToday; if let newDate = Calendar.current.date(byAdding: .day, value: -1, to: targetTime) {
                                targetTime = (newDate < today) ? today : newDate; validateAndCorrectTargetTime(); idleDisplayInfo = calculateIdleDisplay()
                            }
                        })
                        .labelsHidden().frame(width: 30).disabled(scheduleMode == .now).opacity(scheduleMode == .now ? 0.5 : 1.0)
                        DatePicker("", selection: $targetTime, displayedComponents: [.hourAndMinute])
                            .datePickerStyle(.stepperField).labelsHidden().frame(width: 90)
                            // ★ 修正: onChange 構文 (時刻ピッカー)
                            .onChange(of: targetTime) { // oldValue is implicitly ignored
                                validateAndCorrectTargetTime()
                                idleDisplayInfo = calculateIdleDisplay()
                            }
                            .disabled(scheduleMode == .now).opacity(scheduleMode == .now ? 0.5 : 1.0)
                    } else if isRunning {
                            Spacer(); Button("リセット") { resetTimer(); updateProjectedEndTimes() }.font(.title2)
                    } else { // isWaitingToStart
                            Spacer(); Button("リセット") { resetTimer(); updateProjectedEndTimes() }.font(.title2).keyboardShortcut(.cancelAction)
                    }
                }
                .padding(.horizontal).frame(height: 40)

                // (3. Time Info Display)
                VStack(spacing: 10) {
                    HStack { Image(systemName: "clock.fill"); Text("現在時刻"); Spacer(); Text(formatDateTime(currentTime)).fontWeight(.bold) }
                    HStack { Image(systemName: "hourglass.bottomhalf.fill"); Text(itemEndTimeLabel); Spacer()
                        if canStartMidSequence && scheduleMode == .end && !isWaitingToStart && !isRunning, let mid = calculateMidSequenceStart() {
                             Text("\(mid.name) @").foregroundColor(.secondary); Text(formatDateTime(mid.itemEndTime)).fontWeight(.bold).foregroundColor(.orange)
                        } else if let time = itemEndTimeValue { Text(formatDateTime(time)).fontWeight(.bold).foregroundColor(itemEndTimeColor) }
                        else { Text("---").fontWeight(.bold).foregroundColor(.secondary) } }
                    HStack { Image(systemName: "flag.checkered.2.crossed"); Text(totalEndTimeLabel); Spacer()
                        if let time = totalEndTimeValue { Text(formatDateTime(time)).fontWeight(.bold).foregroundColor(.green) }
                        else { Text("---").fontWeight(.bold).foregroundColor(.secondary) } }
                }.padding().background(Color.gray.opacity(0.12)).cornerRadius(10).padding(.horizontal)

                // (4. Sequence List)
                List(selection: $selection) {
                    Section(currentSequenceHeader) {
                         ForEach(sequence) { item in
                             HStack {
                                 if !isWaitingToStart && isRunning && item.id == sequence[safe: currentIndex]?.id { Image(systemName: "arrow.right.circle.fill").foregroundColor(.blue) }
                                 if item.youtubeLink != nil { Image(systemName: "play.tv.fill").foregroundColor(.red) }
                                 Text(item.name); Spacer(); Text(formatTime(item.duration)).foregroundColor(.secondary)
                             }.tag(item.id).contentShape(Rectangle())
                             .onTapGesture(count: 2) { if isRunning && !isWaitingToStart { if let i = sequence.firstIndex(where: { $0.id == item.id }) { jumpToTimer(at: i) } } else if !isWaitingToStart { editingItem = item } }
                         }.onMove(perform: moveItem)
                     }
                 }
            } // End Main VStack
            .padding().navigationTitle("MyTimer")
            .toolbar { // Detail Toolbar
                 ToolbarItemGroup(placement: .primaryAction) {
                     Button { isShowingFileImporter = true } label: { Image(systemName: "square.and.arrow.down") }.help("Import sequence from CSV")
                     Button { isShowingAddSheet = true } label: { Image(systemName: "plus") }.help("Add new timer item")
                     Button { deleteSelectedItem() } label: { Image(systemName: "minus") }.help("Delete selected timer item").disabled(selection == nil)
                 }
            }
            // Sheets & Importer
            .sheet(isPresented: $isShowingAddSheet) {
                TimerEditView(item: nil) { (name, duration, link) in
                    let newItem = TimerSequenceItem(name: name, duration: duration, youtubeLink: link); sequence.append(newItem); loadedTemplateId = nil
                    if !isRunning && !isWaitingToStart { resetTimer(); updateProjectedEndTimes(); idleDisplayInfo = calculateIdleDisplay() }
                }
            }
            .sheet(item: $editingItem) { item in
                TimerEditView(item: item) { (newName, newDuration, newLink) in updateItem(id: item.id, newName: newName, newDuration: newDuration, newLink: newLink) }
            }
            .fileImporter(isPresented: $isShowingFileImporter, allowedContentTypes: [UTType.commaSeparatedText, UTType.plainText]) { result in
                switch result { case .success(let url): importCSV(from: url); case .failure(let error): print("Error importing file: \(error.localizedDescription)") }
            }
            // Alerts
            .alert("Save Template", isPresented: $showingSaveAlert) {
                 TextField("Template Name", text: $newTemplateName); Button("Save") { saveCurrentSequenceAsTemplate(name: newTemplateName); newTemplateName = "" }; Button("Cancel", role: .cancel) { newTemplateName = "" }
            } message: { Text("Enter a name for the current timer sequence.") }
            .alert("Duplicate Name", isPresented: $showingDuplicateNameAlert) { Button("OK", role: .cancel) { } }
                 message: { Text("A template with this name already exists. Please choose a different name.") }
            // Events
            .onReceive(timer) { newTime in
                 currentTime = newTime
                 if isWaitingToStart { guard let start = scheduledStartTime else { resetTimer(); return }
                     if currentTime >= start { isWaitingToStart = false; scheduledStartTime = nil; resetTimer(); toggleTimer() }
                     else { remainingTime = start.timeIntervalSince(currentTime); updateProjectedEndTimes() }
                 } else if isRunning { updateRunningTimerState(); updateProjectedEndTimes() }
                 else { updateProjectedEndTimes(); validateAndCorrectTargetTime(); idleDisplayInfo = calculateIdleDisplay() }
            }
            .onAppear { loadTemplatesFromAppStorage(); resetTimer(); updateProjectedEndTimes(); idleDisplayInfo = calculateIdleDisplay() }
        } // End NavigationSplitView
    } // End body


    // --- Helper Functions ---

    static func defaultTargetTime() -> Date {
        let now = Date(); var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        components.minute = (components.minute ?? 0) + 1; return Calendar.current.date(from: components) ?? now.addingTimeInterval(60)
    }

    // ★ Template Functions
    private func saveCurrentSequenceAsTemplate(name: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines); guard !trimmedName.isEmpty, !sequence.isEmpty else { return }
        if savedTemplates.contains(where: { $0.name.lowercased() == trimmedName.lowercased() }) { showingDuplicateNameAlert = true; return }
        let newTemplate = TimerTemplate(name: trimmedName, items: sequence); savedTemplates.append(newTemplate)
        savedTemplates.sort { $0.name < $1.name }; saveTemplatesToAppStorage()
    }
    private func loadTemplate(_ template: TimerTemplate) {
        guard !isRunning, !isWaitingToStart else { return }; sequence = template.items; loadedTemplateId = template.id; resetTimer()
        loadedTemplateId = template.id // Reset timer might clear it, set again
        updateProjectedEndTimes(); idleDisplayInfo = calculateIdleDisplay()
    }
    // ★ 修正: deleteTemplate(at:) -> deleteTemplateByOffset(at:) にリネーム (古い方)
    private func deleteTemplateByOffset(at offsets: IndexSet) {
        let idsToDelete = offsets.map { savedTemplates[$0].id }
        if let currentId = loadedTemplateId, idsToDelete.contains(currentId) { loadedTemplateId = nil }
        savedTemplates.remove(atOffsets: offsets); saveTemplatesToAppStorage()
    }
    // ★ 追加: deleteSingleTemplate (ID指定削除)
    private func deleteSingleTemplate(_ template: TimerTemplate) {
         if loadedTemplateId == template.id { loadedTemplateId = nil }
         savedTemplates.removeAll { $0.id == template.id }
         saveTemplatesToAppStorage()
    }
    private func saveTemplatesToAppStorage() {
        if let encoded = try? JSONEncoder().encode(savedTemplates) { templatesData = encoded } else { print("Failed to encode templates.") }
    }
    private func loadTemplatesFromAppStorage() {
        if let decoded = try? JSONDecoder().decode([TimerTemplate].self, from: templatesData) { savedTemplates = decoded.sorted { $0.name < $1.name } }
        else { savedTemplates = []; print("Failed to decode templates or none found.") }
    }

    // --- Other Helper Functions ---
    private func resetPickersToDefault() { targetTime = ContentView.defaultTargetTime() }
    private func handleStartButtonPressed() {
        idleDisplayInfo = nil
        if isWaitingToStart { resetTimer(); updateProjectedEndTimes() }
        else if isRunning { toggleTimer() }
        else { switch scheduleMode {
            case .now: resetTimer(); toggleTimer()
            case .start: validateAndCorrectTargetTime(); scheduleStart()
            case .end: validateAndCorrectTargetTime()
                if canStartMidSequence { let timeLeft = targetTime.timeIntervalSince(currentTime); let timeToSkip = totalSequenceDuration - timeLeft; let (index, remaining) = findMidpoint(skip: timeToSkip); currentIndex = index; remainingTime = remaining; toggleTimer() }
                else { scheduleStart() }
            }
        }
    }
    private func calculateIdleDisplay() -> (name: String, time: TimeInterval)? {
        guard !isRunning, !isWaitingToStart else { return nil }; switch scheduleMode {
        case .now: let name = sequence[safe: currentIndex]?.name ?? "..."; let time = sequence[safe: currentIndex]?.duration ?? 0; return (name, time)
        case .start: if targetTime > currentTime { return ("開始まで...", targetTime.timeIntervalSince(currentTime)) } else { let name = sequence.first?.name ?? "..."; let time = sequence.first?.duration ?? 0; return (name, time) }
        case .end: if let calculatedStart = calculatedScheduledStartTime, calculatedStart > currentTime { return ("開始まで...", calculatedStart.timeIntervalSince(currentTime)) }
            else if canStartMidSequence { let timeLeft = targetTime.timeIntervalSince(currentTime); let timeToSkip = totalSequenceDuration - timeLeft; let (index, remaining) = findMidpoint(skip: timeToSkip); if index < sequence.count { return ("\(sequence[index].name) 残り...", remaining) } else { return ("完了！ 🎉", 0) } }
            else { return ("完了！ 🎉", 0) }
        }
    }
    private func calculateProjectedEndTime() -> Date? {
        if isWaitingToStart, let start = scheduledStartTime { return start.addingTimeInterval(totalSequenceDuration) }
        else if isRunning, let itemEnd = currentItemEndTime { return itemEnd.addingTimeInterval(totalRemainingTimeWhileRunning - remainingTime) }
        else if !isRunning && scheduleMode == .start { return targetTime.addingTimeInterval(totalSequenceDuration) }
        else if !isRunning && scheduleMode == .end { return targetTime }
        else if !isRunning && scheduleMode == .now && !sequence.isEmpty && currentIndex < sequence.count { return currentTime.addingTimeInterval(totalSequenceDuration) }
        else { return nil }
    }
    private func calculateProjectedItemEndTime() -> Date? {
        guard !isRunning, !isWaitingToStart, scheduleMode == .now, !sequence.isEmpty, currentIndex < sequence.count else { return nil }
        let firstItemDuration = sequence.first?.duration ?? 0; return currentTime.addingTimeInterval(firstItemDuration)
    }
    private func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter(); if showYear { formatter.dateFormat = "yyyy/MM/dd HH:mm:ss" } else { formatter.dateFormat = "MM/dd HH:mm:ss" }; return formatter.string(from: date)
    }
    private func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter(); let isSameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
        if isSameYear { formatter.dateFormat = "MM/dd" } else { formatter.dateFormat = "yyyy/MM/dd" }; return formatter.string(from: date)
    }
    private func validateAndCorrectTargetTime() {
            // Calculate the minimum valid time (today + 1 min) based on the CURRENT time
            let minValidOverallTime = minimumValidTime
            // Calculate the start of today based on the CURRENT time
            let todayStart = startOfToday

            // ★ Check 1: Is the targetTime's date before today?
            if Calendar.current.startOfDay(for: targetTime) < todayStart {
                // If the date is in the past, reset targetTime completely to the minimum valid time
                targetTime = minValidOverallTime
            }
            // ★ Check 2: If the date is today, is the time too early?
            else if Calendar.current.isDate(targetTime, inSameDayAs: minValidOverallTime) {
                if targetTime < minValidOverallTime {
                    // If the time is too early today, set it to the minimum valid time
                    targetTime = minValidOverallTime
                }
            }
            // If the date is tomorrow or later, any time is valid, so no correction needed for time component.
        }
    private func scheduleStart() {
        guard !sequence.isEmpty else { return }; let now = Date()
        if scheduleMode == .start { guard targetTime > now else { resetTimer(); toggleTimer(); return }; scheduledStartTime = targetTime }
        else { guard let calculatedStart = calculatedScheduledStartTime, calculatedStart > now else { resetTimer(); toggleTimer(); return }; scheduledStartTime = calculatedStart }
        isWaitingToStart = true; isRunning = false; currentIndex = 0; remainingTime = scheduledStartTime?.timeIntervalSince(now) ?? 0; updateProjectedEndTimes()
    }
    private func findMidpoint(skip timeToSkip: TimeInterval) -> (index: Int, remaining: TimeInterval) {
        var elapsed: TimeInterval = 0; for (i, item) in sequence.enumerated() { let itemEndTime = elapsed + item.duration
            if timeToSkip < itemEndTime { let elapsedInItem = timeToSkip - elapsed; let remainingInItem = item.duration - elapsedInItem; return (i, remainingInItem) }
            elapsed = itemEndTime }; return (sequence.count, 0)
    }
    private func openVideoInBrowser(urlString: String?) {
        guard var urlStr = urlString, !urlStr.isEmpty else { return }
        if let range = urlStr.range(of: "&autoplay=") ?? urlStr.range(of: "?autoplay=") { urlStr.removeSubrange(range.lowerBound..<urlStr.endIndex) }
        else if let range = urlStr.range(of: "autoplay=") { if let qRange = urlStr.range(of: "?"), range.lowerBound == qRange.upperBound { urlStr.removeSubrange(qRange.lowerBound..<urlStr.endIndex) } }
        if urlStr.contains("?") { urlStr += "&autoplay=0" } else { urlStr += "?autoplay=0" }
        guard let url = URL(string: urlStr) else { print("Invalid URL: \(urlStr)"); return }; NSWorkspace.shared.open(url)
    }
    private func jumpToTimer(at index: Int) {
        guard index < sequence.count else { return }; currentIndex = index; remainingTime = sequence[index].duration
        if isRunning { let now = Date(); currentItemEndTime = now.addingTimeInterval(remainingTime); if let link = sequence[safe: index]?.youtubeLink { openVideoInBrowser(urlString: link) } }
        updateProjectedEndTimes()
    }
    private func updateProjectedEndTimes() {
        let baseTime = currentTime; guard !sequence.isEmpty else { currentItemEndTime = nil; totalSequenceEndTime = nil; return }
        if isWaitingToStart, let start = scheduledStartTime { currentItemEndTime = start; totalSequenceEndTime = start.addingTimeInterval(totalSequenceDuration) }
        else if isRunning { guard currentIndex < sequence.count else { currentItemEndTime = nil; return }
              if let itemEnd = self.currentItemEndTime { totalSequenceEndTime = itemEnd.addingTimeInterval(totalRemainingTimeWhileRunning - remainingTime) }
              else { totalSequenceEndTime = baseTime.addingTimeInterval(totalRemainingTimeWhileRunning) } }
        else if !isWaitingToStart && scheduleMode == .now { guard currentIndex < sequence.count else { currentItemEndTime = nil; totalSequenceEndTime = nil; return }
             currentItemEndTime = baseTime.addingTimeInterval(sequence[currentIndex].duration); totalSequenceEndTime = baseTime.addingTimeInterval(totalSequenceDuration) }
        else if !isWaitingToStart && scheduleMode == .start { currentItemEndTime = targetTime; totalSequenceEndTime = targetTime.addingTimeInterval(totalSequenceDuration) }
        else if !isWaitingToStart && scheduleMode == .end { if let calculatedStart = calculatedScheduledStartTime, calculatedStart > baseTime { currentItemEndTime = calculatedStart }
             else if let midStartInfo = calculateMidSequenceStart() { currentItemEndTime = midStartInfo.itemEndTime } else { currentItemEndTime = nil }; totalSequenceEndTime = targetTime }
        else { currentItemEndTime = nil; totalSequenceEndTime = nil }
    }
    private func importCSV(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }; defer { url.stopAccessingSecurityScopedResource() }
        do { let content = try String(contentsOf: url, encoding: .utf8); let newSeq = parseCSV(content: content)
            if !newSeq.isEmpty { DispatchQueue.main.async { self.sequence = newSeq; self.loadedTemplateId = nil; self.resetTimer(); self.updateProjectedEndTimes() } }
        } catch { print("Failed to read file: \(error.localizedDescription)") }
    }
    private func parseCSV(content: String) -> [TimerSequenceItem] {
        var items: [TimerSequenceItem] = []; let lines = content.components(separatedBy: .newlines)
        for line in lines { if line.isEmpty { continue }; let cleaned = line.replacingOccurrences(of: "\"", with: "")
            let cols = cleaned.split(separator: ",").map { String($0.trimmingCharacters(in: .whitespacesAndNewlines)) }; guard cols.count >= 2 else { continue }
            let name = cols[0]; let durationStr = cols[1]; let link: String? = (cols.count >= 3 && !cols[2].isEmpty) ? cols[2] : nil
            if let duration = TimeInterval(durationStr) { items.append(TimerSequenceItem(name: name, duration: duration, youtubeLink: link)) } }
        return items
    }
    private func moveItem(from source: IndexSet, to destination: Int) {
        sequence.move(fromOffsets: source, toOffset: destination); loadedTemplateId = nil; resetTimer(); updateProjectedEndTimes()
    }
    private func updateItem(id: UUID, newName: String, newDuration: TimeInterval, newLink: String?) {
        if let index = sequence.firstIndex(where: { $0.id == id }) {
            sequence[index] = TimerSequenceItem(id: id, name: newName, duration: newDuration, youtubeLink: newLink); loadedTemplateId = nil
            resetTimer(); updateProjectedEndTimes(); idleDisplayInfo = calculateIdleDisplay()
        }
    }
    private func deleteSelectedItem() {
        guard let selectedID = selection else { return }
        if let indexToRemove = sequence.firstIndex(where: { $0.id == selectedID }) {
            sequence.remove(at: indexToRemove); selection = nil; loadedTemplateId = nil; resetTimer(); updateProjectedEndTimes()
        }
    }
    private func resetTimer() {
        isRunning = false; isWaitingToStart = false; scheduledStartTime = nil; currentIndex = 0; remainingTime = sequence.first?.duration ?? 0
        if !isRunning && !isWaitingToStart && scheduleMode == .now { loadedTemplateId = nil } // True reset only
        resetPickersToDefault(); idleDisplayInfo = calculateIdleDisplay()
    }
    private func updateRunningTimerState() {
        guard isRunning else { return }; guard var targetEndTime = currentItemEndTime else { resetTimer(); updateProjectedEndTimes(); return }
        var didAdvance = false
        while currentTime > targetEndTime { let nextIndex = currentIndex + 1
            if nextIndex < sequence.count { let duration = sequence[nextIndex].duration; let newTarget = targetEndTime.addingTimeInterval(duration); currentIndex = nextIndex; targetEndTime = newTarget; self.currentItemEndTime = newTarget; didAdvance = true }
            else { resetTimer(); updateProjectedEndTimes(); return }
        }
        self.remainingTime = max(0, targetEndTime.timeIntervalSince(currentTime))
        if didAdvance { let fullDuration = sequence[safe: currentIndex]?.duration ?? 0
            if (fullDuration - self.remainingTime) < 2.0 { if let link = sequence[safe: currentIndex]?.youtubeLink { openVideoInBrowser(urlString: link) } }
            else { print("Sleep wake detected. Skipping video: \(sequence[safe: currentIndex]?.name ?? "")") }
        }
    }
    private func toggleTimer() {
        guard !isWaitingToStart else { return }; if sequence.isEmpty { isRunning = false; return }
        if !isRunning && currentIndex >= sequence.count { resetTimer() } else { isRunning.toggle() }
        idleDisplayInfo = nil
        if isRunning { let now = Date(); self.currentItemEndTime = now.addingTimeInterval(remainingTime)
            if let item = sequence[safe: currentIndex], let link = item.youtubeLink, remainingTime >= item.duration - 1.0 { openVideoInBrowser(urlString: link) }
        }
        updateProjectedEndTimes()
    }
    private func formatTime(_ time: TimeInterval) -> String {
        let totalSeconds = Int(max(0, time)); let hours = totalSeconds / 3600; let minutes = (totalSeconds % 3600) / 60; let seconds = totalSeconds % 60
        if hours > 0 { return String(format: "%02d:%02d:%02d", hours, minutes, seconds) } else { return String(format: "%02d:%02d", minutes, seconds) }
    }
     private func calculateMidSequenceStart() -> (index: Int, name: String, itemEndTime: Date)? {
          guard scheduleMode == .end, let calculatedStart = calculatedScheduledStartTime, calculatedStart <= currentTime else { return nil }
          let now = currentTime; let timeLeft = targetTime.timeIntervalSince(now); guard timeLeft > 0 else { return nil }
          let timeToSkip = totalSequenceDuration - timeLeft; let (index, remaining) = findMidpoint(skip: timeToSkip); guard index < sequence.count else { return nil }
          let itemName = sequence[index].name; let itemEndTime = now.addingTimeInterval(remaining); return (index, itemName, itemEndTime)
     }

}

// MARK: - Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
