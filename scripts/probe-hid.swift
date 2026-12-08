#!/usr/bin/env swift
import Foundation
import IOKit
import IOKit.hid

let vendorID = 0x1778
let productID = 0x0204

print("Listening for IPEVO Point 2 View HID reports (VID 0x1778, PID 0x0204)...")
print("Press physical buttons on your camera. Press Ctrl+C to exit.\n")

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let matching: [String: Any] = [
    kIOHIDVendorIDKey as String: vendorID,
    kIOHIDProductIDKey as String: productID
]
IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)

final class ProbeContext {
    var buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    init() { buffer.initialize(repeating: 0, count: 64) }
    deinit { buffer.deallocate() }
}

let probeCtx = ProbeContext()
let rawCtx = Unmanaged.passUnretained(probeCtx).toOpaque()

IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
    guard let ctx else { return }
    let state = Unmanaged<ProbeContext>.fromOpaque(ctx).takeUnretainedValue()
    let name = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? "IPEVO"
    print("Connected: \(name)")

    IOHIDDeviceRegisterInputReportCallback(device, state.buffer, 64, { _, _, _, _, reportID, report, len in
        guard len > 0 else { return }
        let bytes = Array(UnsafeBufferPointer(start: report, count: Int(len)))
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        print(String(format: "[Report 0x%02X] (%d bytes): %@", reportID & 0xFF, len, hex))
    }, ctx)
}, rawCtx)

IOHIDManagerRegisterDeviceRemovalCallback(manager, { _, _, _, _ in
    print("Disconnected.")
}, nil)

IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
let status = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if status == kIOReturnNotPermitted {
    fputs("Error: Input Monitoring permission denied (kIOReturnNotPermitted).\n", stderr)
    fputs("Grant Terminal/iTerm permission in System Settings -> Privacy & Security -> Input Monitoring.\n", stderr)
    exit(1)
} else if status != kIOReturnSuccess {
    fputs(String(format: "IOHIDManagerOpen failed: 0x%08X\n", status), stderr)
    exit(1)
}

RunLoop.main.run()
