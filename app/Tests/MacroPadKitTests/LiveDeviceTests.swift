import XCTest
@testable import MacroPadKit

/// Hardware tests. Skipped unless MACROPAD_LIVE=1, because they write to the pad.
final class LiveDeviceTests: XCTestCase {
    private var live: Bool {
        ProcessInfo.processInfo.environment["MACROPAD_LIVE"] == "1"
    }

    func testDeviceIsDetected() throws {
        try XCTSkipUnless(live, "set MACROPAD_LIVE=1 to talk to real hardware")
        XCTAssertTrue(MacroPadDevice.isConnected())
    }

    /// Re-writes the assignment already on the pad (key 1 -> Ctrl+C), so the device
    /// ends in the same state it started in.
    func testSwiftTransportWritesReports() throws {
        try XCTSkipUnless(live, "set MACROPAD_LIVE=1 to talk to real hardware")
        let action = Action.keyboard([Stroke(modifiers: [.control], usage: 0x06)])
        let reports = try AssignmentWriter.frames(for: action, control: .key1)
        let device = try MacroPadDevice()
        XCTAssertEqual(try device.write(reports), reports.count)
    }
}

/// Regression for crash 24F3D90B: creating/releasing the HID reader repeatedly, and
/// releasing it without calling stop(), must not corrupt anything.
final class HIDReaderLifecycleTests: XCTestCase {
    func testRepeatedStartStopCycles() {
        for _ in 0..<25 {
            guard let reader = HIDInputReader(handler: { _ in }) else {
                return XCTFail("could not create reader")
            }
            _ = try? reader.start()   // throws kIOReturnNotPermitted without TCC: fine
            reader.stop()
        }
    }

    func testReleaseWithoutStop() {
        var reader: HIDInputReader? = HIDInputReader(handler: { _ in })
        _ = try? reader?.start()
        reader = nil
    }

    func testDoubleStopIsHarmless() {
        let reader = HIDInputReader(handler: { _ in })
        _ = try? reader?.start()
        reader?.stop()
        reader?.stop()
    }
}
