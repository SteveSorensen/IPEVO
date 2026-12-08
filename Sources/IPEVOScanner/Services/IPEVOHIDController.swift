import AppKit
import Foundation
import IOKit
import IOKit.hid

public final class IPEVOHIDController: ObservableObject {
    public static let ipevoVendorID = 0x1778   // 6008
    public static let p2vProductID = 0x0204    // 516

    public enum LearningTarget: Equatable {
        case snapshot
        case focus
    }

    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var deviceName: String = "Not Connected"
    @Published public private(set) var permissionDenied: Bool = false
    @Published public private(set) var recentPackets: [HIDPacketLog] = []
    @Published public var learningTarget: LearningTarget? = nil

    public var onSnapshotButton: (() -> Void)?
    public var onFocusButton: (() -> Void)?

    private let settings: AppSettings
    private var manager: IOHIDManager?
    private var activeDevice: IOHIDDevice?
    private var reportBuffer: UnsafeMutablePointer<UInt8>?
    private let reportBufferSize = 64

    private var lastTriggerTime: Date = .distantPast
    private var lastPacketHex: String = ""

    public init(settings: AppSettings) {
        self.settings = settings
    }

    deinit {
        stop()
    }

    public func start() {
        guard manager == nil else { return }

        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDVendorIDKey as String: Self.ipevoVendorID,
            kIOHIDProductIDKey as String: Self.p2vProductID
        ]
        IOHIDManagerSetDeviceMatching(hidManager, matching as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, { ctx, _, _, device in
            guard let ctx else { return }
            let controller = Unmanaged<IPEVOHIDController>.fromOpaque(ctx).takeUnretainedValue()
            controller.handleDeviceMatched(device)
        }, context)

        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, { ctx, _, _, device in
            guard let ctx else { return }
            let controller = Unmanaged<IPEVOHIDController>.fromOpaque(ctx).takeUnretainedValue()
            controller.handleDeviceRemoved(device)
        }, context)

        IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))

        if result == kIOReturnNotPermitted {
            DispatchQueue.main.async {
                self.permissionDenied = true
                self.isConnected = false
            }
        } else if result != kIOReturnSuccess {
            appendLog(reportID: 0, hexBytes: String(format: "ERR 0x%08X", result), note: "IOHIDManagerOpen failed")
        } else {
            DispatchQueue.main.async {
                self.permissionDenied = false
            }
        }

        self.manager = hidManager
    }

    public func stop() {
        if let device = activeDevice, let buffer = reportBuffer {
            IOHIDDeviceRegisterInputReportCallback(device, buffer, CFIndex(reportBufferSize), nil, nil)
        }
        if let buffer = reportBuffer {
            buffer.deallocate()
            reportBuffer = nil
        }
        activeDevice = nil

        if let hidManager = manager {
            IOHIDManagerUnscheduleFromRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(hidManager, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
        isConnected = false
    }

    public func openInputMonitoringPreferences() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @discardableResult
    public func sendAutofocusCommand() -> Bool {
        guard let device = activeDevice else {
            appendLog(reportID: 0x02, hexBytes: "02 79 04 00 00", note: "Focus command skipped (no HID device)")
            return false
        }
        let payload: [UInt8] = [0x02, 0x79, 0x04, 0x00, 0x00]
        let status = payload.withUnsafeBufferPointer { ptr -> IOReturn in
            guard let base = ptr.baseAddress else { return kIOReturnBadArgument }
            return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(0x02), base, CFIndex(payload.count))
        }
        let hex = Self.formatHex(payload)
        if status == kIOReturnSuccess {
            appendLog(reportID: 0x02, hexBytes: hex, note: "Sent autofocus command")
            return true
        } else {
            appendLog(reportID: 0x02, hexBytes: hex, note: String(format: "Focus command failed (0x%08X)", status))
            return false
        }
    }

    private func handleDeviceMatched(_ device: IOHIDDevice) {
        activeDevice = device
        let product = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? "IPEVO Point 2 View"

        if reportBuffer == nil {
            reportBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: reportBufferSize)
            reportBuffer?.initialize(repeating: 0, count: reportBufferSize)
        }

        if let buffer = reportBuffer {
            let context = Unmanaged.passUnretained(self).toOpaque()
            IOHIDDeviceRegisterInputReportCallback(
                device,
                buffer,
                CFIndex(reportBufferSize),
                { ctx, _, _, _, reportID, report, reportLength in
                    guard let ctx, reportLength > 0 else { return }
                    let controller = Unmanaged<IPEVOHIDController>.fromOpaque(ctx).takeUnretainedValue()
                    let bytes = Array(UnsafeBufferPointer(start: report, count: Int(reportLength)))
                    controller.handleInputReport(reportID: UInt8(reportID & 0xFF), bytes: bytes)
                },
                context
            )
        }

        DispatchQueue.main.async {
            self.isConnected = true
            self.permissionDenied = false
            self.deviceName = product
        }
        appendLog(reportID: 0, hexBytes: "CONNECTED", note: product)
    }

    private func handleDeviceRemoved(_ device: IOHIDDevice) {
        if activeDevice == device {
            activeDevice = nil
            DispatchQueue.main.async {
                self.isConnected = false
                self.deviceName = "Disconnected"
            }
            appendLog(reportID: 0, hexBytes: "DISCONNECTED", note: "USB HID removed")
        }
    }

    private func handleInputReport(reportID: UInt8, bytes: [UInt8]) {
        let hex = Self.formatHex(bytes)
        let hasNonZeroPayload = bytes.dropFirst().contains(where: { $0 != 0 })

        DispatchQueue.main.async {
            // Learning mode
            if let target = self.learningTarget {
                if hasNonZeroPayload || bytes.first != 0 {
                    switch target {
                    case .snapshot:
                        self.settings.snapshotHIDHex = hex
                        self.appendLog(reportID: reportID, hexBytes: hex, note: "Learned as Snapshot Button")
                    case .focus:
                        self.settings.focusHIDHex = hex
                        self.appendLog(reportID: reportID, hexBytes: hex, note: "Learned as Focus Button")
                    }
                    self.learningTarget = nil
                    self.lastPacketHex = hex
                    return
                }
            }

            let now = Date()
            let isNewPress = (hex != self.lastPacketHex) || (now.timeIntervalSince(self.lastTriggerTime) > 0.35)
            self.lastPacketHex = hex

            if !hasNonZeroPayload && self.settings.snapshotHIDHex.isEmpty && self.settings.focusHIDHex.isEmpty {
                self.appendLog(reportID: reportID, hexBytes: hex, note: "Idle/Release")
                return
            }

            guard isNewPress, now.timeIntervalSince(self.lastTriggerTime) > 0.35 else {
                self.appendLog(reportID: reportID, hexBytes: hex, note: "Debounced")
                return
            }

            if !self.settings.snapshotHIDHex.isEmpty && hex == self.settings.snapshotHIDHex {
                self.lastTriggerTime = now
                self.appendLog(reportID: reportID, hexBytes: hex, note: "Snapshot Button")
                if NSApp.isActive || self.settings.captureWhenUnfocused {
                    self.onSnapshotButton?()
                }
            } else if !self.settings.focusHIDHex.isEmpty && hex == self.settings.focusHIDHex {
                self.lastTriggerTime = now
                self.appendLog(reportID: reportID, hexBytes: hex, note: "Focus Button")
                self.onFocusButton?()
            } else if self.settings.snapshotHIDHex.isEmpty && reportID == 0x01 && hasNonZeroPayload {
                self.lastTriggerTime = now
                self.appendLog(reportID: reportID, hexBytes: hex, note: "Auto-detected Snapshot")
                if NSApp.isActive || self.settings.captureWhenUnfocused {
                    self.onSnapshotButton?()
                }
            } else {
                self.appendLog(reportID: reportID, hexBytes: hex, note: "Input Report")
            }
        }
    }

    private func appendLog(reportID: UInt8, hexBytes: String, note: String) {
        let entry = HIDPacketLog(reportID: reportID, hexBytes: hexBytes, note: note)
        DispatchQueue.main.async {
            self.recentPackets.insert(entry, at: 0)
            if self.recentPackets.count > 50 {
                self.recentPackets.removeLast(self.recentPackets.count - 50)
            }
        }
    }

    public static func formatHex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
