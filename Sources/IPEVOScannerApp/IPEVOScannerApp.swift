import AppKit
import SwiftUI
#if canImport(IPEVOScannerCore)
import IPEVOScannerCore
#endif

@main
struct IPEVOScannerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = ScannerViewModel()

    var body: some Scene {
        WindowGroup("IPEVO Scanner") {
            MainScannerView(viewModel: viewModel)
                .onDisappear {
                    viewModel.stopServices()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandMenu("Scanner") {
                Button("Capture Page") {
                    viewModel.captureCurrentPage()
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Done & OCR") {
                    viewModel.finishAndRunOCR()
                }
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(viewModel.capturedPages.isEmpty || viewModel.isProcessingOCR)

                Divider()

                Button("Rotate 90° Clockwise") {
                    viewModel.settings.rotateClockwise90()
                }
                .keyboardShortcut("r", modifiers: [.command])

                Button("Remove Last Page") {
                    viewModel.removeLastPage()
                }
                .keyboardShortcut(.delete, modifiers: [.command])
                .disabled(viewModel.capturedPages.isEmpty)
            }
        }

        Settings {
            SettingsView(viewModel: viewModel)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
