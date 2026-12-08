# IPEVO Scanner — Progress Log

## Now
- **2026-12-08:** Redesigned the main window UI (`StudioTheme`, `hiddenTitleBar` studio header, dark optical viewfinder stage, docked optical control rail, tactile capture deck, high-contrast HUD pills, and refined inspector sidebar).
  - `swift test`: 5/5 tests passed (`IPEVOScannerTests`).
  - `./scripts/build-and-install.sh`: `xcodebuild` Release build succeeded, installed `/Applications/IPEVO Scanner.app`, and `codesign --verify --deep --strict` passed.
  - Relaunched `/Applications/IPEVO Scanner.app`.

## Next
- Visually inspect the updated studio layout on your screen, test live scanning + `agy -p` OCR, and calibrate physical buttons in **Settings → Hardware Buttons** if needed.
