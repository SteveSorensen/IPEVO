import CoreImage
import XCTest
@testable import IPEVOScannerCore

final class IPEVOScannerTests: XCTestCase {
    func testSanitizeFilenameAndDeduplication() throws {
        XCTAssertEqual(AGYOCRService.sanitizeFilename("Meeting Notes: Q4 / Budget!"), "Meeting-Notes-Q4-Budget")
        XCTAssertEqual(AGYOCRService.sanitizeFilename("   "), "Scanned-Document")

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ipevo-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let first = AGYOCRService.uniqueOutputURL(in: tempDir, dateString: "2026-12-08", title: "Lab Notes")
        XCTAssertEqual(first.lastPathComponent, "2026-12-08-Lab-Notes.md")

        try Data("test".utf8).write(to: first)
        let second = AGYOCRService.uniqueOutputURL(in: tempDir, dateString: "2026-12-08", title: "Lab Notes")
        XCTAssertEqual(second.lastPathComponent, "2026-12-08-Lab-Notes-2.md")
    }

    func testStripMarkdownFencesAndParseTitle() {
        let wrapped = """
        ```markdown
        ---
        title: "Physics Lecture 12"
        date: 2026-12-08
        pages: 2
        ---

        # Kinematics
        ```
        """
        let stripped = AGYOCRService.stripMarkdownFences(wrapped)
        XCTAssertTrue(stripped.hasPrefix("---"))
        XCTAssertFalse(stripped.contains("```"))
        XCTAssertEqual(AGYOCRService.parseFrontmatterTitle(stripped), "Physics Lecture 12")
    }

    func testEnsureFrontmatterPrependsWhenMissing() {
        let raw = "# Plain Heading\n\nSome text."
        let withFM = AGYOCRService.ensureFrontmatter(markdown: raw, title: "Plain Note", date: "2026-12-08", pageCount: 1)
        XCTAssertTrue(withFM.hasPrefix("---\ntitle: \"Plain Note\""))
        XCTAssertTrue(withFM.contains("# Plain Heading"))
    }

    func testExpandedQuadClampsWithinUnitBounds() {
        let quad = NormalizedQuad(
            topLeft: CGPoint(x: 0.005, y: 0.995),
            topRight: CGPoint(x: 0.995, y: 0.995),
            bottomRight: CGPoint(x: 0.995, y: 0.005),
            bottomLeft: CGPoint(x: 0.005, y: 0.005)
        )
        let expanded = DocumentFrameDetector.expandedAndClamped(quad, margin: 0.05)
        for pt in expanded.corners {
            XCTAssertGreaterThanOrEqual(pt.x, 0.0)
            XCTAssertLessThanOrEqual(pt.x, 1.0)
            XCTAssertGreaterThanOrEqual(pt.y, 0.0)
            XCTAssertLessThanOrEqual(pt.y, 1.0)
        }
    }

    func testSplitTwoPageSpreadDimensions() {
        let image = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 1000, height: 800))
        let halves = DocumentFrameDetector.splitTwoPageSpread(image)
        XCTAssertEqual(halves.count, 2)
        XCTAssertEqual(halves[0].extent.width, 515, accuracy: 0.5)
        XCTAssertEqual(halves[1].extent.width, 515, accuracy: 0.5)
        XCTAssertEqual(halves[0].extent.height, 800, accuracy: 0.5)
        XCTAssertEqual(halves[1].extent.height, 800, accuracy: 0.5)
    }
}
