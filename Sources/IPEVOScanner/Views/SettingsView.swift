import AppKit
import SwiftUI

public struct SettingsView: View {
    @ObservedObject var viewModel: ScannerViewModel
    @State private var agyTestResult: String = ""
    @State private var isTestingAgy = false

    public init(viewModel: ScannerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        TabView {
            ocrTab
                .tabItem {
                    Label("OCR & Output", systemImage: "doc.text.magnifyingglass")
                }

            hardwareButtonsTab
                .tabItem {
                    Label("Hardware Buttons", systemImage: "button.programmable")
                }

            cameraFramingTab
                .tabItem {
                    Label("Camera & Framing", systemImage: "camera.viewfinder")
                }
        }
        .frame(width: 580, height: 430)
        .padding(12)
    }

    private var ocrTab: some View {
        Form {
            Section("AGY CLI") {
                HStack {
                    TextField("agy executable path", text: $viewModel.settings.agyPath)
                    Button("Test `agy`") {
                        isTestingAgy = true
                        Task {
                            let (_, msg) = await viewModel.ocrService.testAgyConnection(configuredPath: viewModel.settings.agyPath)
                            agyTestResult = msg
                            isTestingAgy = false
                        }
                    }
                    .disabled(isTestingAgy)
                }

                if !agyTestResult.isEmpty {
                    Text(agyTestResult)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Picker("Model", selection: $viewModel.settings.agyModel) {
                    Text("Default (AGY configured)").tag("")
                    ForEach(viewModel.availableModels, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
            }

            Section("Output Folder") {
                HStack {
                    Text(viewModel.settings.outputDirectoryPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Choose…") {
                        chooseOutputDirectory()
                    }
                }
            }

            Section("OCR Prompt") {
                Picker("Preset", selection: $viewModel.settings.ocrPreset) {
                    ForEach(OCRPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                if viewModel.settings.ocrPreset == .custom {
                    TextEditor(text: $viewModel.settings.customOCRPrompt)
                        .font(.system(.body))
                        .frame(height: 80)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.25)))
                } else {
                    Text(viewModel.settings.effectiveOCRInstruction)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var hardwareButtonsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle()
                    .fill(viewModel.hidController.isConnected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(viewModel.hidController.isConnected
                     ? "HID Connected: \(viewModel.hidController.deviceName) (0x1778:0x0204)"
                     : "IPEVO HID Not Connected")
                    .font(.headline)
                Spacer()
                if viewModel.hidController.permissionDenied {
                    Button("Grant Input Monitoring") {
                        viewModel.hidController.openInputMonitoringPreferences()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
            }

            Toggle("Capture when app is in background", isOn: $viewModel.settings.captureWhenUnfocused)

            GroupBox("Button Mapping") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Snapshot Button:")
                            .frame(width: 120, alignment: .leading)
                        Text(viewModel.settings.snapshotHIDHex.isEmpty ? "Auto-detect (Report 0x01)" : viewModel.settings.snapshotHIDHex)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(viewModel.hidController.learningTarget == .snapshot ? "Press camera button…" : "Learn Snapshot") {
                            viewModel.hidController.learningTarget = viewModel.hidController.learningTarget == .snapshot ? nil : .snapshot
                        }
                        if !viewModel.settings.snapshotHIDHex.isEmpty {
                            Button("Clear") { viewModel.settings.snapshotHIDHex = "" }
                        }
                    }

                    HStack {
                        Text("Focus Button:")
                            .frame(width: 120, alignment: .leading)
                        Text(viewModel.settings.focusHIDHex.isEmpty ? "Not mapped" : viewModel.settings.focusHIDHex)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(viewModel.hidController.learningTarget == .focus ? "Press camera button…" : "Learn Focus") {
                            viewModel.hidController.learningTarget = viewModel.hidController.learningTarget == .focus ? nil : .focus
                        }
                        if !viewModel.settings.focusHIDHex.isEmpty {
                            Button("Clear") { viewModel.settings.focusHIDHex = "" }
                        }
                        Button("Send Focus Cmd") {
                            viewModel.refocusCamera()
                        }
                    }
                }
                .padding(6)
            }

            GroupBox("Live HID Packet Monitor") {
                if viewModel.hidController.recentPackets.isEmpty {
                    Text("Press a physical button on your IPEVO Point 2 View to inspect its raw HID bytes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 110)
                } else {
                    List(viewModel.hidController.recentPackets) { packet in
                        HStack {
                            Text(packet.hexBytes)
                                .font(.system(.caption, design: .monospaced))
                            Spacer()
                            Text(packet.note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(minHeight: 120)
                }
            }
        }
        .padding(8)
    }

    private var cameraFramingTab: some View {
        Form {
            Section("Orientation & Capture") {
                HStack {
                    Text("Saved Rotation")
                    Spacer()
                    Text("\(viewModel.settings.rotationDegrees)°")
                        .foregroundStyle(.secondary)
                }
                Toggle("Mirror Horizontal", isOn: $viewModel.settings.mirrorHorizontal)
                Toggle("Play Shutter Sound", isOn: $viewModel.settings.playShutterSound)
            }

            Section("Auto-Capture Stability") {
                VStack(alignment: .leading) {
                    HStack {
                        Text("Hold Steady Duration")
                        Spacer()
                        Text(String(format: "%.1fs", viewModel.settings.autoCaptureHoldSeconds))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.settings.autoCaptureHoldSeconds, in: 0.8...2.5, step: 0.1)
                }
            }

            Section("Temporary Session Storage (/tmp)") {
                HStack {
                    Text(viewModel.storage.currentSessionDir?.path ?? "No active /tmp session")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if let dir = viewModel.storage.currentSessionDir {
                        Button("Open Folder") {
                            NSWorkspace.shared.open(dir)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Select Output Folder"
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.settings.outputDirectoryPath = url.path
        }
    }
}
