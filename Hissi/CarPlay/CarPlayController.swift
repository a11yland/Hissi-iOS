#if canImport(CarPlay) && !targetEnvironment(macCatalyst)
import CarPlay
import Combine
import SwiftUI
import UIKit

// The CarPlay app: the saved stations with their elevator status, and per
// station its elevators and driving directions. Read-only and two levels
// deep, the limit for driving task apps before iOS 26.4.
//
// Apple's rules for this category (CarPlay Developer Guide) shape it: no
// setup, no search and no finding of places in the car, nothing that asks for
// the iPhone, periodic updates at most every 10 seconds.
//
// What it shows is decided in Shared/CarPlayContent.swift; favorites and
// refreshes are the app's own (ElevatorMonitorService.shared), so a refresh in
// the car reaches the widgets, the watch and a running live status as well.
final class CarPlayController {
    private let scene: CPTemplateApplicationScene
    private let interfaceController: CPInterfaceController
    private let service = ElevatorMonitorService.shared

    private let list = CPListTemplate(title: String(localized: "Favoriten"), sections: [])
    private var refreshButton: CPBarButton?
    private var shown: CarPlayContent?
    // Kept across redraws: a rotary knob's focus sits on the row object.
    private var rows: [CarPlayContent.Station.ID: CPListItem] = [:]
    // The station on screen, so a refresh updates it in place.
    private var openStation: (station: CarPlayContent.Station, template: CPInformationTemplate)?

    private var changes: AnyCancellable?
    private var loop: Task<Void, Never>?

    // How often the relative times are redrawn and a due refresh is noticed.
    private static let tick: Duration = .seconds(60)

