#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="IPEVO Scanner.app"
DEST_APP="/Applications/${APP_NAME}"
ENTITLEMENTS="${REPO_DIR}/Resources/IPEVOScanner.entitlements"
INFO_PLIST="${REPO_DIR}/Resources/Info.plist"
ICON_FILE="${REPO_DIR}/Resources/AppIcon.icns"

echo "Building IPEVO Scanner from ${REPO_DIR}..."

# Prefer xcodebuild when full Xcode is selected and usable
if xcode-select -p 2>/dev/null | grep -q "Xcode.app" && xcodebuild -version >/dev/null 2>&1; then
    echo "Using xcodebuild..."
    DERIVED_DATA="${REPO_DIR}/.build/XcodeDerived"
    xcodebuild \
        -project "${REPO_DIR}/IPEVOScanner.xcodeproj" \
        -scheme "IPEVO Scanner" \
        -configuration Release \
        -derivedDataPath "${DERIVED_DATA}" \
        build

    BUILT_APP="${DERIVED_DATA}/Build/Products/Release/${APP_NAME}"
    if [[ ! -d "${BUILT_APP}" ]]; then
        echo "Error: Built app not found at ${BUILT_APP}" >&2
        exit 1
    fi
    rm -rf "${DEST_APP}"
    cp -R "${BUILT_APP}" "${DEST_APP}"
else
    echo "Using swift build -c release..."
    cd "${REPO_DIR}"
    swift build -c release
    BIN_DIR="$(swift build -c release --show-bin-path)"
    BINARY="${BIN_DIR}/IPEVOScanner"
    if [[ ! -x "${BINARY}" ]]; then
        echo "Error: Compiled binary not found at ${BINARY}" >&2
        exit 1
    fi

    rm -rf "${DEST_APP}"
    mkdir -p "${DEST_APP}/Contents/MacOS" "${DEST_APP}/Contents/Resources"
    cp "${BINARY}" "${DEST_APP}/Contents/MacOS/IPEVOScanner"
    chmod +x "${DEST_APP}/Contents/MacOS/IPEVOScanner"
    cp "${INFO_PLIST}" "${DEST_APP}/Contents/Info.plist"
    if [[ -f "${ICON_FILE}" ]]; then
        cp "${ICON_FILE}" "${DEST_APP}/Contents/Resources/AppIcon.icns"
    fi
fi

echo "Signing ${DEST_APP}..."
codesign --force --sign - \
    --identifier "com.stevesorensen.ipevoscanner" \
    --entitlements "${ENTITLEMENTS}" \
    "${DEST_APP}"

echo "Verifying code signature..."
codesign --verify --deep --strict "${DEST_APP}"

echo "Installed: ${DEST_APP}"
