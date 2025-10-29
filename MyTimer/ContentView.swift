import SwiftUI
import Foundation
import UniformTypeIdentifiers
import AppKit

// MARK: - 2. メインのタイマービュー
struct ContentView: View {

    // ★ ViewModel を EnvironmentObject として受け取る
    @EnvironmentObject var viewModel: TimerViewModel

    // --- ローカル State (View 固有の状態) ---
    // シートやアラートの表示状態、リスト選択などは ContentView が持つ
    @State private var isShowingAddSheet = false
    @State private var editingItem: TimerSequenceItem? = nil
    @State private var selection: TimerSequenceItem.ID? // Sequence list selection
    @State private var templateSelection: TimerTemplate.ID? // Template list selection
    @State private var isShowingFileImporter = false
    @State private var showingSaveAlert = false // ViewModel に移しても良い
    @State private var newTemplateName: String = "" // ViewModel に移しても良い
    @State private var showingDuplicateNameAlert = false // ViewModel に移しても良い

    // --- Computed Properties (ViewModel を参照) ---
    // (ViewModelに移動したもの以外)
    private var dayOffset: Int { Calendar.current.dateComponents([.day], from: viewModel.startOfToday, to: Calendar.current.startOfDay(for: viewModel.targetTime)).day ?? 0 }
    private var showYear: Bool {
        guard let endTime = viewModel.calculateProjectedEndTime() else { return false }
        return Calendar.current.component(.year, from: viewModel.currentTime) != Calendar.current.component(.year, from: endTime)
    }

    private var datePickerLabel: String {
        let datePart = formattedDate(from: viewModel.targetTime); switch dayOffset {
        case 0: return "今日 \(datePart)"; case 1: return "明日 \(datePart)"; default: return "\(dayOffset)日後 \(datePart)"
        }
    }
    // ★ 以下のUI表示プロパティは ViewModel に移動しても良いが、ここではViewに残す
    private var buttonLabel: String {
        if viewModel.isWaitingToStart { return "予約をキャンセル" }
        if viewModel.isRunning { return "一時停止" }
        switch viewModel.scheduleMode {
            case .now: return "スタート"
            case .start: return "予約スタート"
            case .end: return viewModel.canStartMidSequence ? "途中スタート" : "予約スタート"
        }
    }
    private var itemEndTimeLabel: String {
        if viewModel.isWaitingToStart { return "予約開始時刻" }; if !viewModel.isRunning { switch viewModel.scheduleMode {
        case .now: return "項目終了時刻"; case .start: return "予約開始時刻"; case .end: return viewModel.canStartMidSequence ? "途中開始" : "予約開始時刻" } }
        else { return "項目終了時刻" }
    }
     private var itemEndTimeValue: Date? { // ViewModelの計算結果を参照
         if viewModel.isWaitingToStart { return viewModel.scheduledStartTime }
         if !viewModel.isRunning {
             switch viewModel.scheduleMode {
             case .now: return viewModel.calculateProjectedItemEndTime()
             case .start: return viewModel.targetTime
             case .end: return viewModel.calculatedScheduledStartTime
             }
         } else {
             return viewModel.currentItemEndTime
         }
     }
    private var itemEndTimeColor: Color {
        if viewModel.isWaitingToStart { return .purple }; if !viewModel.isRunning { switch viewModel.scheduleMode {
        case .now: return .blue; case .start: return .purple; case .end: return .purple } }
        else { return .blue }
    }
    private var totalEndTimeLabel: String {
        if viewModel.isWaitingToStart { return "予約終了時刻" }; if !viewModel.isRunning && viewModel.scheduleMode != .now { return "予約終了時刻" }; return "全体終了時刻"
    }
    private var totalEndTimeValue: Date? { viewModel.calculateProjectedEndTime() } // ViewModelの計算結果を参照
    private var currentSequenceHeader: String {
        if let id = viewModel.loadedTemplateId, let name = viewModel.savedTemplates.first(where: { $0.id == id })?.name { return "Current Sequence (\(name))" }
        else { return "Current Sequence" }
    }

