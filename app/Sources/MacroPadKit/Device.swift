import CUSB
import Foundation

public enum TransportError: LocalizedError {
    case libraryInit(Int32)
    case notFound
    case open(Int32, Int32)
    case claim(Int32)
    case transfer(Int32)
    case shortWrite(expected: Int, got: Int)

    public var errorDescription: String? {
        switch self {
        case .libraryInit(let code):
            return "libusb_init failed (code \(code))"
        case .notFound:
            return "macropad 1189:8890 not found — is it plugged in?"
        case .open(let code, let errno):
            return "could not open the macropad (code \(code), errno \(errno)). "
                + "Another app or a VM may hold it."
        case .claim(let code):
            return "could not claim the config interface MI_01 (code \(code)). "
                + "Close other tools and replug the pad."
        case .transfer(let code):
            return "USB transfer failed (code \(code)). Replug the pad and retry."
        case .shortWrite(let expected, let got):
            return "short write: sent \(got) of \(expected) bytes"
        }
    }

    static func describe(_ code: Int32) -> String {
        String(cString: libusb_error_name(code))
    }
}

/// The pad's vendor config channel: interface MI_01, interrupt OUT endpoint 0x02.
public final class MacroPadDevice {
    public static let vendorID: UInt16 = 0x1189
    public static let productID: UInt16 = 0x8890
    public static let configInterface: Int32 = 1
    public static let outEndpoint: UInt8 = 0x02
    public static let writeTimeoutMS: UInt32 = 1000

    private var context: OpaquePointer?
    private var handle: OpaquePointer?
    private var claimed = false

    public init() throws {
        var ctx: OpaquePointer?
        let initResult = libusb_init(&ctx)
        guard initResult == 0, let ctx else { throw TransportError.libraryInit(initResult) }
        context = ctx

        guard let device = try Self.firstMatchingDevice(in: ctx) else {
            libusb_exit(ctx)
            context = nil
            throw TransportError.notFound
        }

        var opened: OpaquePointer?
        let openResult = libusb_open(device, &opened)
        guard openResult == 0, let opened else {
            libusb_exit(ctx)
            context = nil
            throw TransportError.open(openResult, errno)
        }
        handle = opened

        let claimResult = libusb_claim_interface(opened, Self.configInterface)
        guard claimResult == 0 else {
            libusb_close(opened)
            libusb_exit(ctx)
            handle = nil
            context = nil
            throw TransportError.claim(claimResult)
        }
        claimed = true
    }

    deinit {
        if let handle {
            if claimed { libusb_release_interface(handle, Self.configInterface) }
            libusb_close(handle)
        }
        if let context { libusb_exit(context) }
    }

    /// Cheap presence check that does not claim the interface.
    public static func isConnected() -> Bool {
        var ctx: OpaquePointer?
        guard libusb_init(&ctx) == 0, let ctx else { return false }
        defer { libusb_exit(ctx) }
        return (try? firstMatchingDevice(in: ctx)) != nil
    }

    private static func firstMatchingDevice(in ctx: OpaquePointer) throws -> OpaquePointer? {
        var list: UnsafeMutablePointer<OpaquePointer?>?
        let count = libusb_get_device_list(ctx, &list)
        guard count >= 0, let list else { return nil }
        defer { libusb_free_device_list(list, 1) }

        for index in 0..<Int(count) {
            guard let device = list[index] else { continue }
            var descriptor = libusb_device_descriptor()
            guard libusb_get_device_descriptor(device, &descriptor) == 0 else { continue }
            if descriptor.idVendor == vendorID, descriptor.idProduct == productID {
                return device
            }
        }
        return nil
    }

    /// Send reports in order; throws on the first failure.
    @discardableResult
    public func write(_ reports: [[UInt8]]) throws -> Int {
        guard let handle else { throw TransportError.transfer(Int32(LIBUSB_ERROR_NO_DEVICE.rawValue)) }
        for (index, report) in reports.enumerated() {
            var buffer = report
            var transferred: Int32 = 0
            let result = buffer.withUnsafeMutableBufferPointer { pointer in
                libusb_interrupt_transfer(
                    handle, Self.outEndpoint, pointer.baseAddress,
                    Int32(pointer.count), &transferred, Self.writeTimeoutMS
                )
            }
            guard result == 0 else { throw TransportError.transfer(result) }
            guard transferred == Int32(report.count) else {
                throw TransportError.shortWrite(expected: report.count, got: Int(transferred))
            }
            _ = index
        }
        return reports.count
    }
}
