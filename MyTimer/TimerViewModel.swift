import SwiftUI
import Combine
import AppKit
<<<<<<< HEAD
=======
import AVFoundation
>>>>>>> 1c9df64 (feature: mini-window)

// ScheduleMode と TimerSequenceItem, TimerTemplate の定義は別ファイルにある前提

@MainActor // UI更新をメインスレッドで行うことを保証
class TimerViewModel: ObservableObject {
<<<<<<< HEAD
=======
    
    // --- Sound Player ---
    private var audioPlayer: AVAudioPlayer?
>>>>>>> 1c9df64 (feature: mini-window)

    // --- Published Properties ---
    @Published var sequence: [TimerSequenceItem] = [
        TimerSequenceItem(name: "Default Item 1", duration: 10),
        TimerSequenceItem(name: "Default Item 2", duration: 20)
    ] {
        didSet {
             if !isRunning && !isWaitingToStart {
                 // ★ self. を追加
                 self.idleDisplayInfo = self.calculateIdleDisplay()
                 self.updateProjectedEndTimes()
             }
        }
    }
    @Published var currentIndex: Int = 0
    @Published var remainingTime: TimeInterval = 0
    @Published var isRunning: Bool = false
    @Published var currentTime: Date = Date()
    @Published var currentItemEndTime: Date? = nil
    @Published var totalSequenceEndTime: Date? = nil
    @Published var scheduleMode: ScheduleMode = .now {
         didSet {
              // ★ self. を追加
              self.resetPickersToDefault()
              self.idleDisplayInfo = self.calculateIdleDisplay()
              // updateProjectedEndTimes() は idleDisplayInfo 計算時に呼ばれるので不要かも
              self.updateProjectedEndTimes()
         }
    }
    @Published var targetTime: Date = TimerViewModel.defaultTargetTime()
    @Published var isWaitingToStart: Bool = false
    @Published var scheduledStartTime: Date? = nil
    @Published var idleDisplayInfo: (name: String, time: TimeInterval)? = nil
    @Published var loadedTemplateId: UUID? = nil

    // --- Template State ---
    @AppStorage("timerTemplates") private var templatesData: Data = Data()
    @Published var savedTemplates: [TimerTemplate] = []
    @Published var showingSaveAlert = false
    @Published var newTemplateName: String = ""
    @Published var showingDuplicateNameAlert = false

    // --- Internal State ---
    private var timerCancellable: AnyCancellable?

    // --- Initializer ---
    init() {
        loadTemplatesFromAppStorage() // self 不要 (init内)
        currentIndex = 0
        remainingTime = sequence.first?.duration ?? 0
        idleDisplayInfo = calculateIdleDisplay() // self 不要 (init内)
        updateProjectedEndTimes() // self 不要 (init内)
        startSecondTimer()        // self 不要 (init内)
    }

    // --- Computed Properties for Display ---

    var menuBarTitle: String {
        let name: String
        let timeStr: String

        if isWaitingToStart {
            name = "開始まで"
            timeStr = formatTime(remainingTime) // ★ self. を追加 (より安全) -> formatTime はインスタンスメソッドなので必要
        } else if isRunning {
            name = sequence[safe: currentIndex]?.name ?? "完了"
            timeStr = formatTime(remainingTime) // ★ self. を追加
        } else if let idleInfo = idleDisplayInfo {
             name = idleInfo.name
             timeStr = formatTime(idleInfo.time) // ★ self. を追加
             if name == "完了！ 🎉" { return "✓" }

        } else {
            // フォールバック
            name = sequence.first?.name ?? "No Timer"
            timeStr = formatTime(sequence.first?.duration ?? 0) // ★ self. を追加
        }

        let shortName = name.count > 10 ? String(name.prefix(8)) + "…" : name
        return "\(shortName): \(timeStr)"
    }
    