    // --- Body ---
    var body: some View {
        NavigationSplitView {
            // --- サイドバー (Templates List) ---
            List(selection: $templateSelection) {
                Section("Templates") {
                    // ★ viewModel.savedTemplates を使用
                    if viewModel.savedTemplates.isEmpty {
                         Text("No templates saved yet.").foregroundColor(.secondary)
                    } else {
                        ForEach(viewModel.savedTemplates) { template in
                            Text(template.name)
                                .tag(template.id)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) {
                                    viewModel.loadTemplate(template) // ★ ViewModel の関数呼び出し
                                    selection = nil // Clear sequence selection when loading
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        viewModel.deleteSingleTemplate(template) // ★ ViewModel の関数呼び出し
                                    } label: {
                                        Label("Delete Template", systemImage: "trash")
                                    }
                                }
                        }
                        .onDelete(perform: deleteTemplateByOffset) // ★ ViewModel の関数呼び出し
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            .toolbar { // Sidebar Toolbar
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingSaveAlert = true
                    } label: {
                        Label("Save Sequence", systemImage: "square.and.arrow.down.on.square")
                    }
                    .help("Save current sequence as template")
                    // ★ viewModel のプロパティを参照
                    .disabled(viewModel.sequence.isEmpty || viewModel.isRunning || viewModel.isWaitingToStart)
                }
            }

        } detail: {
            // --- 詳細ビュー ---
            VStack(spacing: 16) {

                // --- 1. メインタイマー表示 ---
                VStack {
                    // ★ viewModel のプロパティを参照
                    if viewModel.isWaitingToStart {
                        Text("開始まで...").font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                        Text(formatTime(viewModel.remainingTime)).font(.system(size: 80, weight: .thin, design: .rounded))
                    } else if let midInfo = viewModel.idleDisplayInfo, viewModel.scheduleMode == .end && viewModel.canStartMidSequence && !viewModel.isRunning {
                         Text(midInfo.name).font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                         Text(formatTime(midInfo.time)).font(.system(size: 80, weight: .thin, design: .rounded))
                    } else if viewModel.isRunning || (!viewModel.isRunning && !viewModel.isWaitingToStart) {
                        let nameToShow = viewModel.isRunning ? (viewModel.sequence[safe: viewModel.currentIndex]?.name ?? "...") : (viewModel.idleDisplayInfo?.name ?? "...")
                        let timeToShow = viewModel.isRunning ? viewModel.remainingTime : (viewModel.idleDisplayInfo?.time ?? 0)
                        Text(nameToShow).font(.largeTitle).fontWeight(.medium).padding(.bottom, 5)
                        let isCompleteDisplay = !viewModel.isRunning && !viewModel.isWaitingToStart && viewModel.scheduleMode == .now && viewModel.currentIndex >= viewModel.sequence.count
                        if !isCompleteDisplay { Text(formatTime(timeToShow)).font(.system(size: 80, weight: .thin, design: .rounded)) }
                        else { Spacer().frame(height: 90) }
                    }
                }.frame(minHeight: 150)

                // --- 2. コントロールエリア ---
                HStack(spacing: 8) {
                    // ★ viewModel の関数/プロパティを参照
                    Button(buttonLabel) { viewModel.handleStartButtonPressed() }
                        .font(.title2).frame(minWidth: 120).disabled(viewModel.isRunning)

                    // ★ viewModel のプロパティを Binding で渡す ($viewModel.scheduleMode)
                    Picker("", selection: $viewModel.scheduleMode) {
                        ForEach(ScheduleMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                    }
                    .pickerStyle(SegmentedPickerStyle()).fixedSize()
                    // onChange は viewModel 内で処理されるので削除
                    .disabled(viewModel.isRunning || viewModel.isWaitingToStart)

                    if !viewModel.isRunning && !viewModel.isWaitingToStart { Spacer() }

                    if !viewModel.isRunning && !viewModel.isWaitingToStart {
                        Text(datePickerLabel)
                            .frame(minWidth: 60, alignment: .trailing).opacity(viewModel.scheduleMode == .now ? 0.5 : 1.0)
                        Stepper("", onIncrement: {
                            // ★ viewModel のプロパティを操作
                            if let newDate = Calendar.current.date(byAdding: .day, value: 1, to: viewModel.targetTime) {
                                viewModel.targetTime = newDate
                                viewModel.validateAndCorrectTargetTime() // ViewModel 内で idleDisplay も更新される想定
                            }
                        }, onDecrement: {
                            let today = viewModel.startOfToday
                            if let newDate = Calendar.current.date(byAdding: .day, value: -1, to: viewModel.targetTime) {
                                viewModel.targetTime = (newDate < today) ? today : newDate
                                viewModel.validateAndCorrectTargetTime()
                            }
                        })
                        .labelsHidden().frame(width: 30).disabled(viewModel.scheduleMode == .now).opacity(viewModel.scheduleMode == .now ? 0.5 : 1.0)

                        // ★ viewModel のプロパティを Binding で渡す ($viewModel.targetTime)
                        DatePicker("", selection: $viewModel.targetTime, displayedComponents: [.hourAndMinute])
                            .datePickerStyle(.stepperField).labelsHidden().frame(width: 90)
                            // onChange は viewModel 内で処理されるので削除
                            .disabled(viewModel.scheduleMode == .now).opacity(viewModel.scheduleMode == .now ? 0.5 : 1.0)
                    } else if viewModel.isRunning {
                         Spacer(); Button("リセット") { viewModel.resetTimer(); /* viewModel.updateProjectedEndTimes() -- resetTimer内で呼ばれる */ }.font(.title2)
                    } else { // isWaitingToStart
                         Spacer(); Button("リセット") { viewModel.resetTimer(); /* ... */ }.font(.title2).keyboardShortcut(.cancelAction)
                    }
                }
                .padding(.horizontal).frame(height: 40)

                // --- 3. 時刻情報表示 ---
                VStack(spacing: 10) {
                    HStack { Image(systemName: "clock.fill"); Text("現在時刻"); Spacer(); Text(formatDateTime(viewModel.currentTime)).fontWeight(.bold) } // viewModel.currentTime
                    HStack { Image(systemName: "hourglass.bottomhalf.fill"); Text(itemEndTimeLabel); Spacer()
                        // viewModel.canStartMidSequence, viewModel.scheduleMode などを参照
                        if viewModel.canStartMidSequence && viewModel.scheduleMode == .end && !viewModel.isWaitingToStart && !viewModel.isRunning, let mid = viewModel.calculateMidSequenceStart() {
                             Text("\(mid.name) @").foregroundColor(.secondary); Text(formatDateTime(mid.itemEndTime)).fontWeight(.bold).foregroundColor(.orange)
                        } else if let time = itemEndTimeValue { Text(formatDateTime(time)).fontWeight(.bold).foregroundColor(itemEndTimeColor) }
                        else { Text("---").fontWeight(.bold).foregroundColor(.secondary) } }
                    HStack { Image(systemName: "flag.checkered.2.crossed"); Text(totalEndTimeLabel); Spacer()
                        if let time = totalEndTimeValue { Text(formatDateTime(time)).fontWeight(.bold).foregroundColor(.green) } // viewModel.calculateProjectedEndTime() を使用
                        else { Text("---").fontWeight(.bold).foregroundColor(.secondary) } }
                }
                .padding().background(Color.gray.opacity(0.12)).cornerRadius(10).padding(.horizontal)

                // --- 4. Sequence List ---
                List(selection: $selection) {
                    Section(currentSequenceHeader) {
                         // ★ viewModel.sequence を使用
                         ForEach(viewModel.sequence) { item in
                             HStack {
                                 // ★ viewModel のプロパティを参照
                                 if !viewModel.isWaitingToStart && viewModel.isRunning && item.id == viewModel.sequence[safe: viewModel.currentIndex]?.id { Image(systemName: "arrow.right.circle.fill").foregroundColor(.blue) }
                                 if item.youtubeLink != nil { Image(systemName: "play.tv.fill").foregroundColor(.red) }
                                 Text(item.name); Spacer(); Text(formatTime(item.duration)).foregroundColor(.secondary)
                             }.tag(item.id).contentShape(Rectangle())
                             .onTapGesture(count: 2) {
                                 // ★ viewModel のプロパティを参照
                                 if viewModel.isRunning && !viewModel.isWaitingToStart {
                                     if let i = viewModel.sequence.firstIndex(where: { $0.id == item.id }) { viewModel.jumpToTimer(at: i) } // ★ ViewModel の関数呼び出し
                                 } else if !viewModel.isWaitingToStart { editingItem = item } // シート表示は View の @State
                             }
                         }
                         .onMove(perform: moveItem) // ★ ViewModel の関数呼び出し
                     }
                 }

            } // End Main VStack
            .padding().navigationTitle("MyTimer")
            .toolbar { // Detail Toolbar
                 ToolbarItemGroup(placement: .primaryAction) {
                     Button { isShowingFileImporter = true } label: { Image(systemName: "square.and.arrow.down") }.help("Import...")
                     Button { isShowingAddSheet = true } label: { Image(systemName: "plus") }.help("Add...")
                     Button { deleteSelectedItem() } label: { Image(systemName: "minus") }.help("Delete...").disabled(selection == nil) // ★ ViewModel の関数呼び出し
                 }
            }
            // --- Sheets & Importer ---
            .sheet(isPresented: $isShowingAddSheet) {
                // Pass a closure calling the ViewModel's method
                TimerEditView(item: nil) { name, duration, link in
                    viewModel.addSequenceItem(name: name, duration: duration, link: link) // ★ ViewModel の関数呼び出し
                }
            }
            .sheet(item: $editingItem) { item in
                // Pass a closure calling the ViewModel's method
                TimerEditView(item: item) { newName, newDuration, newLink in
                    viewModel.updateSequenceItem(id: item.id, newName: newName, newDuration: newDuration, newLink: newLink) // ★ ViewModel の関数呼び出し
                }
            }
            .fileImporter(isPresented: $isShowingFileImporter, allowedContentTypes: [UTType.commaSeparatedText, UTType.plainText]) { result in
                switch result {
                    case .success(let url): importCSV(from: url) // Keep import logic here for now, or move URL handling part to VM
                    case .failure(let error): print("Import Error: \(error)")
                }
            }
            // --- Save Template Alert ---
            .alert("Save Template", isPresented: $showingSaveAlert) {
                 TextField("Template Name", text: $newTemplateName)
                 Button("Save") {
                     viewModel.saveCurrentSequenceAsTemplate(name: newTemplateName) // ★ ViewModel の関数呼び出し
                     newTemplateName = ""
                 }
                 Button("Cancel", role: .cancel) { newTemplateName = "" }
            } message: { Text("Enter a name...") }
            // ★ Use viewModel's property for alert presentation
            .alert("Duplicate Name", isPresented: $viewModel.showingDuplicateNameAlert) {
                 Button("OK", role: .cancel) { }
            } message: { Text("Name already exists...") }
            // --- Events ---
            // ★ onReceive は ViewModel 内で処理されるため削除
            // .onReceive(timer) { /* ... */ }
            .onAppear {
                 // ViewModel の初期化は App Struct で行われる
                 // ここでは onAppear 固有の処理のみ（もしあれば）
                 // 例: viewModel.loadTemplatesFromAppStorage() // ViewModel内 init に移動済み
                 // viewModel.resetTimer() // ViewModel内 init に移動済み
            }
        } // End NavigationSplitView
    } // End body

