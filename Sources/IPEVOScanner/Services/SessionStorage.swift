import AppKit
import CoreImage
import Foundation

public enum SessionStorageError: LocalizedError {
    case imageEncodingFailed
    case imageLoadFailed

    public var errorDescription: String? {
        switch self {
        case .imageEncodingFailed: return "Failed to encode captured page as JPEG."
        case .imageLoadFailed: return "Failed to load captured page from /tmp."
        }
    }
}

public final class SessionStorage: ObservableObject {
    @Published public private(set) var currentSessionDir: URL?
    private var nextSequenceNumber: Int = 1
    private let fileManager = FileManager.default
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    public init() {}

    public func ensureSessionDirectory() throws -> URL {
        if let dir = currentSessionDir, fileManager.fileExists(atPath: dir.path) {
            return dir
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let suffix = String(UUID().uuidString.prefix(4)).lowercased()
        let dir = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent("ipevo-scan-\(stamp)-\(suffix)", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        currentSessionDir = dir
        nextSequenceNumber = 1
        return dir
    }

    public func savePage(image: NSImage, label: String) throws -> CapturedPage {
        let dir = try ensureSessionDirectory()
        let fileName = String(format: "page-%03d.jpg", nextSequenceNumber)
        nextSequenceNumber += 1
        let fileURL = dir.appendingPathComponent(fileName)

        try writeJPEG(image, to: fileURL, quality: 0.92)
        let thumb = makeThumbnail(from: image, maxDimension: 240)

        return CapturedPage(
            fileURL: fileURL,
            capturedAt: Date(),
            thumbnail: thumb,
            pageLabel: label
        )
    }

    public func rotatePage(_ page: CapturedPage, clockwiseDegrees: Int = 90) throws -> CapturedPage {
        guard let cgImage = loadCGImage(from: page.fileURL) else {
            throw SessionStorageError.imageLoadFailed
        }
        let ciImage = CIImage(cgImage: cgImage)
        let orientation: CGImagePropertyOrientation
        switch ((clockwiseDegrees % 360) + 360) % 360 {
        case 90: orientation = .right
        case 180: orientation = .down
        case 270: orientation = .left
        default: orientation = .up
        }
        let rotated = ciImage.oriented(orientation)
        guard let outCG = ciContext.createCGImage(rotated, from: rotated.extent) else {
            throw SessionStorageError.imageEncodingFailed
        }
        let outImage = NSImage(cgImage: outCG, size: NSSize(width: outCG.width, height: outCG.height))
        try writeJPEG(outImage, to: page.fileURL, quality: 0.92)

        var updated = page
        updated.thumbnail = makeThumbnail(from: outImage, maxDimension: 240)
        updated.rotationApplied = (page.rotationApplied + clockwiseDegrees) % 360
        return updated
    }

    public func deletePage(_ page: CapturedPage) {
        try? fileManager.removeItem(at: page.fileURL)
    }

    public func cleanupSession() {
        if let dir = currentSessionDir {
            try? fileManager.removeItem(at: dir)
        }
        currentSessionDir = nil
        nextSequenceNumber = 1
    }

    private func writeJPEG(_ image: NSImage, to url: URL, quality: CGFloat) throws {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality]) else {
            throw SessionStorageError.imageEncodingFailed
        }
        try jpegData.write(to: url, options: .atomic)
    }

    private func loadCGImage(from url: URL) -> CGImage? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        var rect = NSRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }

    private func makeThumbnail(from image: NSImage, maxDimension: CGFloat) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let scale = min(maxDimension / size.width, maxDimension / size.height, 1.0)
        let targetSize = NSSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        let thumb = NSImage(size: targetSize)
        thumb.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        thumb.unlockFocus()
        return thumb
    }
}
