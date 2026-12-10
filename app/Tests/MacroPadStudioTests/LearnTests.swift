import MacroPadKit
import XCTest
@testable import MacroPadStudio

final class LearnTests: XCTestCase {
    @MainActor
    func testMuteCaptureIgnoresFollowUpEventsBeforeReaderCloses() async {
        let model = StudioModel()
        model.learning = true

        model.handle(.init(kind: .media, usage: 0xE2, modifiers: [], direction: 0))
        let logAfterMute = model.log.map(\.text)
        model.handle(.init(kind: .media, usage: 0xFF, modifiers: [], direction: 0))
        model.handle(.init(kind: .media, usage: 0xE9, modifiers: [], direction: 0))

        XCTAssertFalse(model.learning)
        XCTAssertEqual(model.learned, .media(.mute))
        XCTAssertEqual(model.log.map(\.text), logAfterMute)
    }

    @MainActor
    func testUnsupportedEventKeepsLearnActiveForNextAction() async {
        let model = StudioModel()
        model.learning = true

        model.handle(.init(kind: .media, usage: 0xFF, modifiers: [], direction: 0))

        XCTAssertTrue(model.learning)
        XCTAssertNil(model.learned)

        model.handle(.init(kind: .media, usage: 0xE2, modifiers: [], direction: 0))

        XCTAssertEqual(model.learned, .media(.mute))
    }
}