    // --- Helper Functions (View Specific) ---

    // ★ 削除関数は ViewModel を呼び出すように変更
    private func deleteTemplateByOffset(at offsets: IndexSet) {
        viewModel.deleteTemplateByOffset(at: offsets)
    }

    private func deleteSelectedItem() {
        viewModel.deleteSequenceItem(selection: selection)
        selection = nil // Clear local selection state
    }

    private func moveItem(from source: IndexSet, to destination: Int) {
        viewModel.moveSequenceItem(from: source, to: destination)
    }

    // ★ CSV インポートは ViewModel を呼び出す
    private func importCSV(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else {
            print("Failed to get access to \(url.lastPathComponent)")
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            // Parse CSV here or pass content to ViewModel? Let's parse here for now.
            let newSeq = parseCSV(content: content)
            if !newSeq.isEmpty {
                viewModel.importSequence(newSeq: newSeq) // Pass parsed sequence to VM
            }
        } catch {
            print("Failed to read file: \(error.localizedDescription)")
        }
    }

    // ★ CSV 解析関数は View に残す (ViewModel に移しても良い)
    private func parseCSV(content: String) -> [TimerSequenceItem] {
        var items: [TimerSequenceItem] = []; let lines = content.components(separatedBy: .newlines)
        for line in lines { if line.isEmpty { continue }; let cleaned = line.replacingOccurrences(of: "\"", with: ""); let cols = cleaned.split(separator: ",").map { String($0.trimmingCharacters(in: .whitespacesAndNewlines)) }; guard cols.count >= 2 else { continue }; let name = cols[0]; let durationStr = cols[1]; let link: String? = (cols.count >= 3 && !cols[2].isEmpty) ? cols[2] : nil; if let duration = TimeInterval(durationStr) { items.append(TimerSequenceItem(name: name, duration: duration, youtubeLink: link)) } }
        return items
    }

    // ★ フォーマット関数 (ViewModel に移しても良いが、Viewに残す)
    private func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter(); if showYear { formatter.dateFormat = "yyyy/MM/dd HH:mm:ss" } else { formatter.dateFormat = "MM/dd HH:mm:ss" }; return formatter.string(from: date)
    }
    private func formattedDate(from date: Date) -> String {
        let formatter = DateFormatter(); let isSameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year); if isSameYear { formatter.dateFormat = "MM/dd" } else { formatter.dateFormat = "yyyy/MM/dd" }; return formatter.string(from: date)
    }
    private func formatTime(_ time: TimeInterval) -> String {
        let totalSeconds = Int(max(0, time)); let hours = totalSeconds / 3600; let minutes = (totalSeconds % 3600) / 60; let seconds = totalSeconds % 60
        if hours > 0 { return String(format: "%02d:%02d:%02d", hours, minutes, seconds) } else { return String(format: "%02d:%02d", minutes, seconds) }
    }

}

// MARK: - Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(TimerViewModel()) // Provide VM for preview
    }
}
