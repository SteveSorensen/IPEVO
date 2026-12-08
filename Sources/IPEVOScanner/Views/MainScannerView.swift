import AVFoundation
import SwiftUI

public struct MainScannerView: View {
    @ObservedObject var viewModel: ScannerViewModel
    @Environment(\.openSettings) private var openSettings
    @State private var isHoveringCameraMenu = false
    @State private var isHoveringSettings = false

    public init(viewModel: ScannerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            studioHeaderBar

            Rectangle()
                .fill(Color.primary.opacity(0.10))
                .frame(height: 1)

            HStack(spacing: 0) {
                leftOpticalStage

                if viewModel.settings.scanMode == .multiPage || !viewModel.capturedPages.isEmpty {
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(width: 1)
                    PageStripView(viewModel: viewModel)
                }
            }
        }
        .frame(minWidth: 1020, minHeight: 680)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(item: $viewModel.ocrResult) { result in
            OCRResultSheet(result: result) {
                viewModel.ocrResult = nil
            }
        }
        .onAppear {
            viewModel.startServices()
        }
    }

    // MARK: - Top Studio Header Bar

    private var studioHeaderBar: some View {
        HStack(spacing: 12) {
            Text("IPEVO Scanner")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)

            Rectangle()
                .fill(Color.primary.opacity(0.14))
                .frame(width: 1, height: 16)

            Menu {
                ForEach(viewModel.camera.availableDevices, id: \.uniqueID) { device in
                    Button {
                        viewModel.camera.selectDevice(device)
                    } label: {
                        HStack {
                            Text(device.localizedName)
                            if device.uniqueID == viewModel.camera.selectedDevice?.uniqueID {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(viewModel.camera.isRunning ? StudioTheme.accentEmerald : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(viewModel.camera.selectedDevice?.localizedName ?? "No Camera")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHoveringCameraMenu ? Color.primary.opacity(0.06) : Color.clear)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .onHover { isHoveringCameraMenu = $0 }
            .help("Select Camera")

            HStack(spacing: 5) {
                Image(systemName: "button.programmable")
                    .font(.system(size: 11.5, weight: .medium))
                Text(viewModel.hidController.isConnected ? "Buttons Ready" : "No HID")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(viewModel.hidController.isConnected ? StudioTheme.accentEmerald : .secondary)
            .help("Physical USB HID button status")

            Spacer()

            StudioSegmentedControl(
                options: ScanMode.allCases,
                selection: $viewModel.settings.scanMode,
                darkSurface: false
            ) { $0.displayName }

            Button {
                openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.8))
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isHoveringSettings ? Color.primary.opacity(0.07) : Color.clear)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHoveringSettings = $0 }
            .help("Settings (⌘,)")
        }
        .padding(.leading, 78)
        .padding(.trailing, 14)
        .frame(height: 46)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Left Optical Stage

    private var leftOpticalStage: some View {
        VStack(spacing: 0) {
            LivePreviewView(viewModel: viewModel)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioTheme.stageBackground)

            opticalControlRail

            if let error = viewModel.errorMessage {
                errorBanner(error)
            }

            tactileCaptureDeck
        }
        .background(StudioTheme.stageBackground)
    }

    private var opticalControlRail: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(StudioTheme.hairlineDark)
                .frame(height: 1)

            HStack(spacing: 10) {
                StudioSegmentedControl(
                    options: FramingMode.allCases,
                    selection: $viewModel.settings.framingMode,
                    darkSurface: true
                ) { $0.displayName }

                Rectangle()
                    .fill(StudioTheme.hairlineDark)
                    .frame(width: 1, height: 18)

                StudioToolButton(
                    title: "2-Page Spread",
                    systemImage: "book.pages",
                    isActive: viewModel.settings.twoPageSpread,
                    helpText: "Split open book/notebook into Left and Right pages"
                ) {
                    viewModel.settings.twoPageSpread.toggle()
                }

                Menu {
                    ForEach(ImageEnhancementMode.allCases) { mode in
                        Button {
                            viewModel.settings.imageMode = mode
                        } label: {
                            HStack {
                                Text(mode.displayName)
                                if viewModel.settings.imageMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.filters")
                            .font(.system(size: 12.5, weight: .medium))
                        Text(viewModel.settings.imageMode.displayName)
                            .font(.system(size: 12.5, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9.5, weight: .semibold))
                            .opacity(0.7)
                    }
                    .foregroundStyle(StudioTheme.textMutedDark)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Image Enhancement Mode")

                Spacer()

                StudioToolButton(
                    systemImage: "rotate.right",
                    isActive: viewModel.settings.rotationDegrees != 0,
                    badgeText: viewModel.settings.rotationDegrees != 0 ? "\(viewModel.settings.rotationDegrees)°" : nil,
                    helpText: "Rotate Live Preview 90° (⌘R)"
                ) {
                    viewModel.settings.rotateClockwise90()
                }

                StudioToolButton(
                    systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                    isActive: viewModel.settings.mirrorHorizontal,
                    helpText: "Mirror Horizontal"
                ) {
                    viewModel.settings.mirrorHorizontal.toggle()
                }

                StudioToolButton(
                    systemImage: "scope",
                    helpText: "Trigger IPEVO Autofocus"
                ) {
                    viewModel.refocusCamera()
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(StudioTheme.deckBackground)
        }
    }

    private var tactileCaptureDeck: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(StudioTheme.hairlineDark)
                .frame(height: 1)

            HStack(spacing: 14) {
                StudioToolButton(
                    title: "Auto-Capture",
                    systemImage: "timer",
                    isActive: viewModel.settings.autoCaptureEnabled,
                    helpText: "Automatically capture when page holds steady"
                ) {
                    viewModel.settings.autoCaptureEnabled.toggle()
                }

                Spacer()

                Button {
                    viewModel.captureCurrentPage()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "camera.shutter.button")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Capture Page")
                            .font(.system(size: 13.5, weight: .semibold))
                        KeycapHint("Space")
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(canCapture ? StudioTheme.accentTeal : StudioTheme.accentTeal.opacity(0.35))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canCapture)
                .keyboardShortcut(.space, modifiers: [])

                Spacer()

                if viewModel.settings.scanMode == .multiPage || !viewModel.capturedPages.isEmpty {
                    let hasPages = !viewModel.capturedPages.isEmpty
                    let canFinish = hasPages && !viewModel.isProcessingOCR
                    Button {
                        viewModel.finishAndRunOCR()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Done & OCR (\(viewModel.capturedPages.count))")
                                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            if hasPages {
                                KeycapHint("⌘↩")
                            }
                        }
                        .foregroundStyle(canFinish ? .white : StudioTheme.textMutedDark)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(canFinish ? StudioTheme.accentEmerald : Color.white.opacity(0.07))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(canFinish ? Color.clear : StudioTheme.hairlineDark, lineWidth: 1)
                                )
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canFinish)
                    .keyboardShortcut(.return, modifiers: [.command])
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 68)
            .background(StudioTheme.deckBackground)
        }
    }

    private var canCapture: Bool {
        viewModel.camera.isRunning && !viewModel.isProcessingOCR
    }

    @ViewBuilder
    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(StudioTheme.textPrimaryDark)
                .lineLimit(2)
            Spacer()
            if !viewModel.capturedPages.isEmpty && !viewModel.isProcessingOCR {
                Button("Retry OCR") {
                    viewModel.finishAndRunOCR()
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
            }
            Button("Dismiss") {
                viewModel.errorMessage = nil
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(StudioTheme.textMutedDark)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.red.opacity(0.24))
    }
}