    var totalSequenceDuration: TimeInterval { sequence.reduce(0) { $0 + $1.duration } }
    var totalRemainingTimeWhileRunning: TimeInterval {
        guard !sequence.isEmpty, currentIndex < sequence.count else { return 0 }
        var total = remainingTime; let nextIndex = currentIndex + 1
        if nextIndex < sequence.count { for i in nextIndex..<sequence.count { total += sequence[i].duration } }
        return total
    }
    var startOfToday: Date { Calendar.current.startOfDay(for: Date()) }
    var minimumValidTime: Date { TimerViewModel.defaultTargetTime() } // Static func
    var dayOffset: Int { Calendar.current.dateComponents([.day], from: startOfToday, to: Calendar.current.startOfDay(for: targetTime)).day ?? 0 }
    var showYear: Bool {
        guard let endTime = calculateProjectedEndTime() else { return false } // ★ self. 不要 (computed property内)
        return Calendar.current.component(.year, from: currentTime) != Calendar.current.component(.year, from: endTime)
    }
    var calculatedScheduledStartTime: Date? { scheduleMode == .end ? targetTime.addingTimeInterval(-totalSequenceDuration) : nil }
    var canStartMidSequence: Bool {
        guard scheduleMode == .end, let start = calculatedScheduledStartTime, start <= currentTime else { return false }
        return targetTime.timeIntervalSince(currentTime) > 0
    }


    // --- Timer Logic Functions ---

    private func startSecondTimer() {
        timerCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] newTime in
                guard let self = self else { return } // クロージャ内では self が必須
                self.currentTime = newTime

