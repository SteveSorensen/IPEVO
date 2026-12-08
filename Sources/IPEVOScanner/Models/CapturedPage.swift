import AppKit
import Foundation

public struct CapturedPage: Identifiable, Equatable {
    public let id: UUID
    public var fileURL: URL
    public let capturedAt: Date
    public var thumbnail: NSImage
    public var pageLabel: String
    public var rotationApplied: Int

    public init(
        id: UUID = UUID(),
        fileURL: URL,
        capturedAt: Date = Date(),
        thumbnail: NSImage,
        pageLabel: String,
        rotationApplied: Int = 0
    ) {
        self.id = id
        self.fileURL = fileURL
        self.capturedAt = capturedAt
        self.thumbnail = thumbnail
        self.pageLabel = pageLabel
        self.rotationApplied = rotationApplied
    }

    public static func == (lhs: CapturedPage, rhs: CapturedPage) -> Bool {
        lhs.id == rhs.id &&
        lhs.fileURL == rhs.fileURL &&
        lhs.pageLabel == rhs.pageLabel &&
        lhs.rotationApplied == rhs.rotationApplied
    }
}

/// Normalized quadrilateral in Vision coordinates (origin at bottom-left, 0...1).
public struct NormalizedQuad: Equatable, Sendable {
    public var topLeft: CGPoint
    public var topRight: CGPoint
    public var bottomRight: CGPoint
    public var bottomLeft: CGPoint

    public init(topLeft: CGPoint, topRight: CGPoint, bottomRight: CGPoint, bottomLeft: CGPoint) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    public var corners: [CGPoint] {
        [topLeft, topRight, bottomRight, bottomLeft]
    }

    /// Converts a Vision-normalized point (bottom-left origin) to a point inside a SwiftUI rect (top-left origin).
    public static func viewPoint(for normalizedPoint: CGPoint, in imageRect: CGRect) -> CGPoint {
        CGPoint(
            x: imageRect.minX + normalizedPoint.x * imageRect.width,
            y: imageRect.minY + (1.0 - normalizedPoint.y) * imageRect.height
        )
    }

    public func viewPoints(in imageRect: CGRect) -> [CGPoint] {
        corners.map { Self.viewPoint(for: $0, in: imageRect) }
    }

    public func maxCornerDelta(to other: NormalizedQuad) -> CGFloat {
        let pairs = zip(corners, other.corners)
        return pairs.reduce(0) { currentMax, pair in
            let dx = pair.0.x - pair.1.x
            let dy = pair.0.y - pair.1.y
            return max(currentMax, hypot(dx, dy))
        }
    }

    public func smoothed(toward target: NormalizedQuad, alpha: CGFloat = 0.35) -> NormalizedQuad {
        func lerp(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(
                x: a.x + (b.x - a.x) * alpha,
                y: a.y + (b.y - a.y) * alpha
            )
        }
        return NormalizedQuad(
            topLeft: lerp(topLeft, target.topLeft),
            topRight: lerp(topRight, target.topRight),
            bottomRight: lerp(bottomRight, target.bottomRight),
            bottomLeft: lerp(bottomLeft, target.bottomLeft)
        )
    }
}

public struct OCRResult: Identifiable, Equatable {
    public let id: UUID
    public let markdown: String
    public let title: String
    public let savedFileURL: URL
    public let pageCount: Int
    public let durationSeconds: TimeInterval

    public init(
        id: UUID = UUID(),
        markdown: String,
        title: String,
        savedFileURL: URL,
        pageCount: Int,
        durationSeconds: TimeInterval
    ) {
        self.id = id
        self.markdown = markdown
        self.title = title
        self.savedFileURL = savedFileURL
        self.pageCount = pageCount
        self.durationSeconds = durationSeconds
    }
}

public struct HIDPacketLog: Identifiable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let reportID: UInt8
    public let hexBytes: String
    public let note: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        reportID: UInt8,
        hexBytes: String,
        note: String = ""
    ) {
        self.id = id
        self.timestamp = timestamp
        self.reportID = reportID
        self.hexBytes = hexBytes
        self.note = note
    }
}
