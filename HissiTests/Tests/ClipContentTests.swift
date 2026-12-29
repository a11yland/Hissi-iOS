import Foundation
import Testing
@testable import HissiCore

@Suite struct ClipContentTests {
    typealias Equipment = AccessibilityCloudClient.Equipment

    private func record(
        _ id: String, _ station: String, region: TransitRegion? = nil, isWorking: Bool? = nil,
        latitude: Double? = nil, longitude: Double? = nil
    ) -> Equipment {
        Equipment(
            id: id, stationId: "", stationName: station, description: "Aufzug \(id)",
            isWorking: isWorking, lastUpdate: nil, latitude: latitude, longitude: longitude, region: region
        )
    }

    private var stations: [ClipStation] {
        ClipContent.stations(in: [
            record("1", "München Hbf", region: .bayern),
            record("2", "Pankow", region: .berlin),
            record("3", "Berlin Hauptbahnhof", region: .berlin),
            record("4", "Pankow", region: .berlin),
            record("5", "", region: .berlin),
        ])
    }

    @Test func oneEntryPerStationInTheSearchOrder() {
        #expect(stations.map(\.name) == ["Berlin Hauptbahnhof", "Pankow", "München Hbf"])
        #expect(stations[1].elevatorIds == ["2", "4"])
    }

    @Test func matchesLikeTheAppsSearch() {
        let hits = ClipContent.matches(" hbf ", in: stations)
        #expect(hits.map(\.region) == [.berlin, .bayern])
        #expect(hits.flatMap(\.stations).map(\.name) == ["Berlin Hauptbahnhof", "München Hbf"])
        #expect(ClipContent.matches("  ", in: stations).isEmpty)
        #expect(ClipContent.matches("Xyz", in: stations).isEmpty)
    }

    @Test func brokenElevatorsComeFirst() {
        let pankow = stations[1]
        let answer = [
            "2": record("2", "Pankow", isWorking: true),
            "4": record("4", "Pankow", isWorking: false),
        ]
        let elevators = ClipContent.group(of: pankow, answer: answer).sections.flatMap(\.elevators)
        #expect(elevators.map(\.id) == ["4", "2"])
        #expect(elevators.map(\.isWorking) == [false, true])
        #expect(ClipContent.rollup(of: pankow, answer: answer).status == .broken)
    }

    // Never a false all-clear: neither for the elevator the answer leaves out
    // nor for the whole station after a failed request.
    @Test func whatTheAnswerLeavesOutIsUnknown() {
        let pankow = stations[1]
        let partial = ["2": record("2", "Pankow", isWorking: true)]
        let elevators = ClipContent.group(of: pankow, answer: partial).sections.flatMap(\.elevators)
        #expect(elevators.map(\.id) == ["4", "2"])
        #expect(elevators.map(\.isWorking) == [nil, true])
        #expect(ClipContent.rollup(of: pankow, answer: partial).status == .unknown)

        let failed = ClipContent.group(of: pankow, answer: [:]).sections.flatMap(\.elevators)
        #expect(failed.count == 2)
        #expect(failed.allSatisfy { $0.isWorking == nil && $0.statusSince == nil })
    }

    @Test func nearbyKeepsToWalkingDistance() {
        let stations = ClipContent.stations(in: [
            record("1", "Weit", latitude: 52.60, longitude: 13.41),
            record("2", "Zweite", latitude: 52.525, longitude: 13.41),
            record("3", "Erste", latitude: 52.521, longitude: 13.41),
            record("4", "Erste"),
        ])
        let nearby = ClipContent.nearest(toLatitude: 52.52, longitude: 13.41, in: stations)
        #expect(nearby.map(\.name) == ["Erste", "Zweite"])
        #expect(nearby[0].total == 2)
        #expect(nearby.allSatisfy { $0.status == .unknown })
    }
}
