import XCTest
@testable import MacroPadKit

/// Cross-language guarantee: the Swift kit must reproduce the same bytes as the corpus in
/// `fixtures/frames.json`, which the Python suite also verifies. Drift becomes a red test
/// instead of a silent hardware mystery.
final class FixtureTests: XCTestCase {
    private struct Corpus: Decodable { let cases: [FixtureCase] }

    private struct FixtureCase: Decodable {
        let name: String
        let control: Int
        let action: ActionSpec
        let reports: [String]
    }

    private struct ActionSpec: Decodable {
        let kind: String
        let strokes: [StrokeSpec]?
        let code: UInt8?
        let buttons: UInt8?
        let wheel: UInt8?
        let modifiers: [UInt8]?
        let mode: Int?
    }

    private struct StrokeSpec: Decodable {
        let modifiers: [UInt8]
        let usage: UInt8
    }

    private static var corpusURL: URL {
        // <repo>/fixtures/frames.json, four levels up from this file.
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // MacroPadKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // app
            .deletingLastPathComponent()   // repo root
            .appending(path: "fixtures/frames.json")
    }

    private static func control(for number: Int) -> ControlID? {
        ControlID.allCases.first { $0.number == number }
    }

    private static func modifiers(_ raw: [UInt8]) -> Set<Modifier> {
        Set(raw.compactMap { Modifier(rawValue: Int($0)) })
    }

    func testSwiftMatchesSharedCorpus() throws {
        let data = try Data(contentsOf: Self.corpusURL)
        let corpus = try JSONDecoder().decode(Corpus.self, from: data)
        XCTAssertFalse(corpus.cases.isEmpty, "corpus is empty")

        for fixture in corpus.cases {
            let frames = try reports(for: fixture)
            let produced = frames.map(\.hex)
            XCTAssertEqual(produced, fixture.reports, "mismatch for: \(fixture.name)")
        }
    }

    private func reports(for fixture: FixtureCase) throws -> [[UInt8]] {
        let spec = fixture.action
        switch spec.kind {
        case "led":
            return try Frames.led(mode: spec.mode ?? 0)
        default:
            let control = try XCTUnwrap(Self.control(for: fixture.control),
                                        "unknown control id \(fixture.control)")
            switch spec.kind {
            case "keyboard":
                let strokes = (spec.strokes ?? []).map {
                    Stroke(modifiers: Self.modifiers($0.modifiers), usage: $0.usage)
                }
                return try Frames.withLayer(
                    1, Frames.keyboard(key: control.number, strokes: strokes)
                )
            case "media":
                return try Frames.withLayer(
                    1, Frames.media(key: control.number, code: try XCTUnwrap(spec.code))
                )
            case "mouse":
                let mask = Self.modifiers(spec.modifiers ?? [])
                    .reduce(UInt8(0)) { $0 | UInt8($1.rawValue) }
                return try Frames.withLayer(
                    1, Frames.mouse(key: control.number,
                                    buttons: spec.buttons ?? 0,
                                    wheel: spec.wheel ?? 0,
                                    modifier: mask)
                )
            default:
                XCTFail("unknown action kind \(spec.kind)")
                return []
            }
        }
    }
}