    init(scene: CPTemplateApplicationScene, interfaceController: CPInterfaceController) {
        self.scene = scene
        self.interfaceController = interfaceController

        // States the condition only: CarPlay apps must not send people to
        // their iPhone.
        list.emptyViewTitleVariants = [String(localized: "Keine Favoriten")]
        list.emptyViewSubtitleVariants = [String(localized: "Gespeicherte Stationen erscheinen hier.")]
        // A title rather than a symbol: it is what VoiceOver reads.
        let button = CPBarButton(title: String(localized: "Aktualisieren")) { [weak self] _ in
            self?.refresh()
        }
        list.trailingNavigationBarButtons = [button]
        refreshButton = button

        render()
        interfaceController.setRootTemplate(list, animated: false, completion: nil)

        // objectWillChange fires before the change; the debounce reads the
        // state after it and folds a refresh's several changes into one.
        changes = service.objectWillChange
            .debounce(for: .milliseconds(100), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.render() }
    }

    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            // Coming to the front asks again unless something just did,
            // afterwards at the live status' cadence.
            var age = RefreshInterval.cacheReuseSeconds
            while !Task.isCancelled {
                self?.refresh(ifOlderThan: age)
                self?.render()
                age = RefreshInterval.liveStatusSeconds
                try? await Task.sleep(for: Self.tick)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    // MARK: - Refresh

    private func refresh(ifOlderThan age: TimeInterval = 0) {
        guard !service.isLoading, CarPlayContent.isRefreshDue(service.elevators, after: age) else { return }
        // Its own task: leaving the CarPlay app must not cancel a request
        // that is already out.
        Task { await service.refresh() }
    }

    // MARK: - Templates

    private func render() {
        refreshButton?.isEnabled = !service.isLoading && !service.elevators.isEmpty

        let content = CarPlayContent(
            favorites: service.elevators,
            failure: service.failureNotice,
            limit: Int(CPListTemplate.maximumItemCount)
        )
        guard content != shown else { return }
        shown = content

        let items = content.stations.map(row)
        rows = Dictionary(uniqueKeysWithValues: zip(content.stations.map(\.id), items))
        list.updateSections(
            items.isEmpty ? [] : [CPListSection(items: items, header: content.header, sectionIndexTitle: nil)]
        )
        updateOpenStation(in: content)
    }

    private func row(for station: CarPlayContent.Station) -> CPListItem {
        if let row = rows[station.id] {
            row.setDetailText(station.detail)
            row.setImage(symbol(for: station.status))
            return row
        }
        let row = CPListItem(
            text: station.name,
            detailText: station.detail,
            image: symbol(for: station.status),
            accessoryImage: nil,
            accessoryType: .disclosureIndicator
        )
        row.handler = { [weak self] _, completion in
            self?.showStation(station.id)
            completion()
        }
        return row
    }

    private func showStation(_ id: CarPlayContent.Station.ID) {
        // Not on a second tap while the first one is still opening.
        guard interfaceController.topTemplate === list,
              let station = shown?.stations.first(where: { $0.id == id })
        else { return }
        let template = CPInformationTemplate(
            title: station.name,
            layout: .leading,
            items: items(for: station),
            actions: actions(for: station)
        )
        openStation = (station, template)
        interfaceController.pushTemplate(template, animated: true, completion: nil)
    }

    private func updateOpenStation(in content: CarPlayContent) {
        guard let current = openStation else { return }
        guard interfaceController.templates.contains(where: { $0 === current.template }) else {
            openStation = nil
            return
        }
        guard let station = content.stations.first(where: { $0.id == current.station.id }) else {
            // Its last favorite was removed meanwhile.
            openStation = nil
            interfaceController.popToRootTemplate(animated: true, completion: nil)
            return
        }
        guard station != current.station else { return }
        current.template.items = items(for: station)
        current.template.actions = actions(for: station)
        openStation = (station, current.template)
    }

    private func items(for station: CarPlayContent.Station) -> [CPInformationItem] {
        station.lines.map { CPInformationItem(title: $0.title, detail: $0.detail) }
    }

    private func actions(for station: CarPlayContent.Station) -> [CPTextButton] {
        guard let url = station.directionsURL else { return [] }
        return [
            CPTextButton(title: String(localized: "Route"), textStyle: .confirm) { [weak self] _ in
                self?.openDirections(url)
            }
        ]
    }

    // Through the scene, so Maps opens on the car's screen.
    private func openDirections(_ url: URL) {
        scene.open(url, options: nil) { [weak self] success in
            guard !success else { return }
            Task { @MainActor in self?.showMapsFailure() }
        }
    }

    private func showMapsFailure() {
        guard interfaceController.presentedTemplate == nil else { return }
        let dismiss = CPAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.interfaceController.dismissTemplate(animated: true, completion: nil)
        }
        interfaceController.presentTemplate(
            CPAlertTemplate(
                titleVariants: [String(localized: "Apple Karten ließ sich nicht öffnen.")],
                actions: [dismiss]
            ),
            animated: true,
            completion: nil
        )
    }

    // MARK: - Status symbol

    // The app's status shapes in the palette's colours; the row's words say
    // the same. Drawn as bitmaps, one per appearance, because the car renders
    // the list in its own process and switches between light and dark there.
    private func symbol(for status: ElevatorStatus) -> UIImage {
        let asset = UIImageAsset()
        for style in [UIUserInterfaceStyle.light, .dark] {
            asset.register(
                drawnSymbol(for: status, style: style),
                with: UITraitCollection(userInterfaceStyle: style)
            )
        }
        return asset.image(with: interfaceController.carTraitCollection)
    }

    private func drawnSymbol(for status: ElevatorStatus, style: UIUserInterfaceStyle) -> UIImage {
        let size = CPListItem.maximumImageSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(interfaceController.carTraitCollection.displayScale, 2)
        let color = UIColor(status.symbolColor)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        let configuration = UIImage.SymbolConfiguration(pointSize: size.height * 0.6, weight: .semibold)
        let symbol = UIImage(systemName: status.symbolName, withConfiguration: configuration)?
            .withTintColor(color, renderingMode: .alwaysOriginal)

        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            guard let symbol else { return }
            symbol.draw(at: CGPoint(
                x: (size.width - symbol.size.width) / 2,
                y: (size.height - symbol.size.height) / 2
            ))
        }
    }
}
#endif
