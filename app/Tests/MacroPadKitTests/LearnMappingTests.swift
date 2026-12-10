import XCTest
@testable import MacroPadKit

/// Learn records what the pad sends. If this mapping folds the right-hand modifiers onto
/// the left ones, a learned binding silently sends a different modifier than the one the
/// hardware pressed — which is exactly what shipped before these tests existed.
final class LearnMappingTests: XCTestCase {
    func testEveryModifierUsageKeepsItsSide() {
        let expected: [(UInt32, Modifier)] = [
            (0xE0, .control), (0xE1, .shift), (0xE2, .option), (0xE3, .command),
            (0xE4, .rightControl), (0xE5, .rightShift), (0xE6, .rightOption),
            (0xE7, .rightCommand),
        ]
        for (usage, modifier) in expected {
            XCTAssertEqual(HIDInputReader.modifier(for: usage), modifier,
                           "usage 0x\(String(usage, radix: 16)) mapped to the wrong side")
        }
    }

    func testNonModifierUsagesAreNotModifiers() {
        XCTAssertNil(HIDInputReader.modifier(for: 0x28))   // Return
        XCTAssertNil(HIDInputReader.modifier(for: 0x46))   // Print Screen, the carrier key
        XCTAssertNil(HIDInputReader.modifier(for: 0))
    }
}
