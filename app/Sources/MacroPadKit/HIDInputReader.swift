import Foundation
import IOKit.hid

/// Listens to what the pad actually emits, so the app can show a control's
/// real current behaviour instead of guessing.
///
/// Lifetime rules learned the hard way (crash 24F3D90B):
///  * the callback context is a retained box, never an unretained `self`;
///  * the reader is never deallocated from inside its own callback;
///  * the callback is unregistered before the manager is closed.
public final class HIDInputReader {
    public struct Capture: Equatable {
        public enum Kind: Equatable { case key, media, mouseButton, wheel }
        public let kind: Kind
        public let usage: UInt32
        public let modifiers: Set<Modifier>
        public let direction: Int

        package init(kind: Kind, usage: UInt32, modifiers: Set<Modifier>, direction: Int) {
            self.kind = kind
            self.usage = usage
            self.modifiers = modifiers
            self.direction = direction
        }
    }

    /// Input Monitoring (kIOHIDRequestTypeListenEvent) is a different grant from
    /// Accessibility: reading keystrokes needs this one. Asking via IOHIDRequestAccess
    /// is what makes macOS show its prompt instead of silently denying.
    public static var inputMonitoringGranted: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// Returns the status after the prompt (true only if already granted).
    @discardableResult
    public static func requestInputMonitoring() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        return inputMonitoringGranted
    }

    public enum ListenerError: LocalizedError {
        case notPermitted
        case openFailed(Int32)

        public var errorDescription: String? {
            switch self {
            case .notPermitted:
                return "Input Monitoring is not granted. Open System Settings → Privacy & "
                    + "Security → Input Monitoring, enable MacroPad Studio, then relaunch."
            case .openFailed(let code):
                return "Could not open HID input (0x\(String(code, radix: 16)))."
            }
        }
    }

    /// Indirection so the IOHIDManager's context pointer stays valid even if the
    /// reader goes away: the box outlives the reader by exactly one release.
    private final class CallbackBox {
        weak var reader: HIDInputReader?
    }

    private let manager: IOHIDManager
    private let box: CallbackBox
    private let boxPointer: UnsafeMutableRawPointer
    private let handler: (Capture) -> Void
    private var isOpen = false
    private var isTornDown = false
    private var modifiers: Set<Modifier> = []

    public var isRunning: Bool { isOpen }

    public init?(handler: @escaping (Capture) -> Void) {
        self.handler = handler
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager

        let box = CallbackBox()
        self.box = box
        self.boxPointer = Unmanaged.passRetained(box).toOpaque()
        box.reader = self

        let matching: [[String: Any]] = [[
            kIOHIDVendorIDKey: MacroPadDevice.vendorID,
            kIOHIDProductIDKey: MacroPadDevice.productID,
        ]]
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        IOHIDManagerRegisterInputValueCallback(manager, Self.valueCallback, boxPointer)
        IOHIDManagerRegisterInputReportCallback(manager, Self.reportCallback, boxPointer)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(),
                                        CFRunLoopMode.defaultMode.rawValue)
    }

    deinit {
        tearDown()
    }

    public func start() throws {
        guard !isOpen else { return }
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if result == kIOReturnNotPermitted { throw ListenerError.notPermitted }
        guard result == kIOReturnSuccess else { throw ListenerError.openFailed(result) }
        isOpen = true
    }

    /// Stops delivering captures but keeps the object alive; `deinit` is the only
    /// place the callback registration is torn down with the reader still on the stack.
    public func stop() {
        guard isOpen else { return }
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        isOpen = false
        modifiers.removeAll()
    }

    private func tearDown() {
        guard !isTornDown else { return }
        isTornDown = true
        IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
        IOHIDManagerRegisterInputReportCallback(manager, nil, nil)
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(),
                                          CFRunLoopMode.defaultMode.rawValue)
        if isOpen {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            isOpen = false
        }
        box.reader = nil
        Unmanaged<CallbackBox>.fromOpaque(boxPointer).release()
    }

    private static let valueCallback: IOHIDValueCallback = { context, _, _, value in
        guard let context else { return }
        let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
        // A weak lookup: if the reader is gone, this is a no-op instead of a jump to 0x0.
        box.reader?.handle(value)
    }

    private static let reportCallback: IOHIDReportCallback = {
        context, result, _, _, reportID, report, length in
        guard result == kIOReturnSuccess, reportID == 2, length == 3, let context else { return }
        let box = Unmanaged<CallbackBox>.fromOpaque(context).takeUnretainedValue()
        guard let reader = box.reader, reader.isRunning else { return }
        let bytes = Array(UnsafeBufferPointer(start: report, count: length))
        guard let usage = consumerUsage(reportID: reportID, bytes: bytes), usage != 0 else { return }
        reader.handler(Capture(kind: .media, usage: UInt32(usage), modifiers: [], direction: 0))
    }

    /// Knob media reports contain the report ID followed by a little-endian consumer usage.
    package static func consumerUsage(reportID: UInt32, bytes: [UInt8]) -> UInt16? {
        guard reportID == 2, bytes.count == 3, bytes[0] == 2 else { return nil }
        return UInt16(bytes[1]) | (UInt16(bytes[2]) << 8)
    }

    private func handle(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let page = IOHIDElementGetUsagePage(element)
        let usage = IOHIDElementGetUsage(element)
        let intValue = IOHIDValueGetIntegerValue(value)

        switch page {
        case 0x07:
            if let modifier = Self.modifier(for: usage) {
                if intValue != 0 { modifiers.insert(modifier) } else { modifiers.remove(modifier) }
                return
            }
            guard intValue != 0 else { return }
            handler(Capture(kind: .key, usage: usage, modifiers: modifiers, direction: 0))

        case 0x0C:
            // Report 2 delivers consumer usages through the raw callback.
            guard IOHIDElementGetReportID(element) != 2, intValue != 0 else { return }
            handler(Capture(kind: .media, usage: usage, modifiers: [], direction: 0))

        case 0x09:
            guard intValue != 0 else { return }
            handler(Capture(kind: .mouseButton, usage: usage, modifiers: modifiers, direction: 0))

        case 0x01 where usage == 0x38:
            guard intValue != 0 else { return }
            handler(Capture(kind: .wheel, usage: usage, modifiers: modifiers,
                            direction: intValue > 0 ? 1 : -1))

        default:
            return
        }
    }

    /// Exposed so a test can pin the left/right split — the bug that made Learn
    /// record the wrong side lived in here.
    static func modifier(for usage: UInt32) -> Modifier? {
        switch usage {
        case 0xE0: return .control
        case 0xE1: return .shift
        case 0xE2: return .option
        case 0xE3: return .command
        case 0xE4: return .rightControl
        case 0xE5: return .rightShift
        case 0xE6: return .rightOption
        case 0xE7: return .rightCommand
        default: return nil
        }
    }
}
