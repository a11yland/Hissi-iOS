import Foundation
import Testing
@testable import HissiCore

// The matrix lives in Fixtures/review_gate.json, shared with Hissi-Android.
// The calm-moment rule is tested here: every condition must hold.
@Suite struct ReviewGateTests {
    private struct FixtureFile: Decodable {
        let cases: [Case]
    }

    private struct Case: Decodable {
        let name: String
        let inputs: Inputs
        let expected: Bool
    }

    private struct Inputs: Decodable {
        let now: String
        let starts: Int
        let firstStart: String?
        let favorites: Int
        let lastRequest: String?
        let versionAsked: String?
        let currentVersion: String
        let calm: Bool
    }

    private static func date(_ iso: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: iso))
    }

    private static func optionalDate(_ iso: String?) throws -> Date? {
        guard let iso else { return nil }
        return try date(iso)
    }

    @Test func fixtureMatrix() throws {
        let url = try #require(Bundle.module.url(forResource: "review_gate", withExtension: "json", subdirectory: "Fixtures"))
        let file = try JSONDecoder().decode(FixtureFile.self, from: Data(contentsOf: url))
        #expect(file.cases.count >= 10)
        for testCase in file.cases {
            let input = testCase.inputs
            let mayAsk = ReviewGate.mayAsk(
                starts: input.starts,
                firstStart: try Self.optionalDate(input.firstStart),
                favorites: input.favorites,
                lastRequest: try Self.optionalDate(input.lastRequest),
                versionAsked: input.versionAsked,
                currentVersion: input.currentVersion,
                now: try Self.date(input.now),
                isCalm: input.calm
            )
            #expect(mayAsk == testCase.expected, Comment(rawValue: testCase.name))
        }
    }

    @Test func everyCalmConditionIsRequired() {
        let calm = ReviewGate.Moment(
            refreshSucceeded: true,
            allFavoritesWorking: true,
            sceneActive: true,
            onFavorites: true,
            sheetOpen: false,
            undoShowing: false,
            detailOpen: false
        )
        #expect(ReviewGate.isCalm(calm))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: false, allFavoritesWorking: true, sceneActive: true, onFavorites: true, sheetOpen: false, undoShowing: false, detailOpen: false)))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: true, allFavoritesWorking: false, sceneActive: true, onFavorites: true, sheetOpen: false, undoShowing: false, detailOpen: false)))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: true, allFavoritesWorking: true, sceneActive: false, onFavorites: true, sheetOpen: false, undoShowing: false, detailOpen: false)))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: true, allFavoritesWorking: true, sceneActive: true, onFavorites: false, sheetOpen: false, undoShowing: false, detailOpen: false)))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: true, allFavoritesWorking: true, sceneActive: true, onFavorites: true, sheetOpen: true, undoShowing: false, detailOpen: false)))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: true, allFavoritesWorking: true, sceneActive: true, onFavorites: true, sheetOpen: false, undoShowing: true, detailOpen: false)))
        #expect(!ReviewGate.isCalm(ReviewGate.Moment(refreshSucceeded: true, allFavoritesWorking: true, sceneActive: true, onFavorites: true, sheetOpen: false, undoShowing: false, detailOpen: true)))
    }
}
