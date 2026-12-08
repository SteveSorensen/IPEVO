import Foundation
import Combine

public enum ScanMode: String, CaseIterable, Identifiable, Codable {
    case multiPage = "multiPage"
    case singlePage = "singlePage"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .multiPage: return "Multi-Page"
        case .singlePage: return "Single Page"
        }
    }
}

public enum FramingMode: String, CaseIterable, Identifiable, Codable {
    case autoFrame = "autoFrame"
    case fullFrame = "fullFrame"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .autoFrame: return "Auto-Frame"
        case .fullFrame: return "Full Frame"
        }
    }
}

public enum ImageEnhancementMode: String, CaseIterable, Identifiable, Codable {
    case color = "color"
    case documentEnhance = "documentEnhance"
    case grayscale = "grayscale"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .color: return "Color"
        case .documentEnhance: return "Document"
        case .grayscale: return "Grayscale"
        }
    }
}

public enum OCRPreset: String, CaseIterable, Identifiable, Codable {
    case generalDocument = "generalDocument"
    case handwrittenNotebook = "handwrittenNotebook"
    case tablesAndForms = "tablesAndForms"
    case receiptInvoice = "receiptInvoice"
    case custom = "custom"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .generalDocument: return "General Document"
        case .handwrittenNotebook: return "Handwritten Notebook"
        case .tablesAndForms: return "Tables & Forms"
        case .receiptInvoice: return "Receipt / Invoice"
        case .custom: return "Custom"
        }
    }

    public var defaultPromptInstruction: String {
        switch self {
        case .generalDocument:
            return "Transcribe all printed text faithfully, preserving headings, paragraphs, bulleted/numbered lists, and section structure."
        case .handwrittenNotebook:
            return "Carefully transcribe handwritten notebook pages. Preserve headings, date headers, bullet points, indented sub-notes, checkboxes (- [ ] / - [x]), underlined emphasis, and describe any sketches/diagrams as *[Diagram: ...]*."
        case .tablesAndForms:
            return "Transcribe structured forms and tabular data accurately using clean GitHub-flavored Markdown tables and labeled key-value pairs."
        case .receiptInvoice:
            return "Extract merchant/vendor, date, line items with quantities and prices in a Markdown table, subtotal, tax, total, and payment details."
        case .custom:
            return "Transcribe all text cleanly into structured Markdown."
        }
    }
}