                if self.isWaitingToStart {
                    guard let start = self.scheduledStartTime else { self.resetTimer(); return }
                    if self.currentTime >= start {
                        self.isWaitingToStart = false; self.scheduledStartTime = nil
                        self.resetTimerInternal(clearLoadedId: true)
                        self.toggleTimer()
                    } else {
                        self.remainingTime = start.timeIntervalSince(self.currentTime)
                        self.updateProjectedEndTimes()
                    }
                } else if self.isRunning {
                    self.updateRunningTimerState()
                    self.updateProjectedEndTimes()
                } else {
                    self.updateProjectedEndTimes()
                    self.validateAndCorrectTargetTime()
                    self.idleDisplayInfo = self.calculateIdleDisplay()
                }
            }
    }

    func handleStartButtonPressed() {
        idleDisplayInfo = nil
        if isWaitingToStart { resetTimer() } // ★ self. 不要 (インスタンスメソッド呼び出し) -> resetTimer()
        else if isRunning { toggleTimer() } // ★ self. 不要 -> toggleTimer()
        else {
            switch scheduleMode {
            case .now: resetTimer(); toggleTimer() // ★ self. 不要
            case .start: validateAndCorrectTargetTime(); scheduleStart() // ★ self. 不要
            case .end:
                validateAndCorrectTargetTime() // ★ self. 不要
                if canStartMidSequence { // ★ self. 不要
                    let timeLeft = targetTime.timeIntervalSince(currentTime); let timeToSkip = totalSequenceDuration - timeLeft // ★ self 不要
                    let (index, remaining) = findMidpoint(skip: timeToSkip) // ★ self. 不要
                    currentIndex = index; remainingTime = remaining
                    toggleTimer() // ★ self. 不要
                } else { scheduleStart() } // ★ self. 不要
            }
        }
    }

    func toggleTimer() {
        guard !isWaitingToStart else { return }
        if sequence.isEmpty { isRunning = false; return }
        if !isRunning && currentIndex >= sequence.count { resetTimerInternal(clearLoadedId: true) } // ★ self. 不要
        else { isRunning.toggle() }
        idleDisplayInfo = nil

        if isRunning {
            let now = Date(); self.currentItemEndTime = now.addingTimeInterval(remainingTime)
            // ★ self. を sequence と currentIndex に追加
            if let item = self.sequence[safe: self.currentIndex], let link = item.youtubeLink, remainingTime >= item.duration - 1.0 {
                openVideoInBrowser(urlString: link) // ★ self. 不要
             }
        }
        updateProjectedEndTimes() // ★ self. 不要
    }

    func resetTimer() {
         resetTimerInternal(clearLoadedId: true) // ★ self. 不要
         updateProjectedEndTimes() // ★ self. 不要
    }

    private func resetTimerInternal(clearLoadedId: Bool) {
         isRunning = false; isWaitingToStart = false; scheduledStartTime = nil
         currentIndex = 0; remainingTime = sequence.first?.duration ?? 0
         if clearLoadedId { loadedTemplateId = nil }
         resetPickersToDefault(); // ★ self. 不要
         idleDisplayInfo = calculateIdleDisplay() // ★ self. 不要
    }

    private func scheduleStart() {
        guard !sequence.isEmpty else { return }
        let now = Date()
        if scheduleMode == .start { guard targetTime > now else { resetTimer(); toggleTimer(); return }; scheduledStartTime = targetTime } // ★ self. 不要
        else { guard let calculatedStart = calculatedScheduledStartTime, calculatedStart > now else { resetTimer(); toggleTimer(); return }; scheduledStartTime = calculatedStart } // ★ self. 不要
        isWaitingToStart = true; isRunning = false; currentIndex = 0
        remainingTime = scheduledStartTime?.timeIntervalSince(now) ?? 0
        updateProjectedEndTimes() // ★ self. 不要
    }

    private func updateRunningTimerState() {
        guard isRunning else { return }; guard var targetEndTime = currentItemEndTime else { resetTimer(); return } // ★ self. 不要
        var didAdvance = false
<<<<<<< HEAD
        while currentTime > targetEndTime { let nextIndex = currentIndex + 1
            if nextIndex < sequence.count { let duration = sequence[nextIndex].duration; let newTarget = targetEndTime.addingTimeInterval(duration); currentIndex = nextIndex; targetEndTime = newTarget; self.currentItemEndTime = newTarget; didAdvance = true }
            else { resetTimerInternal(clearLoadedId: true); updateProjectedEndTimes(); return } // ★ self. 不要
=======
        while currentTime > targetEndTime { 
            // タイマーが終了したので音を鳴らす
            playTimerSound()
            
            let nextIndex = currentIndex + 1
            if nextIndex < sequence.count { 
                let duration = sequence[nextIndex].duration
                let newTarget = targetEndTime.addingTimeInterval(duration)
                currentIndex = nextIndex
                targetEndTime = newTarget
                self.currentItemEndTime = newTarget
                didAdvance = true
            }
            else { 
                // 全てのタイマーが終了したので音を鳴らす
                playTimerSound()
                resetTimerInternal(clearLoadedId: true)
                updateProjectedEndTimes()
                return
            }
>>>>>>> 1c9df64 (feature: mini-window)
        }
        self.remainingTime = max(0, targetEndTime.timeIntervalSince(currentTime))
        if didAdvance { let fullDuration = sequence[safe: currentIndex]?.duration ?? 0 // ★ self 不要
            if (fullDuration - self.remainingTime) < 2.0 { if let link = sequence[safe: currentIndex]?.youtubeLink { openVideoInBrowser(urlString: link) } } // ★ self 不要
            else { print("Sleep wake. Skipping video: \(sequence[safe: currentIndex]?.name ?? "")") } // ★ self 不要
        }
    }

    func jumpToTimer(at index: Int) {
        guard index < sequence.count else { return }; currentIndex = index; remainingTime = sequence[index].duration
        if isRunning { let now = Date(); currentItemEndTime = now.addingTimeInterval(remainingTime); if let link = sequence[safe: index]?.youtubeLink { openVideoInBrowser(urlString: link) } } // ★ self 不要
        updateProjectedEndTimes() // ★ self. 不要
        idleDisplayInfo = calculateIdleDisplay() // ★ self. 不要
    }

    // --- Template Functions ---
    func saveCurrentSequenceAsTemplate(name: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines); guard !trimmedName.isEmpty, !sequence.isEmpty else { return }
        if savedTemplates.contains(where: { $0.name.lowercased() == trimmedName.lowercased() }) { showingDuplicateNameAlert = true; return }
        let newTemplate = TimerTemplate(name: trimmedName, items: sequence); savedTemplates.append(newTemplate)
        savedTemplates.sort { $0.name < $1.name }; saveTemplatesToAppStorage() // ★ self. 不要
    }

    func loadTemplate(_ template: TimerTemplate) {
        guard !isRunning, !isWaitingToStart else { return }
        sequence = template.items; loadedTemplateId = template.id
        resetTimerInternal(clearLoadedId: false) // ★ self. 不要
        loadedTemplateId = template.id
        updateProjectedEndTimes(); // ★ self. 不要
        idleDisplayInfo = calculateIdleDisplay() // ★ self. 不要
    }

    func deleteTemplateByOffset(at offsets: IndexSet) {
        let idsToDelete = offsets.map { savedTemplates[$0].id }
        if let currentId = loadedTemplateId, idsToDelete.contains(currentId) { loadedTemplateId = nil }
        savedTemplates.remove(atOffsets: offsets); saveTemplatesToAppStorage() // ★ self. 不要
    }

    func deleteSingleTemplate(_ template: TimerTemplate) {
         if loadedTemplateId == template.id { loadedTemplateId = nil }
         savedTemplates.removeAll { $0.id == template.id }; saveTemplatesToAppStorage() // ★ self. 不要
    }

    // --- Persistence ---
    private func saveTemplatesToAppStorage() {
        if let encoded = try? JSONEncoder().encode(savedTemplates) { templatesData = encoded } else { print("Failed to encode templates.") }
    }
    private func loadTemplatesFromAppStorage() {
        if let decoded = try? JSONDecoder().decode([TimerTemplate].self, from: templatesData) { savedTemplates = decoded.sorted { $0.name < $1.name } }
        else { savedTemplates = []; print("Failed to decode or none found.") }
    }

    // --- Sequence Modification ---
    func addSequenceItem(name: String, duration: TimeInterval, link: String?) {
         let newItem = TimerSequenceItem(name: name, duration: duration, youtubeLink: link); sequence.append(newItem); loadedTemplateId = nil
         if !isRunning && !isWaitingToStart { resetTimerInternal(clearLoadedId: true); updateProjectedEndTimes() } // ★ self. 不要
    }
    func updateSequenceItem(id: UUID, newName: String, newDuration: TimeInterval, newLink: String?) {
         if let index = sequence.firstIndex(where: { $0.id == id }) {
             sequence[index] = TimerSequenceItem(id: id, name: newName, duration: newDuration, youtubeLink: newLink); loadedTemplateId = nil
             resetTimerInternal(clearLoadedId: true); updateProjectedEndTimes() // ★ self. 不要
         }
    }
    func deleteSequenceItem(selection: UUID?) {
         guard let selectedID = selection else { return }
         if let indexToRemove = sequence.firstIndex(where: { $0.id == selectedID }) {
             sequence.remove(at: indexToRemove); loadedTemplateId = nil
             resetTimerInternal(clearLoadedId: true); updateProjectedEndTimes() // ★ self. 不要
         }
    }
    func moveSequenceItem(from source: IndexSet, to destination: Int) {
         sequence.move(fromOffsets: source, toOffset: destination); loadedTemplateId = nil
         resetTimerInternal(clearLoadedId: true); updateProjectedEndTimes() // ★ self. 不要
    }
    func importSequence(newSeq: [TimerSequenceItem]) {
         sequence = newSeq; loadedTemplateId = nil
         resetTimerInternal(clearLoadedId: true); updateProjectedEndTimes() // ★ self. 不要
    }


    // --- Other Helpers ---
    func updateProjectedEndTimes() {
        // この関数は onReceive 内で currentTime が更新された後に呼ばれる
        let baseTime = self.currentTime // self を使用

        guard !self.sequence.isEmpty else { // self を使用
            self.currentItemEndTime = nil; self.totalSequenceEndTime = nil; return
        }

        // 実行中 or アイドル時の予測計算
        if self.isRunning || (!self.isWaitingToStart && self.scheduleMode == .now) { // self を使用
                guard self.currentIndex < self.sequence.count else { // self を使用
                    // 実行中に完了した場合
                    self.currentItemEndTime = nil
                    // totalSequenceEndTime は直前の値を保持 (または nil にする)
                    // self.totalSequenceEndTime = nil // 完了したら nil にする場合はこちら
                    return
                }
                // self.currentItemEndTime は updateRunningTimerState または toggleTimer で設定される
                if let itemEnd = self.currentItemEndTime { // self を使用
                    self.totalSequenceEndTime = itemEnd.addingTimeInterval(self.totalRemainingTimeWhileRunning - self.remainingTime) // self を使用
                } else { // Fallback (実行開始直後など)
                    self.totalSequenceEndTime = baseTime.addingTimeInterval(self.totalRemainingTimeWhileRunning) // self を使用
                }
        }
        // 予約待機中 or アイドル時の予約モードの予測計算
        else if self.isWaitingToStart, let start = self.scheduledStartTime { // self を使用
                self.currentItemEndTime = start
                self.totalSequenceEndTime = start.addingTimeInterval(self.totalSequenceDuration) // self を使用
        }
        else if !self.isWaitingToStart && self.scheduleMode == .start { // self を使用
                self.currentItemEndTime = self.targetTime // self を使用
                self.totalSequenceEndTime = self.targetTime.addingTimeInterval(self.totalSequenceDuration) // self を使用
        }
        else if !self.isWaitingToStart && self.scheduleMode == .end { // self を使用
                if let calculatedStart = self.calculatedScheduledStartTime, calculatedStart > baseTime { // self を使用
                    self.currentItemEndTime = calculatedStart
                } else if let midStartInfo = self.calculateMidSequenceStart() { // self を使用
                    self.currentItemEndTime = midStartInfo.itemEndTime
                } else {
                    self.currentItemEndTime = nil
                }
                self.totalSequenceEndTime = self.targetTime // self を使用
        }
        else {
            self.currentItemEndTime = nil; self.totalSequenceEndTime = nil
        }
    }
    static func defaultTargetTime() -> Date {
        let now = Date(); var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: now)
        components.minute = (components.minute ?? 0) + 1; return Calendar.current.date(from: components) ?? now.addingTimeInterval(60)
    }
    func resetPickersToDefault() { targetTime = TimerViewModel.defaultTargetTime() }

    func calculateIdleDisplay() -> (name: String, time: TimeInterval)? {
        guard !isRunning, !isWaitingToStart else { return nil }; switch scheduleMode {
        case .now: let name = sequence.first?.name ?? "..."; let time = sequence.first?.duration ?? 0; return (name, time) // ★ self 不要
        case .start: if targetTime > currentTime { return ("開始まで...", targetTime.timeIntervalSince(currentTime)) } else { let name = sequence.first?.name ?? "..."; let time = sequence.first?.duration ?? 0; return (name, time) } // ★ self 不要
        case .end: if let calculatedStart = calculatedScheduledStartTime, calculatedStart > currentTime { return ("開始まで...", calculatedStart.timeIntervalSince(currentTime)) } else if canStartMidSequence { let timeLeft = targetTime.timeIntervalSince(currentTime); let timeToSkip = totalSequenceDuration - timeLeft; let (index, remaining) = findMidpoint(skip: timeToSkip); if index < sequence.count { return ("\(sequence[index].name) 残り...", remaining) } else { return ("完了！ 🎉", 0) } } else { return ("完了！ 🎉", 0) } // ★ self 不要
        }
    }
    func calculateProjectedEndTime() -> Date? {
        if isWaitingToStart, let start = scheduledStartTime { return start.addingTimeInterval(totalSequenceDuration) } // ★ self 不要
        else if isRunning, let itemEnd = currentItemEndTime { return itemEnd.addingTimeInterval(totalRemainingTimeWhileRunning - remainingTime) } // ★ self 不要
        else if !isRunning && scheduleMode == .start { return targetTime.addingTimeInterval(totalSequenceDuration) } // ★ self 不要
        else if !isRunning && scheduleMode == .end { return targetTime } // ★ self 不要
        else if !isRunning && scheduleMode == .now && !sequence.isEmpty { return currentTime.addingTimeInterval(totalSequenceDuration) } // ★ Use full duration, self 不要
        else { return nil }
    }
    func calculateProjectedItemEndTime() -> Date? {
        guard !isRunning, !isWaitingToStart, scheduleMode == .now, !sequence.isEmpty else { return nil } // ★ self 不要
        let firstItemDuration = sequence.first?.duration ?? 0; return currentTime.addingTimeInterval(firstItemDuration) // ★ self 不要
    }
    func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter(); if showYear { formatter.dateFormat = "yyyy/MM/dd HH:mm:ss" } else { formatter.dateFormat = "MM/dd HH:mm:ss" }; return formatter.string(from: date) // ★ self 不要
    }
    func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter(); let isSameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
        if isSameYear { formatter.dateFormat = "MM/dd" } else { formatter.dateFormat = "yyyy/MM/dd" }; return formatter.string(from: date)
    }
    func validateAndCorrectTargetTime() {
        let minTime = minimumValidTime; if targetTime < minTime { var targetComp = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: targetTime); let minComp = Calendar.current.dateComponents([.hour, .minute], from: minTime); if Calendar.current.isDate(targetTime, inSameDayAs: minTime) { targetComp.hour = minComp.hour; targetComp.minute = minComp.minute; if let corrected = Calendar.current.date(from: targetComp) { if targetTime != corrected { targetTime = corrected } } else { if targetTime != minTime { targetTime = minTime } } } } // ★ self 不要
    }
    func findMidpoint(skip timeToSkip: TimeInterval) -> (index: Int, remaining: TimeInterval) {
        var elapsed: TimeInterval = 0; for (i, item) in sequence.enumerated() { let itemEndTime = elapsed + item.duration; if timeToSkip < itemEndTime { let elapsedInItem = timeToSkip - elapsed; let remainingInItem = item.duration - elapsedInItem; return (i, remainingInItem) }; elapsed = itemEndTime }; return (sequence.count, 0) // ★ self 不要
    }
    func openVideoInBrowser(urlString: String?) {
        guard var urlStr = urlString, !urlStr.isEmpty else { return }; if let range = urlStr.range(of: "&autoplay=") ?? urlStr.range(of: "?autoplay=") { urlStr.removeSubrange(range.lowerBound..<urlStr.endIndex) } else if let range = urlStr.range(of: "autoplay=") { if let qRange = urlStr.range(of: "?"), range.lowerBound == qRange.upperBound { urlStr.removeSubrange(qRange.lowerBound..<urlStr.endIndex) } }; if urlStr.contains("?") { urlStr += "&autoplay=0" } else { urlStr += "?autoplay=0" }; guard let url = URL(string: urlStr) else { return }; NSWorkspace.shared.open(url)
    }
    func formatTime(_ time: TimeInterval) -> String {
        let totalSeconds = Int(max(0, time)); let hours = totalSeconds / 3600; let minutes = (totalSeconds % 3600) / 60; let seconds = totalSeconds % 60
        if hours > 0 { return String(format: "%02d:%02d:%02d", hours, minutes, seconds) } else { return String(format: "%02d:%02d", minutes, seconds) }
    }
     func calculateMidSequenceStart() -> (index: Int, name: String, itemEndTime: Date)? {
          guard scheduleMode == .end, let calculatedStart = calculatedScheduledStartTime, calculatedStart <= currentTime else { return nil }; let now = currentTime; let timeLeft = targetTime.timeIntervalSince(now); guard timeLeft > 0 else { return nil }; let timeToSkip = totalSequenceDuration - timeLeft; let (index, remaining) = findMidpoint(skip: timeToSkip); guard index < sequence.count else { return nil }; let itemName = sequence[index].name; let itemEndTime = now.addingTimeInterval(remaining); return (index, itemName, itemEndTime) // ★ self 不要
     }
     
     // --- Sound Functions ---
     private func playTimerSound() {
         // バンドル内の Submerge 音源を優先して再生
         // 例: Submerge.aiff または Submerge.caf を Copy Bundle Resources に追加しておくこと
         let candidates: [(name: String, ext: String)] = [
             ("itemget", "aiff"),
             ("itemget", "caf"),
             ("itemget", "wav"),
             ("itemget", "mp3")
         ]
         
         var played = false
         for (name, ext) in candidates {
             if let url = Bundle.main.url(forResource: name, withExtension: ext) {
                 do {
                     // 同時再生の必要がなければ単一インスタンスを再利用
                     self.audioPlayer = try AVAudioPlayer(contentsOf: url)
                     self.audioPlayer?.prepareToPlay()
                     self.audioPlayer?.play()
                     played = true
                     break
                 } catch {
                     print("Failed to init AVAudioPlayer for \(name).\(ext): \(error)")
                 }
             }
         }
         
         if !played {
             // フォールバック: システムのビープ音
             NSSound.beep()
             // 旧ロジックの Grass を試す（多くの環境でヒットしない可能性あり）
             if let sound = NSSound(named: "Grass") {
                 sound.play()
             }
         }
     }
}
