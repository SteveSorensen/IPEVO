import AppKit
import CoreImage
import Foundation
import Vision

public enum AutoCaptureState: Equatable {
    case disabled
    case waitingForDocument
    case stabilizing(Double) // 0.0 ... 1.0 progress
    case waitingForPageTurn
}

public final class DocumentFrameDetector: ObservableObject {
    @Published public private(set) var detectedQuad: NormalizedQuad?
    @Published public private(set) var autoCaptureState: AutoCaptureState = .disabled

    public var onAutoCaptureTrigger: (() -> Void)?

    private let settings: AppSettings
    private let visionQueue = DispatchQueue(label: "com.stevesorensen.ipevoscanner.vision", qos: .userInitiated)
    private let stateLock = NSLock()
    private var isProcessing = false
    private var lastAnalysisTime: Date = .distantPast
    private let analysisInterval: TimeInterval = 0.14 // ~7 fps

    private var missCount = 0
    private var previousQuadForStability: NormalizedQuad?
    private var previousLumaGrid: [Float]?
    private var stableStartTime: Date?
    private var motionStartTime: Date?
    private var waitingForTurn = false

    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    public init(settings: AppSettings) {
        self.settings = settings
    }

    public func processLiveFrame(_ ciImage: CIImage) {
        let now = Date()
        stateLock.lock()
        if isProcessing || now.timeIntervalSince(lastAnalysisTime) < analysisInterval {
            stateLock.unlock()
            return
        }
        isProcessing = true
        lastAnalysisTime = now
        stateLock.unlock()

        let autoCaptureEnabled = settings.autoCaptureEnabled
        let holdSeconds = settings.autoCaptureHoldSeconds
        let framingMode = settings.framingMode

        visionQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.lock()
                self.isProcessing = false
                self.stateLock.unlock()
            }

            let foundQuad = self.detectDocumentQuad(in: ciImage)
            let lumaGrid = self.computeLumaGrid(in: ciImage)
            let lumaDiff = self.meanAbsDiff(self.previousLumaGrid, lumaGrid)
            self.previousLumaGrid = lumaGrid

            var updatedQuad: NormalizedQuad?
            if let foundQuad {
                self.missCount = 0
                if let current = self.detectedQuad, current.maxCornerDelta(to: foundQuad) < 0.12 {
                    updatedQuad = current.smoothed(toward: foundQuad, alpha: 0.35)
                } else {
                    updatedQuad = foundQuad
                }
            } else {
                self.missCount += 1
                updatedQuad = self.missCount >= 5 ? nil : self.detectedQuad
            }

            let nextState = self.evaluateAutoCapture(
                enabled: autoCaptureEnabled,
                holdSeconds: holdSeconds,
                framingMode: framingMode,
                quad: updatedQuad,
                lumaDiff: lumaDiff,
                now: Date()
            )

