import SwiftUI

@main
struct MyTimerApp: App { // <-- Make sure YourAppName matches your app name

    @StateObject private var timerViewModel = TimerViewModel()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        // --- Main Window ---
        WindowGroup {
            ContentView()
                .environmentObject(timerViewModel)
                // ★ メインウィンドウ表示時にミニウィンドウを開く
                .onAppear {
                    // ID "mini-timer-window" を指定して開く
                    openWindow(id: "mini-timer-window")
                }
        }
        .commands {
             CommandMenu("Timer") {
                 Button(timerViewModel.isRunning ? "Pause Timer" : "Start Timer") {
                     timerViewModel.toggleTimer()
                 }
                 .keyboardShortcut(" ", modifiers: .control)
                 .disabled(timerViewModel.isWaitingToStart)

                 Button("Reset Timer") {
                      timerViewModel.resetTimer()
                 }
                 .keyboardShortcut("r", modifiers: [.control, .option])
             }
         }

        // --- Floating Mini Window ---
        // ★ Apply modifiers directly to the Window scene
        Window("Mini Timer", id: "mini-timer-window") {
            MiniTimerView()
                .environmentObject(timerViewModel)
                // Frame setting inside the view is still okay
                .frame(minWidth: 100, maxWidth: 180)
                .fixedSize()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize) // <-- MOVE modifier here
        .defaultSize(width: 150, height: 60)
        .defaultPosition(.topTrailing) // Optional: Approximate positioning
        

        // --- MenuBarExtra ---
        MenuBarExtra {
            Button("Open Timer Window") {
                NSApplication.shared.activate(ignoringOtherApps: true)
                if let window = NSApplication.shared.windows.first(where: { $0.isVisible && $0.identifier?.rawValue != "mini-timer-window" }) { // Exclude mini window
                    window.makeKeyAndOrderFront(nil)
                } else {
                    print("Main window not found or not visible.")
                    // Consider opening a new main window if needed
                }
            }
            Button("Show/Hide Mini Timer") {
                toggleMiniWindow()
            }
            Divider()
            Button("Quit Timer App") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        } label: {
            MenuBarView()
                .environmentObject(timerViewModel)
        }
        .menuBarExtraStyle(.window)
    }

     // Helper function to toggle mini window
    private func toggleMiniWindow() {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "mini-timer-window" }) {
            if window.isVisible { window.orderOut(nil) }
            else { window.orderFrontRegardless() } // 最前面に表示
        } else {
            // ウィンドウが存在しない場合は openWindow で開く
            openWindow(id: "mini-timer-window")
            print("Mini Timer window instance not found, attempting to open.")
        }
    }
}
