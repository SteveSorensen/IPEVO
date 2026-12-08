# IPEVO Scanner — Repository Guide

Native macOS SwiftUI document-scanner app for the **IPEVO Point 2 View** USB document camera (`VID 0x1778`, `PID 0x0204`), built to work without proprietary IPEVO drivers or subscriptions.

## Architecture
- `Sources/IPEVOScanner/` (`IPEVOScannerCore` library target):
  - `Models/AppSettings.swift`: UserDefaults-backed settings, OCR presets, HID button hex mappings.
  - `Models/CapturedPage.swift`: Captured page metadata, Vision `NormalizedQuad`, `OCRResult`, `HIDPacketLog`.
  - `Services/CameraManager.swift`: `AVCaptureSession` + `AVCaptureVideoDataOutput`, auto-selects IPEVO, hot-plug detection, highest-res format, live rotation/mirroring.
  - `Services/DocumentFrameDetector.swift`: Throttled `VNDetectDocumentSegmentationRequest` (+ rectangle fallback), quad smoothing, stability state machine for Auto-Capture, `CIPerspectiveCorrection`, image enhancement, 2-page spread splitting.
  - `Services/IPEVOHIDController.swift`: `IOHIDManager` user-space listener for VID `0x1778` / PID `0x0204` (`UsagePage 0xFFA0`), button learning, autofocus output report `[0x02, 0x79, 0x04, 0x00, 0x00]`.
  - `Services/SessionStorage.swift`: Per-session `/tmp/ipevo-scan-*` JPEG storage, rotation, deletion, cleanup.
  - `Services/AGYOCRService.swift`: Async headless `agy -p` runner, YAML frontmatter normalization, `YYYY-MM-DD-<Title>.md` atomic writer.
  - `ViewModels/ScannerViewModel.swift`: `@MainActor` coordinator.
  - `Views/`: SwiftUI workspace (`MainScannerView`, `LivePreviewView`, `PageStripView`, `OCRResultSheet`, `SettingsView`).
- `Sources/IPEVOScannerApp/IPEVOScannerApp.swift`: `@main` app entry point & menu commands.
- `Tests/IPEVOScannerTests/`: XCTest unit tests for `IPEVOScannerCore`.
- `IPEVOScanner.xcodeproj`: Full Xcode project (`SWIFT_VERSION = 5.0`, `MACOSX_DEPLOYMENT_TARGET = 14.0`, non-sandboxed).
- `scripts/build-and-install.sh`: Builds and installs `/Applications/IPEVO Scanner.app` with ad-hoc signing + entitlements.
- `scripts/probe-hid.swift`: Standalone `IOHIDManager` packet logger for `0x1778:0x0204`.

## Key Constraints
- **Swift 5 language mode:** Keep `Package.swift` at `swift-tools-version: 5.9` and `SWIFT_VERSION = 5.0` in Xcode so `IOKit` C callbacks and `AVFoundation` delegates compile cleanly without Swift 6 strict-concurrency friction.
- **Non-sandboxed:** Required so the app can spawn `/Users/Steve/.local/bin/agy`, read USB HID reports via `IOHIDManager`, and write to `/tmp` and `~/Desktop`.
- **Git workflow:** Agents never run `git add`, `git commit`, or `git push`.