            DispatchQueue.main.async {
                self.detectedQuad = updatedQuad
                self.autoCaptureState = nextState
            }
        }
    }

    public func resetAutoCaptureAfterManualSnap() {
        visionQueue.async { [weak self] in
            self?.stableStartTime = nil
            self?.motionStartTime = nil
            self?.waitingForTurn = self?.settings.autoCaptureEnabled ?? false
        }
    }

    private func detectDocumentQuad(in ciImage: CIImage) -> NormalizedQuad? {
        let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])

        let docRequest = VNDetectDocumentSegmentationRequest()
        try? handler.perform([docRequest])
        if let obs = docRequest.results?.first {
            return NormalizedQuad(
                topLeft: obs.topLeft,
                topRight: obs.topRight,
                bottomRight: obs.bottomRight,
                bottomLeft: obs.bottomLeft
            )
        }

        let rectRequest = VNDetectRectanglesRequest()
        rectRequest.minimumConfidence = 0.6
        rectRequest.minimumAspectRatio = 0.3
        rectRequest.maximumObservations = 1
        try? handler.perform([rectRequest])
        if let obs = rectRequest.results?.first {
            return NormalizedQuad(
                topLeft: obs.topLeft,
                topRight: obs.topRight,
                bottomRight: obs.bottomRight,
                bottomLeft: obs.bottomLeft
            )
        }

        return nil
    }

    private func evaluateAutoCapture(
        enabled: Bool,
        holdSeconds: Double,
        framingMode: FramingMode,
        quad: NormalizedQuad?,
        lumaDiff: Float,
        now: Date
    ) -> AutoCaptureState {
        guard enabled else {
            waitingForTurn = false
            stableStartTime = nil
            motionStartTime = nil
            previousQuadForStability = nil
            return .disabled
        }

        if waitingForTurn {
            if lumaDiff > 0.07 {
                if motionStartTime == nil {
                    motionStartTime = now
                } else if now.timeIntervalSince(motionStartTime!) >= 0.3 {
                    waitingForTurn = false
                    motionStartTime = nil
                    stableStartTime = nil
                }
            } else {
                motionStartTime = nil
            }
            previousQuadForStability = quad
            return .waitingForPageTurn
        }

        if framingMode == .autoFrame && quad == nil {
            stableStartTime = nil
            previousQuadForStability = nil
            return .waitingForDocument
        }

        let cornerDelta: CGFloat
        if let quad, let prev = previousQuadForStability {
            cornerDelta = quad.maxCornerDelta(to: prev)
        } else if framingMode == .fullFrame {
            cornerDelta = 0
        } else {
            cornerDelta = 1
        }
        previousQuadForStability = quad

        let isStable = (cornerDelta < 0.015) && (lumaDiff < 0.025)
        if isStable {
            if stableStartTime == nil {
                stableStartTime = now
                return .stabilizing(0)
            }
            let elapsed = now.timeIntervalSince(stableStartTime!)
            let progress = min(max(elapsed / holdSeconds, 0), 1)
            if elapsed >= holdSeconds {
                stableStartTime = nil
                waitingForTurn = true
                DispatchQueue.main.async { [weak self] in
                    self?.onAutoCaptureTrigger?()
                }
                return .waitingForPageTurn
            }
            return .stabilizing(progress)
        } else {
            stableStartTime = nil
            return .waitingForDocument
        }
    }

    private func computeLumaGrid(in image: CIImage) -> [Float]? {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return nil }
        let scaleX = 16.0 / extent.width
        let scaleY = 16.0 / extent.height
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        var pixels = [UInt8](repeating: 0, count: 16 * 16 * 4)
        ciContext.render(
            scaled,
            toBitmap: &pixels,
            rowBytes: 16 * 4,
            bounds: CGRect(x: 0, y: 0, width: 16, height: 16),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        var grid = [Float](repeating: 0, count: 256)
        for i in 0..<256 {
            let r = Float(pixels[i * 4]) / 255.0
            let g = Float(pixels[i * 4 + 1]) / 255.0
            let b = Float(pixels[i * 4 + 2]) / 255.0
            grid[i] = 0.299 * r + 0.587 * g + 0.114 * b
        }
        return grid
    }

    private func meanAbsDiff(_ a: [Float]?, _ b: [Float]?) -> Float {
        guard let a, let b, a.count == b.count, !a.isEmpty else { return 1.0 }
        var total: Float = 0
        for i in 0..<a.count {
            total += abs(a[i] - b[i])
        }
        return total / Float(a.count)
    }

    // MARK: - Capture Processing Helpers

    public static func expandedAndClamped(_ quad: NormalizedQuad, margin: CGFloat = 0.015) -> NormalizedQuad {
        let center = CGPoint(
            x: (quad.topLeft.x + quad.topRight.x + quad.bottomRight.x + quad.bottomLeft.x) / 4.0,
            y: (quad.topLeft.y + quad.topRight.y + quad.bottomRight.y + quad.bottomLeft.y) / 4.0
        )
        func expand(_ p: CGPoint) -> CGPoint {
            let dx = p.x - center.x
            let dy = p.y - center.y
            let factor = 1.0 + margin * 2.0
            return CGPoint(
                x: min(max(center.x + dx * factor, 0.0), 1.0),
                y: min(max(center.y + dy * factor, 0.0), 1.0)
            )
        }
        return NormalizedQuad(
            topLeft: expand(quad.topLeft),
            topRight: expand(quad.topRight),
            bottomRight: expand(quad.bottomRight),
            bottomLeft: expand(quad.bottomLeft)
        )
    }

    public static func splitTwoPageSpread(_ image: CIImage) -> [CIImage] {
        let extent = image.extent
        let leftWidth = extent.width * 0.515
        let rightStart = extent.minX + extent.width * 0.485
        let rightWidth = extent.maxX - rightStart

        let leftRect = CGRect(x: extent.minX, y: extent.minY, width: leftWidth, height: extent.height)
        let rightRect = CGRect(x: rightStart, y: extent.minY, width: rightWidth, height: extent.height)

        let left = image.cropped(to: leftRect)
        let right = image.cropped(to: rightRect)
        return [left, right]
    }

    public func processCapture(
        ciImage: CIImage,
        quad: NormalizedQuad?,
        framingMode: FramingMode,
        imageMode: ImageEnhancementMode,
        twoPageSpread: Bool
    ) -> [NSImage] {
        var working = ciImage

        if framingMode == .autoFrame, let quad {
            let padded = Self.expandedAndClamped(quad, margin: 0.015)
            let w = working.extent.width
            let h = working.extent.height
            let ox = working.extent.origin.x
            let oy = working.extent.origin.y

            func toPixels(_ p: CGPoint) -> CIVector {
                CIVector(x: ox + p.x * w, y: oy + p.y * h)
            }

            if let filter = CIFilter(name: "CIPerspectiveCorrection") {
                filter.setValue(working, forKey: kCIInputImageKey)
                filter.setValue(toPixels(padded.topLeft), forKey: "inputTopLeft")
                filter.setValue(toPixels(padded.topRight), forKey: "inputTopRight")
                filter.setValue(toPixels(padded.bottomRight), forKey: "inputBottomRight")
                filter.setValue(toPixels(padded.bottomLeft), forKey: "inputBottomLeft")
                if let output = filter.outputImage {
                    working = output
                }
            }
        }

        working = applyEnhancement(working, mode: imageMode)

        let parts = twoPageSpread ? Self.splitTwoPageSpread(working) : [working]
        return parts.compactMap { part in
            let rect = part.extent
            guard rect.width > 1, rect.height > 1,
                  let cg = ciContext.createCGImage(part, from: rect) else { return nil }
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
    }

    private func applyEnhancement(_ image: CIImage, mode: ImageEnhancementMode) -> CIImage {
        switch mode {
        case .color:
            return image
        case .documentEnhance:
            var out = image
            if let color = CIFilter(name: "CIColorControls") {
                color.setValue(out, forKey: kCIInputImageKey)
                color.setValue(1.18, forKey: kCIInputContrastKey)
                color.setValue(0.03, forKey: kCIInputBrightnessKey)
                color.setValue(0.92, forKey: kCIInputSaturationKey)
                out = color.outputImage ?? out
            }
            if let sharp = CIFilter(name: "CISharpenLuminance") {
                sharp.setValue(out, forKey: kCIInputImageKey)
                sharp.setValue(0.45, forKey: kCIInputSharpnessKey)
                out = sharp.outputImage ?? out
            }
            return out
        case .grayscale:
            var out = image
            if let color = CIFilter(name: "CIColorControls") {
                color.setValue(out, forKey: kCIInputImageKey)
                color.setValue(0.0, forKey: kCIInputSaturationKey)
                color.setValue(1.32, forKey: kCIInputContrastKey)
                color.setValue(0.04, forKey: kCIInputBrightnessKey)
                out = color.outputImage ?? out
            }
            if let sharp = CIFilter(name: "CISharpenLuminance") {
                sharp.setValue(out, forKey: kCIInputImageKey)
                sharp.setValue(0.5, forKey: kCIInputSharpnessKey)
                out = sharp.outputImage ?? out
            }
            return out
        }
    }
}
