import AppKit
import Combine
import Foundation

@MainActor
public final class ScannerViewModel: ObservableObject {
    public var settings: AppSettings
    public let camera: CameraManager
    public let detector: DocumentFrameDetector
    public let hidController: IPEVOHIDController
    public let storage: SessionStorage
    public let ocrService: AGYOCRService

    @Published public var capturedPages: [CapturedPage] = []
    @Published public var documentTitle: String = ""
    @Published public var isProcessingOCR: Bool = false
    @Published public var ocrElapsedSeconds: Int = 0
    @Published public var errorMessage: String?
    @Published public var ocrResult: OCRResult?
    @Published public var showShutterFlash: Bool = false
    @Published public var availableModels: [String] = []

    private var ocrTask: Task<Void, Never>?
    private var elapsedTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    public init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        self.camera = CameraManager(settings: settings)
        self.detector = DocumentFrameDetector(settings: settings)
        self.hidController = IPEVOHIDController(settings: settings)
        self.storage = SessionStorage()
        self.ocrService = AGYOCRService()

        forwardChildChanges()
        wireCallbacks()
    }

    public func startServices() {
        camera.start()
        hidController.start()
        Task {
            let models = await ocrService.fetchAvailableModels(configuredPath: settings.agyPath)
            self.availableModels = models
        }
    }

    public func stopServices() {
        camera.stop()
        hidController.stop()
    }

    private func forwardChildChanges() {
        camera.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }.store(in: &cancellables)

        detector.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }.store(in: &cancellables)

        hidController.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }.store(in: &cancellables)

        storage.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }.store(in: &cancellables)

        settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }.store(in: &cancellables)
    }

    private func wireCallbacks() {
        camera.onFrameReceived = { [weak self] ciImage in
            self?.detector.processLiveFrame(ciImage)
        }

        detector.onAutoCaptureTrigger = { [weak self] in
            self?.captureCurrentPage(fromAutoCapture: true)
        }

        hidController.onSnapshotButton = { [weak self] in
            self?.captureCurrentPage(fromAutoCapture: false)
        }

        hidController.onFocusButton = { [weak self] in
            self?.refocusCamera()
        }
    }

    public func captureCurrentPage(fromAutoCapture: Bool = false) {
        guard !isProcessingOCR else { return }
        guard let ciImage = camera.snapshotCurrentCIImage() else {
            errorMessage = "No live camera frame available yet."
            return
        }

        errorMessage = nil
        triggerShutterFeedback()

        let images = detector.processCapture(
            ciImage: ciImage,
            quad: detector.detectedQuad,
            framingMode: settings.framingMode,
            imageMode: settings.imageMode,
            twoPageSpread: settings.twoPageSpread
        )

        guard !images.isEmpty else {
            errorMessage = "Could not process captured frame."
            return
        }

        do {
            for (index, img) in images.enumerated() {
                let pageNum = capturedPages.count + 1
                let label = images.count == 2
                    ? "Page \(pageNum) (\(index == 0 ? "Left" : "Right"))"
                    : "Page \(pageNum)"
                let saved = try storage.savePage(image: img, label: label)
                capturedPages.append(saved)
            }

            if !fromAutoCapture {
                detector.resetAutoCaptureAfterManualSnap()
            }

            if settings.scanMode == .singlePage {
                finishAndRunOCR()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func finishAndRunOCR() {
        guard !capturedPages.isEmpty, !isProcessingOCR else { return }
        guard let sessionDir = try? storage.ensureSessionDirectory() else {
            errorMessage = "Temporary session directory is missing."
            return
        }

        errorMessage = nil
        isProcessingOCR = true
        ocrElapsedSeconds = 0
        elapsedTimer?.invalidate()
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.ocrElapsedSeconds += 1
            }
        }

        let pagesSnapshot = capturedPages
        let titleSnapshot = documentTitle

        ocrTask = Task {
            do {
                let result = try await ocrService.runOCR(
                    pages: pagesSnapshot,
                    sessionDir: sessionDir,
                    userTitle: titleSnapshot,
                    settings: settings
                )
                self.elapsedTimer?.invalidate()
                self.isProcessingOCR = false
                self.storage.cleanupSession()
                self.capturedPages.removeAll()
                self.documentTitle = ""
                self.ocrResult = result
            } catch is CancellationError {
                self.elapsedTimer?.invalidate()
                self.isProcessingOCR = false
            } catch AGYOCRError.cancelled {
                self.elapsedTimer?.invalidate()
                self.isProcessingOCR = false
            } catch {
                self.elapsedTimer?.invalidate()
                self.isProcessingOCR = false
                self.errorMessage = "\(error.localizedDescription) (Pages kept in /tmp so you can retry.)"
            }
        }
    }

    public func cancelOCR() {
        ocrService.cancel()
        ocrTask?.cancel()
        elapsedTimer?.invalidate()
        isProcessingOCR = false
    }

    public func removePage(_ page: CapturedPage) {
        storage.deletePage(page)
        capturedPages.removeAll { $0.id == page.id }
        renumberLabels()
    }

    public func removeLastPage() {
        guard let last = capturedPages.last else { return }
        removePage(last)
    }

    public func rotatePage(_ page: CapturedPage) {
        guard let idx = capturedPages.firstIndex(where: { $0.id == page.id }) else { return }
        do {
            let updated = try storage.rotatePage(page, clockwiseDegrees: 90)
            capturedPages[idx] = updated
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func movePages(from source: IndexSet, to destination: Int) {
        capturedPages.move(fromOffsets: source, toOffset: destination)
        renumberLabels()
    }

    public func clearSession() {
        storage.cleanupSession()
        capturedPages.removeAll()
        documentTitle = ""
        errorMessage = nil
    }

    public func refocusCamera() {
        _ = hidController.sendAutofocusCommand()
    }

    private func renumberLabels() {
        for idx in capturedPages.indices {
            capturedPages[idx].pageLabel = "Page \(idx + 1)"
        }
    }

    private func triggerShutterFeedback() {
        if settings.playShutterSound {
            NSSound(named: NSSound.Name("Pop"))?.play()
        }
        showShutterFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.showShutterFlash = false
        }
    }
}
