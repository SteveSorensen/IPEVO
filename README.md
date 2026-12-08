# IPEVO Scanner

A native macOS SwiftUI document-scanner application for the **IPEVO Point 2 View** USB document camera (`VID 0x1778`, `PID 0x0204`), using macOS built-in frameworks (`AVFoundation`, `Vision`, `CoreImage`, `IOKit`) and `agy` for AI-powered OCR to clean Markdown.

## Features
- **No proprietary drivers needed:** Reads physical camera buttons directly in user space via `IOHIDManager` (USB HID `UsagePage 0xFFA0`), with a built-in HID packet monitor & button learner in **Settings → Hardware Buttons**.
- **Live preview & Auto-Frame:** Uses Apple's `VNDetectDocumentSegmentationRequest` to highlight and perspective-deskew pages automatically, with a one-click **Full Frame** fallback and **2-Page Spread** splitter for open books/notebooks.
- **Multi-page notebook scanning:** Captures pages into `/tmp/ipevo-scan-*` with a live thumbnail strip (rotate, reorder, delete, Quick Look zoom) until you click **Done & OCR**.
- **Optional hands-free Auto-Capture:** Automatically snaps when a newly turned page holds steady.
- **Clean Markdown output via `agy -p`:** Combines all captured pages into a structured `.md` file with YAML frontmatter in `~/Desktop`, then cleans up `/tmp` automatically on success.

## Keyboard Shortcuts
- `Space` or `⌘K` — Capture Page
- `⌘↩` — Done & OCR
- `⌘R` — Rotate Live Preview 90°
- `⌘⌫` — Remove Last Captured Page
- `⌘,` — Open Settings

## Calibrating Physical Buttons
1. Open **IPEVO Scanner** → **Settings (`⌘,`)** → **Hardware Buttons**.
2. Grant **Input Monitoring** permission if prompted by macOS.
3. Click **Learn Snapshot Button** and press the physical Snapshot button on your IPEVO Point 2 View (same for **Learn Focus Button** if your unit sends a HID report for Focus).
4. You can also inspect raw HID packets in Terminal via:
   ```bash
   swift scripts/probe-hid.swift
   ```

## Build & Install
```bash
./scripts/build-and-install.sh
```
This builds the release binary, assembles `/Applications/IPEVO Scanner.app`, and applies ad-hoc signing with camera/USB entitlements. You can also open `IPEVOScanner.xcodeproj` directly in Xcode.
