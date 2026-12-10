import Foundation
import IOKit.hid
import MacroPadKit

/// Taps the pad's HID output interfaces and decodes what each control actually
/// emits, so existing assignments can be discovered by pressing them.
///
/// The config channel (MI_01) is write-only, so observation is the only way to
/// learn what the firmware currently has stored.
final class Learner {
    private var pressedKeys: Set<UInt8> = []
    private var lastConsumer: UInt16 = 0
    private var lastButtons: UInt8 = 0

    func handle(device: IOHIDDevice?, reportID: UInt32) -> (page: Int, usage: Int) {
        guard let device else { return (-1, -1) }
        let page = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int) ?? -1
        let usage = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int) ?? -1
        return (page, usage)
    }

    func consume(device: IOHIDDevice?, reportID: UInt32, bytes: [UInt8]) {
        let identity = handle(device: device, reportID: reportID)
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        FileHandle.standardError.write("[raw] id=\(reportID) page=\(identity.page) usage=\(identity.usage) \(hex)\n".data(using: .utf8)!)

        switch (identity.page, identity.usage) {
        case (1, 6):
            if reportID == 2 {
                decodeConsumer(reportID: reportID, bytes: bytes)
            } else {
                decodeKeyboard(bytes)
            }
        case (1, 2):
            decodeMouse(bytes)
        default:
            break
        }
    }

    private func decodeKeyboard(_ bytes: [UInt8]) {
        guard bytes.count >= 8 else { return }
        let modifiers = bytes[0]
        let usages = Set(bytes[2..<8].filter { $0 != 0 })
        let fresh = usages.subtracting(pressedKeys)
        pressedKeys = usages
        for usage in fresh.sorted() {
            var symbols = ""
            for modifier in Modifier.displayOrder where modifiers & UInt8(modifier.rawValue) != 0 {
                symbols += modifier.symbol
            }
            let label = KeyCatalog.definition(usage: usage)?.label ?? String(format: "0x%02X", usage)
            print("key down:  \(symbols)\(label)      [usage \(String(format: "0x%02X", usage)), mods \(String(format: "0x%02X", modifiers))]")
        }
    }

    private func decodeConsumer(reportID: UInt32, bytes: [UInt8]) {
        guard let value = HIDInputReader.consumerUsage(reportID: reportID, bytes: bytes) else { return }
        guard value != lastConsumer else { return }
        lastConsumer = value
        if value == 0 {
            print("knob:      released")
            return
        }
        let match = MediaAction.allCases.first { UInt16($0.rawValue) == value }
        print("media:     \(match?.label ?? "raw value") [\(String(format: "0x%04X", value))]")
    }

    private func decodeMouse(_ bytes: [UInt8]) {
        guard bytes.count >= 4 else { return }
        let buttons = bytes[0]
        let wheel = Int8(bitPattern: bytes[3])
        let fresh = buttons & ~lastButtons
        lastButtons = buttons
        if fresh & 0x01 != 0 { print("mouse:     left click") }
        if fresh & 0x02 != 0 { print("mouse:     right click") }
        if fresh & 0x04 != 0 { print("mouse:     middle click") }
        if wheel != 0 { print("mouse:     wheel \(wheel > 0 ? "up" : "down")") }
    }
}

nonisolated(unsafe) private let learner = Learner()

private func reportCallback(context: UnsafeMutableRawPointer?, result: IOReturn,
                            sender: UnsafeMutableRawPointer?, type: IOHIDReportType,
                            reportID: UInt32, report: UnsafeMutablePointer<UInt8>,
                            reportLength: CFIndex) {
    let device = sender.map { Unmanaged<IOHIDDevice>.fromOpaque($0).takeUnretainedValue() }
    let bytes = Array(UnsafeBufferPointer(start: report, count: reportLength))
    learner.consume(device: device, reportID: reportID, bytes: bytes)
}

private func listDevices() {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    let match: [String: Any] = [
        kIOHIDVendorIDKey: Int(MacroPadDevice.vendorID),
        kIOHIDProductIDKey: Int(MacroPadDevice.productID),
    ]
    IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
    guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, !devices.isEmpty else {
        print("no macropad HID devices visible")
        return
    }
    print("macropad HID interfaces (\(devices.count)):")
    for device in devices {
        let page = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int) ?? -1
        let usage = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? Int) ?? -1
        let name = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? "(no name)"
        print("  usagePage \(page) usage \(usage)  \(name)")
    }
}

let arguments = Set(CommandLine.arguments.dropFirst())
if arguments.contains("--list") {
    listDevices()
    exit(0)
}

print("Watching the macropad. Press a key or turn the knob — Ctrl-C to stop.")
print("(If nothing appears, grant Input Monitoring to your terminal in System Settings → Privacy & Security.)")

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [
    kIOHIDVendorIDKey: Int(MacroPadDevice.vendorID),
    kIOHIDProductIDKey: Int(MacroPadDevice.productID),
] as CFDictionary)
IOHIDManagerRegisterInputReportCallback(manager, reportCallback, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
if openResult != kIOReturnSuccess {
    print("could not open HID manager: 0x\(String(openResult, radix: 16))")
    exit(1)
}
CFRunLoopRun()
