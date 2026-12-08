import AVFoundation
import AppKit
import CoreImage
import Foundation

public final class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published public private(set) var availableDevices: [AVCaptureDevice] = []
    @Published public private(set) var selectedDevice: AVCaptureDevice?
    @Published public private(set) var latestPreviewImage: CGImage?
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published public private(set) var statusMessage: String = "Initializing camera..."

    public var onFrameReceived: ((CIImage) -> Void)?

    private let settings: AppSettings
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.stevesorensen.ipevoscanner.session", qos: .userInitiated)
    private let videoQueue = DispatchQueue(label: "com.stevesorensen.ipevoscanner.video", qos: .userInteractive)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let frameLock = NSLock()
    private var latestFullResCIImage: CIImage?
    private var activeInput: AVCaptureDeviceInput?
    private let videoOutput = AVCaptureVideoDataOutput()
    private var observers: [NSObjectProtocol] = []

    public init(settings: AppSettings) {
        self.settings = settings
        super.init()
        setupHotPlugObservers()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        stop()
    }

    public static func isIPEVO(_ device: AVCaptureDevice) -> Bool {
        let name = device.localizedName.lowercased()
        let model = device.modelID.lowercased()
        return name.contains("ipevo")
            || name.contains("point 2 view")
            || model.contains("6008")
            || model.contains("1778")
    }

    public func start() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        DispatchQueue.main.async {
            self.authorizationStatus = status
        }

        switch status {
        case .authorized:
            refreshDevicesAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.authorizationStatus = granted ? .authorized : .denied
                    if granted {
                        self?.refreshDevicesAndStart()
                    } else {
                        self?.statusMessage = "Camera access denied. Grant permission in System Settings."
                    }
                }
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                self.statusMessage = "Camera permission required in System Settings → Privacy & Security → Camera."
            }
        @unknown default:
            break
        }
    }

    public func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isRunning = false
            }
        }
    }

    public func openCameraPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    public func selectDevice(_ device: AVCaptureDevice) {
        settings.preferredCameraUniqueID = device.uniqueID
        configureSession(with: device)
    }

    public func snapshotCurrentCIImage() -> CIImage? {
        frameLock.lock()
        defer { frameLock.unlock() }
        return latestFullResCIImage
    }

    private func setupHotPlugObservers() {
        let connected = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasConnectedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let connectedDevice = notification.object as? AVCaptureDevice
            self.refreshDevices(newlyConnected: connectedDevice)
        }

        let disconnected = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.wasDisconnectedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let disconnectedDevice = notification.object as? AVCaptureDevice
            self.handleDisconnected(device: disconnectedDevice)
        }

        observers = [connected, disconnected]
    }

    private func discoverVideoDevices() -> [AVCaptureDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.external, .builtInWideAngleCamera, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.sorted { lhs, rhs in
            let lIPEVO = Self.isIPEVO(lhs)
            let rIPEVO = Self.isIPEVO(rhs)
            if lIPEVO != rIPEVO { return lIPEVO }
            return lhs.localizedName < rhs.localizedName
        }
    }

    private func refreshDevicesAndStart() {
        refreshDevices(newlyConnected: nil)
    }

    private func refreshDevices(newlyConnected: AVCaptureDevice?) {
        let devices = discoverVideoDevices()
        DispatchQueue.main.async {
            self.availableDevices = devices
        }

        if let newlyConnected, Self.isIPEVO(newlyConnected) {
            configureSession(with: newlyConnected)
            return
        }

        if let current = selectedDevice, devices.contains(where: { $0.uniqueID == current.uniqueID }), session.isRunning {
            return
        }

        if let ipevo = devices.first(where: { Self.isIPEVO($0) }) {
            configureSession(with: ipevo)
        } else if let preferred = devices.first(where: { $0.uniqueID == settings.preferredCameraUniqueID }) {
            configureSession(with: preferred)
        } else if let first = devices.first {
            configureSession(with: first)
        } else {
            DispatchQueue.main.async {
                self.selectedDevice = nil
                self.latestPreviewImage = nil
                self.statusMessage = "No camera detected. Plug in your IPEVO Point 2 View."
            }
        }
    }

    private func handleDisconnected(device: AVCaptureDevice?) {
        let devices = discoverVideoDevices()
        DispatchQueue.main.async {
            self.availableDevices = devices
        }
        if let device, device.uniqueID == selectedDevice?.uniqueID {
            refreshDevices(newlyConnected: nil)
        }
    }

    private func configureSession(with device: AVCaptureDevice) {
        sessionQueue.async { [weak self] in
            guard let self else { return }

            if self.session.isRunning {
                self.session.stopRunning()
            }

            self.session.beginConfiguration()
            if let existingInput = self.activeInput {
                self.session.removeInput(existingInput)
                self.activeInput = nil
            }

            do {
                let input = try AVCaptureDeviceInput(device: device)
                if self.session.canAddInput(input) {
                    self.session.addInput(input)
                    self.activeInput = input
                }

                self.selectHighestResolutionFormat(for: device)

                if !self.session.outputs.contains(self.videoOutput) {
                    self.videoOutput.videoSettings = [
                        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                    ]
                    self.videoOutput.alwaysDiscardsLateVideoFrames = true
                    self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                    if self.session.canAddOutput(self.videoOutput) {
                        self.session.addOutput(self.videoOutput)
                    }
                }

                self.session.commitConfiguration()
                self.session.startRunning()

                DispatchQueue.main.async {
                    self.selectedDevice = device
                    self.isRunning = self.session.isRunning
                    self.statusMessage = Self.isIPEVO(device)
                        ? "IPEVO Point 2 View Ready"
                        : "Using \(device.localizedName)"
                }
            } catch {
                self.session.commitConfiguration()
                DispatchQueue.main.async {
                    self.isRunning = false
                    self.statusMessage = "Camera error: \(error.localizedDescription)"
                }
            }
        }
    }

    private func selectHighestResolutionFormat(for device: AVCaptureDevice) {
        let formats = device.formats
        var bestFormat: AVCaptureDevice.Format?
        var bestPixels: Int32 = 0

        for format in formats {
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let pixels = dims.width * dims.height
            let maxFPS = format.videoSupportedFrameRateRanges.map { $0.maxFrameRate }.max() ?? 0
            if maxFPS >= 15, pixels > bestPixels {
                bestPixels = pixels
                bestFormat = format
            }
        }

        // Fallback if all formats are < 15fps
        if bestFormat == nil {
            bestFormat = formats.max { a, b in
                let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription)
                let db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
                return (da.width * da.height) < (db.width * db.height)
            }
        }

        guard let chosen = bestFormat else { return }
        do {
            try device.lockForConfiguration()
            device.activeFormat = chosen
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            device.unlockForConfiguration()
        } catch {
            // Non-fatal: continue with default device format
        }
    }

    public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var ciImage = CIImage(cvPixelBuffer: pixelBuffer)

        ciImage = applyOrientation(ciImage, rotationDegrees: settings.rotationDegrees, mirror: settings.mirrorHorizontal)
        // Normalize origin to (0, 0) after rotation/flip
        let extent = ciImage.extent
        if extent.origin.x != 0 || extent.origin.y != 0 {
            ciImage = ciImage.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
        }

        frameLock.lock()
        latestFullResCIImage = ciImage
        frameLock.unlock()

        if let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) {
            DispatchQueue.main.async { [weak self] in
                self?.latestPreviewImage = cgImage
            }
        }

        onFrameReceived?(ciImage)
    }

    private func applyOrientation(_ image: CIImage, rotationDegrees: Int, mirror: Bool) -> CIImage {
        var result = image
        if mirror {
            result = result.oriented(.upMirrored)
        }
        let normalized = ((rotationDegrees % 360) + 360) % 360
        switch normalized {
        case 90:
            result = result.oriented(.right)
        case 180:
            result = result.oriented(.down)
        case 270:
            result = result.oriented(.left)
        default:
            break
        }
        return result
    }
}
