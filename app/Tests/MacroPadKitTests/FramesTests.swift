import XCTest
@testable import MacroPadKit

/// Golden frames written out by hand from the recovered protocol (see PLAN.md).
final class FramesTests: XCTestCase {
    private func payload(_ report: [UInt8]) -> [UInt8] {
        XCTAssertEqual(report[0], 3, "every report targets config report ID 3")
        return Array(report[1..<9])
    }

    func testReportIs65BytesZeroPadded() throws {
        let report = try Frames.report([1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(report.count, 65)
        XCTAssertEqual(Array(report[1..<9]), [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(Array(report[9...]), [UInt8](repeating: 0, count: 56))
    }

    func testReportRejectsWrongPayloadSize() {
        XCTAssertThrowsError(try Frames.report([0, 0, 0]))
    }

    func testCtrlCOnKey1() throws {
        let frames = try Frames.withLayer(1, Frames.keyboard(key: 1, strokes: [Stroke(modifiers: [.control], usage: 0x06)]))
        XCTAssertEqual(frames.map(payload), [
            [0xA1, 1, 0, 0, 0, 0, 0, 0],
            [1, 0x11, 1, 0, 0x01, 0x00, 0, 0],
            [1, 0x11, 1, 1, 0x01, 0x06, 0, 0],
            [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
        ])
    }

    func testTwoStrokeMacroOnLayer2() throws {
        let strokes = [Stroke(modifiers: [.command], usage: 0x04), Stroke(usage: 0x05)]
        let frames = try Frames.keyboard(key: 3, layer: 2, strokes: strokes)
        XCTAssertEqual(frames.map(payload), [
            [3, 0x21, 2, 0, 0x08, 0x00, 0, 0],
            [3, 0x21, 2, 1, 0x08, 0x04, 0, 0],
            [3, 0x21, 2, 2, 0x00, 0x05, 0, 0],
            [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
        ])
    }

    func testMediaMuteOnKnobPress() throws {
        let frames = try Frames.withLayer(1, Frames.media(key: 14, code: MediaAction.mute.rawValue))
        XCTAssertEqual(frames.map(payload), [
            [0xA1, 1, 0, 0, 0, 0, 0, 0],
            [14, 0x12, 0xE2, 0, 0, 0, 0, 0],
            [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
        ])
    }

    func testMouseMiddleOnKey5() throws {
        let frames = try Frames.mouse(key: 5, buttons: MouseButton.middle.rawValue)
        XCTAssertEqual(frames.map(payload), [
            [5, 0x13, 0x04, 0, 0, 0, 0, 0],
            [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
        ])
    }

    func testCtrlScrollOnKnobLeft() throws {
        let frames = try Frames.mouse(key: 13, buttons: 0, wheel: WheelDirection.up.rawValue, modifier: 0x01)
        XCTAssertEqual(payload(frames[0]), [13, 0x13, 0x00, 0, 0, 0x01, 0x01, 0])
    }

    func testLedUsesDistinctSaveFrame() throws {
        let frames = try Frames.led(mode: 1)
        XCTAssertEqual(frames.map(payload), [
            [0xB0, 0x08, 0x01, 0, 0, 0, 0, 0],
            [0xAA, 0xA1, 0, 0, 0, 0, 0, 0],
        ])
    }

    func testMacroLimitIsFive() throws {
        let strokes = Array(repeating: Stroke(usage: 0x04), count: 5)
        XCTAssertEqual(try Frames.keyboard(key: 1, strokes: strokes).count, 7)
        XCTAssertThrowsError(try Frames.keyboard(key: 1, strokes: Array(repeating: Stroke(usage: 0x04), count: 6)))
    }

    func testEmptyMacroRejected() {
        XCTAssertThrowsError(try Frames.keyboard(key: 1, strokes: []))
    }

    func testLayerRange() {
        XCTAssertThrowsError(try Frames.switchLayer(0))
        XCTAssertThrowsError(try Frames.switchLayer(16))
    }

    func testFunctionKeyUsages() {
        XCTAssertEqual(KeyCatalog.from(name: "f13")?.usage, 0x68)
        XCTAssertEqual(KeyCatalog.from(name: "f1")?.usage, 0x3A)
        XCTAssertEqual(KeyCatalog.from(name: "f24")?.usage, 0x73)
        XCTAssertEqual(KeyCatalog.from(name: "z")?.usage, 0x1D)
        XCTAssertEqual(KeyCatalog.from(name: "0")?.usage, 0x27)
    }

    func testModifierMaskAndLabels() {
        let stroke = Stroke(modifiers: [.command, .shift], usage: 0x04)
        XCTAssertEqual(stroke.modifierMask, 0x0A)
        XCTAssertEqual(stroke.label, "⇧⌘A")
    }

    func testAssignmentWriterRoutesControls() throws {
        let frames = try AssignmentWriter.frames(for: .media(.volumeUp), control: .knobRight)
        XCTAssertEqual(payload(frames[1]), [15, 0x12, 0xE9, 0, 0, 0, 0, 0])
    }
}

final class LayoutCodingTests: XCTestCase {
    func testLayoutRoundTripsAndPrintsJSON() throws {
        var layout = Layout()
        layout[.key1] = .keyboard([Stroke(modifiers: [.control], usage: 0x06)])
        layout[.knobPress] = .media(.mute)
        layout.ledMode = 1

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(layout)
        let json = String(decoding: data, as: UTF8.self)
        print("SNAPSHOT_BEGIN\n\(json)\nSNAPSHOT_END")

        let decoded = try JSONDecoder().decode(Layout.self, from: data)
        XCTAssertEqual(decoded[.key1], layout[.key1])
        XCTAssertEqual(decoded[.knobPress], .media(.mute))
        XCTAssertEqual(decoded.ledMode, 1)
        XCTAssertFalse(decoded[.key2].isAssigned)
    }
}

final class ModifierCatalogueTests: XCTestCase {
    /// Usages 0xE0-0xE7 are ignored by this firmware (tested on hardware), so the
    /// catalogue must not offer them — a picker entry that does nothing is a lie.
    func testDeadModifierUsagesAreNotOffered() {
        let offered = Set(KeyCatalog.all.map(\.usage))
        for usage in UInt8(0xE0)...UInt8(0xE7) {
            XCTAssertFalse(offered.contains(usage), "0x\(String(usage, radix: 16)) is dead on this hardware")
        }
    }

    func testNoKeyEntrySurvivesForModifierOnlyBindings() throws {
        let none = try XCTUnwrap(KeyCatalog.from(name: "none"))
        XCTAssertEqual(none.usage, 0x00)
    }

    func testUnknownUsageFallsBackToHexLabel() {
        XCTAssertEqual(Stroke(usage: 0xE7).label, "0xE7")
    }
}

final class ModifierOnlyTests: XCTestCase {
    /// Second path for a bare modifier: use the modifier byte and send keycode 0.
    func testCommandOnlyStrokeSendsModifierByteWithNoKey() throws {
        let frames = try Frames.keyboard(key: 2, strokes: [Stroke(modifiers: [.command], usage: 0)])
        XCTAssertEqual(Array(frames[0][1..<9]), [2, 0x11, 1, 0, 0x08, 0x00, 0, 0])
        XCTAssertEqual(Array(frames[1][1..<9]), [2, 0x11, 1, 1, 0x08, 0x00, 0, 0])
    }

    func testModifierOnlyLabel() {
        XCTAssertEqual(Stroke(modifiers: [.command], usage: 0).label, "⌘")
        XCTAssertEqual(Stroke(modifiers: [], usage: 0).label, "—")
    }

    func testNoKeyIsSelectableInTheMenu() {
        let none = KeyCatalog.from(name: "none")
        XCTAssertEqual(none?.usage, 0)
        XCTAssertEqual(none?.group, "Modifiers")
    }
}

final class HeldModifierShortcutTests: XCTestCase {
    /// What the "Hold ⌘" button in the app produces: R⌘ carried by Print Screen.
    func testCarrierKeyIsPrintScreenAndInTheCatalogue() throws {
        XCTAssertEqual(KeyCatalog.carrierKey.usage, 0x46)
        XCTAssertNotNil(KeyCatalog.from(name: "printscreen"))
        XCTAssertNotNil(KeyCatalog.from(name: "scrolllock"))
    }

    func testHeldCommandFrames() throws {
        let stroke = Stroke(modifiers: [.rightCommand], usage: KeyCatalog.carrierKey.usage)
        let frames = try Frames.keyboard(key: 4, strokes: [stroke])
        XCTAssertEqual(Array(frames[0][1..<9]), [4, 0x11, 1, 0, 0x80, 0x00, 0, 0])
        XCTAssertEqual(Array(frames[1][1..<9]), [4, 0x11, 1, 1, 0x80, 0x46, 0, 0])
    }
}

final class HeldModifierLabelTests: XCTestCase {
    func testCarrierStrokeReadsAsHeld() {
        let stroke = Stroke(modifiers: [.rightCommand], usage: KeyCatalog.carrierKey.usage)
        XCTAssertEqual(stroke.label, "R⌘ (held)")
    }

    func testOrdinaryComboIsUnchanged() {
        XCTAssertEqual(Stroke(modifiers: [.command], usage: 0x06).label, "⌘C")
    }
}

final class ActionLibraryTests: XCTestCase {
    func testEveryPresetEncodesToValidFrames() throws {
        for preset in ActionLibrary.all + ActionLibrary.suggestedTriggers() {
            XCTAssertFalse(preset.strokes.isEmpty, "\(preset.id) has no strokes")
            XCTAssertLessThanOrEqual(preset.strokes.count, Frames.maxMacroStrokes,
                                     "\(preset.id) exceeds the firmware limit")
            for stroke in preset.strokes {
                XCTAssertNotEqual(stroke.usage, 0, "\(preset.id) has an empty stroke")
                XCTAssertNotNil(KeyCatalog.definition(usage: stroke.usage),
                                "\(preset.id) uses unknown usage \(stroke.usage)")
            }
            XCTAssertNoThrow(try Frames.keyboard(key: 1, strokes: preset.strokes))
        }
    }

    func testMissionControlIsControlUpArrow() throws {
        let preset = try XCTUnwrap(ActionLibrary.all.first { $0.id == "mission-control" })
        XCTAssertEqual(preset.label, "⌃↑")
        let frames = try Frames.keyboard(key: 2, strokes: preset.strokes)
        XCTAssertEqual(Array(frames[1][1..<9]), [2, 0x11, 1, 1, 0x01, 0x52, 0, 0])
    }

    func testCloseWindowIsCommandW() throws {
        let preset = try XCTUnwrap(ActionLibrary.all.first { $0.id == "close-window" })
        XCTAssertEqual(preset.label, "⌘W")
    }

    func testSpaceLeftAndRightAreControlArrows() throws {
        let left = try XCTUnwrap(ActionLibrary.all.first { $0.id == "space-left" })
        let right = try XCTUnwrap(ActionLibrary.all.first { $0.id == "space-right" })
        XCTAssertEqual(left.label, "⌃←")
        XCTAssertEqual(right.label, "⌃→")
    }

    func testCategoriesAreStableAndNonEmpty() {
        XCTAssertEqual(ActionLibrary.categories, ["Windows", "Spaces", "System", "Editing"])
        for category in ActionLibrary.categories {
            XCTAssertFalse(ActionLibrary.presets(in: category).isEmpty)
        }
    }
}
