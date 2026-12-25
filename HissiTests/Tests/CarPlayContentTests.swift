import Foundation
import Testing
@testable import HissiCore

// What the CarPlay app shows. The package has no string catalog, so the German
// keys come back verbatim.
@Suite struct CarPlayContentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func elevator(
        _ id: String,
        station: String,
        description: String = "",
        isWorking: Bool? = true,
        checkedMinutesAgo: Int? = 3,
        sinceHours: Int? = nil,
        coordinate: (Double, Double)? = nil
    ) -> MonitoredElevator {
        MonitoredElevator(
            id: id, stationId: id, elevatorId: id,
            stationName: station, elevatorDescription: description,
            isWorking: isWorking,
            lastChecked: checkedMinutesAgo.map { now.addingTimeInterval(-Double($0) * 60) },
            statusSince: sinceHours.map { now.addingTimeInterval(-Double($0) * 3600) },
            latitude: coordinate?.0, longitude: coordinate?.1
        )
    }

    private func content(
        _ favorites: [MonitoredElevator],
        failure: RefreshFailureNotice? = nil,
        limit: Int = 12
    ) -> CarPlayContent {
        CarPlayContent(favorites: favorites, failure: failure, now: now, limit: limit)
    }

    @Test func noFavoritesShowNothing() {
        let empty = content([])
        #expect(empty.stations.isEmpty)
        #expect(empty.header == nil)
    }

    @Test func oneElevatorSaysItsStatusAndDuration() throws {
        let station = try #require(content([
            elevator("1", station: "S+U Pankow", description: "Gleis 2/3", isWorking: false, sinceHours: 5)
        ]).stations.first)
        #expect(station.name == "S+U Pankow")
        #expect(station.status == .broken)
        #expect(station.detail == "Außer Betrieb seit 5 Stunden")
        #expect(station.lines == [.init(title: "Gleis 2/3", detail: "Außer Betrieb seit 5 Stunden")])
    }

    // One row per station, broken outranks working, broken elevators first.
    @Test func elevatorsOfAStationShareARow() throws {
        let stations = content([
            elevator("1", station: "Alexanderplatz", description: "A"),
            elevator("2", station: "Pankow"),
            elevator("3", station: "Alexanderplatz", description: "B", isWorking: false),
        ]).stations
        #expect(stations.map(\.name) == ["Alexanderplatz", "Pankow"])
        #expect(stations[0].status == .broken)
        #expect(stations[0].detail == "1 von 2 außer Betrieb")
        #expect(stations[0].lines.map(\.title) == ["B", "A"])
        #expect(stations[1].detail == "In Betrieb")
    }

    // Two hours without a successful check: no all-clear in the car.
    @Test func anOldStatusReadsAsUnknown() throws {
        let station = try #require(content([
            elevator("1", station: "Pankow", checkedMinutesAgo: 121)
        ]).stations.first)
        #expect(station.status == .unknown)
        #expect(station.detail == "Status unbekannt")
    }

    @Test func theUsersOrderStandsWhileEverythingFits() {
        let stations = content([
            elevator("1", station: "A"),
            elevator("2", station: "B", isWorking: false),
        ]).stations
        #expect(stations.map(\.name) == ["A", "B"])
    }

    // The car's limit never hides a broken elevator behind working ones.
    @Test func aCutListKeepsTheUrgentStations() {
        let cut = content([
            elevator("1", station: "A"),
            elevator("2", station: "B"),
            elevator("3", station: "C", isWorking: nil),
            elevator("4", station: "D", isWorking: false),
        ], limit: 2)
        #expect(cut.stations.map(\.name) == ["D", "C"])
        #expect(cut.header == "Geprüft vor 3 Min. · + 2 weitere")
    }

    @Test func theHeaderSaysThatARefreshFailed() {
        let favorites = [elevator("1", station: "A", checkedMinutesAgo: 30)]
        let failure = RefreshFailureNotice(elevators: favorites, failedIds: ["1"])
        #expect(content(favorites, failure: failure).header
            == "Aktualisierung fehlgeschlagen · Letzter Stand: vor 30 Min.")
    }

    @Test func aStationShowsTenLinesAtMost() throws {
        let station = try #require(content(
            (1...12).map { elevator("\($0)", station: "A", description: "Aufzug \($0)") }
        ).stations.first)
        #expect(station.lines.count == CarPlayContent.maxLines)
        #expect(station.lines.last?.title == "+ 3 weitere")
    }

    // The first elevator with a coordinate leads there; without any there is
    // no route instead of a guessed one.
    @Test func directionsNeedACoordinate() {
        let stations = content([
            elevator("1", station: "A"),
            elevator("2", station: "A", coordinate: (52.5675, 13.4125)),
            elevator("3", station: "B"),
        ]).stations
        #expect(stations[0].directionsURL?.absoluteString == "maps://?daddr=52.5675,13.4125&dirflg=d")
        #expect(stations[1].directionsURL == nil)
    }

    @Test func aRefreshIsDueByTheNewestCheck() {
        let favorites = [
            elevator("1", station: "A", checkedMinutesAgo: 9),
            elevator("gone", station: "B", checkedMinutesAgo: 500),
        ]
        #expect(!CarPlayContent.isRefreshDue(favorites, after: 600, now: now))
        #expect(CarPlayContent.isRefreshDue(favorites, after: 90, now: now))
        #expect(CarPlayContent.isRefreshDue([elevator("1", station: "A", checkedMinutesAgo: nil)], after: 600, now: now))
        #expect(!CarPlayContent.isRefreshDue([], after: 0, now: now))
    }
}
