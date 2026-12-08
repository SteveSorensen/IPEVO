import AVFoundation
import SwiftUI

public struct LivePreviewView: View {
    @ObservedObject var viewModel: ScannerViewModel

    public init(viewModel: ScannerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack {
            StudioTheme.viewfinderCanvas

            if let cgImage = viewModel.camera.latestPreviewImage {
                GeometryReader { geo in
                    let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
                    let fittedRect = aspectFitRect(imageSize: imageSize, in: geo.size)

                    ZStack {
                        Image(decorative: cgImage, scale: 1.0, orientation: .up)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: fittedRect.width, height: fittedRect.height)
                            .position(x: fittedRect.midX, y: fittedRect.midY)

                        if viewModel.settings.framingMode == .autoFrame,
                           let quad = viewModel.detector.detectedQuad {
                            DocumentQuadOverlay(quad: quad, imageRect: fittedRect)
                                .animation(.easeOut(duration: 0.12), value: quad)
                        }

                        if viewModel.settings.twoPageSpread {
                            TwoPageSpineOverlay(imageRect: fittedRect)
                        }
                    }
                }
            } else {
                emptyCameraState
            }

            if viewModel.showShutterFlash {
                Color.white
                    .opacity(0.75)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

            VStack {
                topStatusOverlay
                Spacer()
            }
            .padding(12)

            if viewModel.isProcessingOCR {
                ocrProgressOverlay
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(StudioTheme.hairlineDark, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var emptyCameraState: some View {
        VStack(spacing: 14) {
            Image(systemName: viewModel.camera.authorizationStatus == .denied ? "lock.shield" : "video.slash")
                .font(.system(size: 40))
                .foregroundStyle(StudioTheme.textMutedDark)

            Text(viewModel.camera.statusMessage)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(StudioTheme.textPrimaryDark)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            if viewModel.camera.authorizationStatus == .denied || viewModel.camera.authorizationStatus == .restricted {
                Button("Open Camera Privacy Settings") {
                    viewModel.camera.openCameraPrivacySettings()
                }
                .buttonStyle(.borderedProminent)
                .tint(StudioTheme.accentTeal)
            }
        }
        .padding()
    }

    @ViewBuilder
    private var topStatusOverlay: some View {
        HStack(spacing: 8) {
            if viewModel.hidController.permissionDenied {
                Button {
                    viewModel.hidController.openInputMonitoringPreferences()
                } label: {
                    Label("Grant Input Monitoring for Physical Buttons", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }

            if viewModel.settings.autoCaptureEnabled {
                autoCaptureBadge
            }

            Spacer()

            if viewModel.settings.framingMode == .autoFrame {
                let detected = viewModel.detector.detectedQuad != nil
                HStack(spacing: 6) {
                    Circle()
                        .fill(detected ? Color(red: 0.176, green: 0.831, blue: 0.749) : Color.white.opacity(0.4))
                        .frame(width: 7, height: 7)
                    Text(detected ? "Document Detected" : "Searching for Document…")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(StudioTheme.textPrimaryDark)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.74))
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.14), lineWidth: 1)
                        )
                )
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "rectangle.dashed")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(StudioTheme.textMutedDark)
                    Text("Full Frame")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(StudioTheme.textPrimaryDark)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.74))
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.14), lineWidth: 1)
                        )
                )
            }
        }
    }

    @ViewBuilder
    private var autoCaptureBadge: some View {
        HStack(spacing: 6) {
            switch viewModel.detector.autoCaptureState {
            case .disabled:
                EmptyView()
            case .waitingForDocument:
                Circle().fill(.yellow).frame(width: 7, height: 7)
                Text("Auto-Capture: Hold steady")
            case .stabilizing(let progress):
                ProgressView(value: progress)
                    .progressViewStyle(.circular)
                    .controlSize(.mini)
                    .tint(StudioTheme.accentTeal)
                Text("Capturing…")
            case .waitingForPageTurn:
                Circle().fill(StudioTheme.accentEmerald).frame(width: 7, height: 7)
                Text("Turn page for next snap")
            }
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(StudioTheme.textPrimaryDark)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.black.opacity(0.74))
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
    }

    @ViewBuilder
    private var ocrProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.72)
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(StudioTheme.accentTeal)
                Text("Running AGY OCR on \(viewModel.capturedPages.count) page\(viewModel.capturedPages.count == 1 ? "" : "s")…")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StudioTheme.textPrimaryDark)
                Text("Elapsed: \(viewModel.ocrElapsedSeconds)s • Outputting clean Markdown to Desktop")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(StudioTheme.textMutedDark)
                Button("Cancel OCR") {
                    viewModel.cancelOCR()
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(StudioTheme.deckBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(StudioTheme.hairlineDark, lineWidth: 1)
                    )
            )
        }
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, container.width > 0, container.height > 0 else {
            return CGRect(origin: .zero, size: container)
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: (container.width - w) / 2.0,
            y: (container.height - h) / 2.0,
            width: w,
            height: h
        )
    }
}

private struct DocumentQuadOverlay: View {
    let quad: NormalizedQuad
    let imageRect: CGRect

    var body: some View {
        let pts = quad.viewPoints(in: imageRect)
        ZStack {
            Path { path in
                guard pts.count == 4 else { return }
                path.move(to: pts[0])
                path.addLine(to: pts[1])
                path.addLine(to: pts[2])
                path.addLine(to: pts[3])
                path.closeSubpath()
            }
            .fill(StudioTheme.accentTeal.opacity(0.10))

            Path { path in
                guard pts.count == 4 else { return }
                path.move(to: pts[0])
                path.addLine(to: pts[1])
                path.addLine(to: pts[2])
                path.addLine(to: pts[3])
                path.closeSubpath()
            }
            .stroke(StudioTheme.accentTeal, style: StrokeStyle(lineWidth: 2, lineJoin: .round))

            ForEach(0..<pts.count, id: \.self) { idx in
                ZStack {
                    Circle()
                        .fill(Color.black.opacity(0.55))
                        .frame(width: 12, height: 12)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(StudioTheme.accentTeal, lineWidth: 2))
                }
                .position(pts[idx])
            }
        }
        .allowsHitTesting(false)
    }
}

private struct TwoPageSpineOverlay: View {
    let imageRect: CGRect

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: imageRect.midX, y: imageRect.minY + 8))
            path.addLine(to: CGPoint(x: imageRect.midX, y: imageRect.maxY - 8))
        }
        .stroke(Color.yellow.opacity(0.82), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
        .allowsHitTesting(false)
    }
}