public final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    private enum Keys {
        static let rotationDegrees = "ipevo.rotationDegrees"
        static let mirrorHorizontal = "ipevo.mirrorHorizontal"
        static let scanMode = "ipevo.scanMode"
        static let framingMode = "ipevo.framingMode"
        static let twoPageSpread = "ipevo.twoPageSpread"
        static let imageMode = "ipevo.imageMode"
        static let autoCaptureEnabled = "ipevo.autoCaptureEnabled"
        static let autoCaptureHoldSeconds = "ipevo.autoCaptureHoldSeconds"
        static let playShutterSound = "ipevo.playShutterSound"
        static let captureWhenUnfocused = "ipevo.captureWhenUnfocused"
        static let snapshotHIDHex = "ipevo.snapshotHIDHex"
        static let focusHIDHex = "ipevo.focusHIDHex"
        static let agyPath = "ipevo.agyPath"
        static let agyModel = "ipevo.agyModel"
        static let ocrPreset = "ipevo.ocrPreset"
        static let customOCRPrompt = "ipevo.customOCRPrompt"
        static let outputDirectoryPath = "ipevo.outputDirectoryPath"
        static let preferredCameraUniqueID = "ipevo.preferredCameraUniqueID"
    }

    @Published public var rotationDegrees: Int {
        didSet { defaults.set(rotationDegrees, forKey: Keys.rotationDegrees) }
    }
    @Published public var mirrorHorizontal: Bool {
        didSet { defaults.set(mirrorHorizontal, forKey: Keys.mirrorHorizontal) }
    }
    @Published public var scanMode: ScanMode {
        didSet { defaults.set(scanMode.rawValue, forKey: Keys.scanMode) }
    }
    @Published public var framingMode: FramingMode {
        didSet { defaults.set(framingMode.rawValue, forKey: Keys.framingMode) }
    }
    @Published public var twoPageSpread: Bool {
        didSet { defaults.set(twoPageSpread, forKey: Keys.twoPageSpread) }
    }
    @Published public var imageMode: ImageEnhancementMode {
        didSet { defaults.set(imageMode.rawValue, forKey: Keys.imageMode) }
    }
    @Published public var autoCaptureEnabled: Bool {
        didSet { defaults.set(autoCaptureEnabled, forKey: Keys.autoCaptureEnabled) }
    }
    @Published public var autoCaptureHoldSeconds: Double {
        didSet { defaults.set(autoCaptureHoldSeconds, forKey: Keys.autoCaptureHoldSeconds) }
    }
    @Published public var playShutterSound: Bool {
        didSet { defaults.set(playShutterSound, forKey: Keys.playShutterSound) }
    }
    @Published public var captureWhenUnfocused: Bool {
        didSet { defaults.set(captureWhenUnfocused, forKey: Keys.captureWhenUnfocused) }
    }
    @Published public var snapshotHIDHex: String {
        didSet { defaults.set(snapshotHIDHex, forKey: Keys.snapshotHIDHex) }
    }
    @Published public var focusHIDHex: String {
        didSet { defaults.set(focusHIDHex, forKey: Keys.focusHIDHex) }
    }
    @Published public var agyPath: String {
        didSet { defaults.set(agyPath, forKey: Keys.agyPath) }
    }
    @Published public var agyModel: String {
        didSet { defaults.set(agyModel, forKey: Keys.agyModel) }
    }
    @Published public var ocrPreset: OCRPreset {
        didSet { defaults.set(ocrPreset.rawValue, forKey: Keys.ocrPreset) }
    }
    @Published public var customOCRPrompt: String {
        didSet { defaults.set(customOCRPrompt, forKey: Keys.customOCRPrompt) }
    }
    @Published public var outputDirectoryPath: String {
        didSet { defaults.set(outputDirectoryPath, forKey: Keys.outputDirectoryPath) }
    }
    @Published public var preferredCameraUniqueID: String {
        didSet { defaults.set(preferredCameraUniqueID, forKey: Keys.preferredCameraUniqueID) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let rot = defaults.object(forKey: Keys.rotationDegrees) as? Int ?? 0
        self.rotationDegrees = [0, 90, 180, 270].contains(rot) ? rot : 0
        self.mirrorHorizontal = defaults.object(forKey: Keys.mirrorHorizontal) as? Bool ?? false
        self.scanMode = ScanMode(rawValue: defaults.string(forKey: Keys.scanMode) ?? "") ?? .multiPage
        self.framingMode = FramingMode(rawValue: defaults.string(forKey: Keys.framingMode) ?? "") ?? .autoFrame
        self.twoPageSpread = defaults.object(forKey: Keys.twoPageSpread) as? Bool ?? false
        self.imageMode = ImageEnhancementMode(rawValue: defaults.string(forKey: Keys.imageMode) ?? "") ?? .color
        self.autoCaptureEnabled = defaults.object(forKey: Keys.autoCaptureEnabled) as? Bool ?? false
        let hold = defaults.object(forKey: Keys.autoCaptureHoldSeconds) as? Double ?? 1.2
        self.autoCaptureHoldSeconds = min(max(hold, 0.5), 3.0)
        self.playShutterSound = defaults.object(forKey: Keys.playShutterSound) as? Bool ?? true
        self.captureWhenUnfocused = defaults.object(forKey: Keys.captureWhenUnfocused) as? Bool ?? true
        self.snapshotHIDHex = defaults.string(forKey: Keys.snapshotHIDHex) ?? ""
        self.focusHIDHex = defaults.string(forKey: Keys.focusHIDHex) ?? ""
        self.agyPath = defaults.string(forKey: Keys.agyPath) ?? Self.defaultAgyPath()
        self.agyModel = defaults.string(forKey: Keys.agyModel) ?? ""
        self.ocrPreset = OCRPreset(rawValue: defaults.string(forKey: Keys.ocrPreset) ?? "") ?? .handwrittenNotebook
        self.customOCRPrompt = defaults.string(forKey: Keys.customOCRPrompt) ?? OCRPreset.custom.defaultPromptInstruction

        let defaultDesktop = (NSHomeDirectory() as NSString).appendingPathComponent("Desktop")
        self.outputDirectoryPath = defaults.string(forKey: Keys.outputDirectoryPath) ?? defaultDesktop
        self.preferredCameraUniqueID = defaults.string(forKey: Keys.preferredCameraUniqueID) ?? ""
    }

    public var effectiveOCRInstruction: String {
        if ocrPreset == .custom {
            let trimmed = customOCRPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? OCRPreset.custom.defaultPromptInstruction : trimmed
        }
        return ocrPreset.defaultPromptInstruction
    }

    public func rotateClockwise90() {
        rotationDegrees = (rotationDegrees + 90) % 360
    }

    public static func defaultAgyPath() -> String {
        let candidates = [
            (NSHomeDirectory() as NSString).appendingPathComponent(".local/bin/agy"),
            "/Users/Steve/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ]
        for candidate in candidates {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return "/Users/Steve/.local/bin/agy"
    }
}
