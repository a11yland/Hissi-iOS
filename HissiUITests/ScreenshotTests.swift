import XCTest

// The App Store screenshots, one test per motif (plus one navigation check
// that shoots nothing) — reproducible per release,
// device and language. Run via scripts/screenshots.sh, which prepares the
// simulator (clean status bar, Alexanderplatz as location, language) and
// passes SCREENSHOT_DIR; without that variable the shots only land in the
// test result bundle as attachments.
//
// Every test launches the app fresh in demo mode (DemoMode: fixed catalog
// and statuses, the DemoFixtures favorites, no onboarding sheet), so a
// failing motif leaves the others standing and nothing has to be undone
// between them. App elements are found by accessibility identifier, so the
// test runs in every language; only system UI (alerts, SpringBoard) goes
// through the label table below. Tests run in name order — the widgets one
// relies on the location permission granted by the nearby one before it.
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private let outputDirectory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) }
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    // MARK: - Motifs

    func off01Favorites() {
        launch()
        waitForFavorites()
        fillDetailColumn()
        snap("01-favorites")
    }

    func off02LockScreen() throws {
        try requireLiveActivities()
        launch()
        waitForFavorites()
        toolbarButton("liveStatusButton").tap()
        // A failed earlier attempt (the script retries) can leave one running.
        let running = app.descendants(matching: .any)["liveStatusRunning"]
        if !running.waitForExistence(timeout: 2) {
            tap(app.buttons["liveStatusStartTrip"], "live status start")
        }
        require(running, "running live status")
        let locked = lockScreenShot("02-lock-screen")
        // A running activity would sit in the Dynamic Island of every
        // later shot.
        if locked { springboard.swipeUp() }
        app.activate()
        if !app.buttons["liveStatusEnd"].exists { toolbarButton("liveStatusButton").tap() }
        tap(app.buttons["liveStatusEnd"], "live status end")
        sleep(1)
        if !locked { throw XCTSkip("the Lock Screen can't be scripted on this simulator") }
    }

    func off03Detail() {
        launch()
        waitForFavorites()
        tap(app.buttons["elevatorRow.broken"], "broken favorite")
        require(app.buttons["detailMap"], "detail map", timeout: 20)
        // Map tiles and the Look Around preview need a moment.
        sleep(4)
        snap("04-detail")
    }

    func off04Nearby() {
        if hasDetailColumn {
            // Through the toolbar, so the broken favorite stays open beside it.
            launch()
            waitForFavorites()
            fillDetailColumn()
            toolbarButton("nearbyButton").tap()
        } else {
            launch(["-HissiDemoOpen", "nearby"])
        }
        allowLocation()
        require(app.descendants(matching: .any)["nearbyHeader"], "nearby stations", timeout: 30)
        require(app.buttons.matching(identifier: "nearbyStation.broken").firstMatch, "nearby rows")
        snap("05-nearby")
    }

    func off05Widgets() throws {
        try requireHomeScreen()
        launch()
        waitForFavorites()
        pressHome()
        // Both in the medium size; added in reverse, each new widget lands
        // at the top.
        try addWidget(named: System.nearbyWidget, swipes: 1)
        try addWidget(named: System.statusWidget, swipes: 1)
        allowSystemPrompt()
        tap(springboard.buttons.matching(NSPredicate(format: "label IN %@", System.done)).firstMatch, "home screen done")
        // The widgets fetch on their own; give the timelines a moment.
        sleep(6)
        snap("03-widgets")
    }

    func off06Search() {
        launch()
        waitForFavorites()
        fillDetailColumn()
        search("Alexanderplatz")
        let banner = app.descendants(matching: .any)["statusRefreshBanner"]
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
        _ = XCTWaiter.wait(for: [gone], timeout: 30)
        require(app.buttons.matching(identifier: "elevatorRow.working").firstMatch, "search results")
        snap("06-search")
    }

    func off07LargeText() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        waitForFavorites()
        fillDetailColumn()
        snap("07-large-text")
    }

    // MARK: - Navigation

    // No motif, no shot: tapping a nearby station opens the station, its
    // elevators open on top, and the way back ends at the nearby list. A
    // station's only elevator opens right away.
    // DIAGNOSIS ONLY (never to be merged): where is the back button on iPhone Duo?
    func test08NearbyStation() {
        continueAfterFailure = true
        launch(["-HissiDemoOpen", "nearby"])
        allowLocation()
        let nearbyHeader = app.descendants(matching: .any)["nearbyHeader"]
        require(nearbyHeader, "nearby stations", timeout: 30)
        report("nearby")
        tap(app.buttons.matching(identifier: "nearbyStation.broken").firstMatch, "nearby station")
        let station = app.descendants(matching: .any)["stationView"]
        require(station, "station view")
        sleep(2)
        report("station")
        tap(station.buttons.matching(identifier: "elevatorRow.broken").firstMatch, "broken elevator")
        require(app.buttons["detailMap"], "detail map", timeout: 20)
        sleep(2)
        report("detail")
        XCTFail("DIAG detail->back tapped=\(tapSideBack())")
        sleep(2)
        XCTFail("DIAG after 1st back: station=\(station.exists) map=\(app.buttons["detailMap"].exists)")
        report("station again")
        XCTFail("DIAG station->back tapped=\(tapSideBack())")
        sleep(2)
        XCTFail("DIAG after 2nd back: nearby=\(nearbyHeader.exists) station=\(station.exists)")
    }

    // The top-most hittable button in the side bar's column.
    private func tapSideBack() -> String {
        let edge = app.frame.maxX - 90
        let side = app.buttons.allElementsBoundByIndex
            .filter { $0.frame.minX > edge && $0.isHittable }
            .sorted { $0.frame.minY < $1.frame.minY }
        guard let back = side.first else { return "none" }
        let text = "[\(back.identifier)|\(back.label)|\(back.frame)]"
        back.tap()
        return text
    }

    private func report(_ place: String) {
        let bars = app.navigationBars.allElementsBoundByIndex
            .map { "[\($0.identifier)|\($0.frame)|buttons \($0.buttons.count)]" }.joined(separator: " ")
        let buttons = app.buttons.allElementsBoundByIndex
            .map { "[\($0.identifier)|\($0.label.prefix(30))|\($0.frame)|\($0.isHittable)]" }.joined(separator: " ")
        XCTFail("DIAG \(place) app=\(app.frame) bars: \(bars) buttons: \(buttons)")
    }

    func offOriginal08() {
        if hasDetailColumn {
            launch()
            waitForFavorites()
            toolbarButton("nearbyButton").tap()
        } else {
            launch(["-HissiDemoOpen", "nearby"])
        }
        allowLocation()
        let nearbyHeader = app.descendants(matching: .any)["nearbyHeader"]
        require(nearbyHeader, "nearby stations", timeout: 30)
        // A screen of its own (FR19a): no search field in focus, no recent
        // searches.
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["recentSearches"].exists)
        // The logo belongs to the favorites, the home screen (FR24).
        XCTAssertFalse(app.buttons["aboutButton"].exists)

        // Twice: the way back must leave a state the next tap can push from.
        for _ in 1...2 {
            tap(app.buttons.matching(identifier: "nearbyStation.broken").firstMatch, "nearby station")
            let station = app.descendants(matching: .any)["stationView"]
            require(station, "station view")
            tap(station.buttons.matching(identifier: "elevatorRow.broken").firstMatch, "station's broken elevator")
            require(app.buttons["detailMap"], "detail map", timeout: 20)
            goBack()
            require(station, "station view after going back")
            if !hasDetailColumn {
                goBack()
                require(nearbyHeader, "nearby stations after going back")
            }
        }

        // Schillingstraße: one elevator, status unknown in the demo data.
        tap(app.buttons.matching(identifier: "nearbyStation.unknown").firstMatch, "station with one elevator")
        require(app.buttons["detailMap"], "detail of the only elevator", timeout: 20)
        XCTAssertFalse(app.descendants(matching: .any)["stationView"].exists)
        if !hasDetailColumn {
            goBack()
            require(nearbyHeader, "nearby stations after the only elevator")
        }
        // The nearby list stays until its back arrow is used, then the
        // favorites are back, and the logo with them.
        tap(app.buttons["backToFavoritesButton"], "back arrow of the nearby list")
        waitForFavorites()
        require(app.buttons["aboutButton"], "logo on the favorites")
    }

    // No motif, no shot: before a query is typed the search shows the recent
    // searches only, collapsed, with their bulk delete hidden; a search
    // collapses them again (FR17a).
    func off09RecentSearches() {
        launch()
        waitForFavorites()
        search("Alexanderplatz")
        require(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "elevatorRow.")).firstMatch, "search results", timeout: 30)
        clearSearchField()

        let clear = app.buttons["clearRecentSearches"]
        for _ in 1...2 {
            let toggle = app.descendants(matching: .any).matching(identifier: "recentSearches").firstMatch
            require(toggle, "recent searches")
            XCTAssertFalse(clear.exists, "collapsed: no bulk delete")
            XCTAssertFalse(app.descendants(matching: .any)["nearbyHeader"].exists)
            tap(toggle, "recent searches header")
            require(clear, "bulk delete of the expanded recent searches")
            // Running a search and coming back collapses them again.
            tap(app.buttons["Alexanderplatz"], "recent search")
            require(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "elevatorRow.")).firstMatch, "search results", timeout: 30)
            clearSearchField()
        }

        // The back arrow stands where the favorites have the logo (FR24), and
        // leads to them from the results too, dropping the query.
        tap(app.descendants(matching: .any).matching(identifier: "recentSearches").firstMatch, "recent searches header")
        tap(app.buttons["Alexanderplatz"], "recent search")
        require(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "elevatorRow.")).firstMatch, "search results", timeout: 30)
        XCTAssertFalse(app.buttons["aboutButton"].exists)
        tap(app.buttons["backToFavoritesButton"], "back arrow of the search")
        require(app.buttons["aboutButton"], "logo on the favorites")
        waitForFavorites()
    }

    // No motif, no shot: the favorites can be reordered without dragging
    // ("Reihenfolge ändern" in the sort menu), and a removed favorite comes
    // back where it stood with "Rückgängig".
    func off10ReorderAndUndo() {
        launch()
        waitForFavorites()
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "elevatorRow."))
        let before = (0..<rows.count).map { rows.element(boundBy: $0).label }
        XCTAssertGreaterThan(before.count, 1, "the demo favorites")

        tap(app.buttons["Sortieren"].firstMatch, "sort menu")
        tap(app.buttons["Reihenfolge ändern"].firstMatch, "reorder entry of the sort menu")
        let down = app.buttons.matching(identifier: "moveDownButton").firstMatch
        require(down, "arrows in the rows")
        XCTAssertFalse(app.buttons.matching(identifier: "moveUpButton").firstMatch.isEnabled, "first row cannot move up")
        // The arrow names its row.
        XCTAssertTrue(down.label.hasSuffix("nach unten bewegen") && down.label.count > "nach unten bewegen".count, down.label)
        down.tap()
        sleep(1)
        XCTAssertEqual(rows.element(boundBy: 0).label, before[1])
        XCTAssertEqual(rows.element(boundBy: 1).label, before[0])
        tap(app.buttons["reorderDoneButton"], "end of the reorder mode")
        XCTAssertFalse(down.waitForExistence(timeout: 2))

        let moved = (0..<rows.count).map { rows.element(boundBy: $0).label }
        rows.element(boundBy: 1).swipeLeft()
        tap(app.buttons["Entfernen"].firstMatch, "swipe action")
        require(app.buttons["undoRemovalButton"], "undo bar")
        XCTAssertEqual(rows.count, moved.count - 1)
        tap(app.buttons["undoRemovalButton"], "undo")
        sleep(1)
        XCTAssertEqual((0..<rows.count).map { rows.element(boundBy: $0).label }, moved)
        XCTAssertFalse(app.buttons["undoRemovalButton"].exists)
    }

    private func clearSearchField() {
        let field = app.searchFields.firstMatch
        let clear = field.buttons.firstMatch
        if clear.waitForExistence(timeout: 3) { clear.tap() } else {
            field.tap()
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30))
        }
        sleep(1)
    }

    // The detail column's back button is the last bar's first one.
    private func goBack() {
        let bars = app.navigationBars
        bars.element(boundBy: bars.count - 1).buttons.firstMatch.tap()
        sleep(1)
    }

    // MARK: - Device capabilities

    private var isPhone: Bool {
        #if targetEnvironment(macCatalyst)
        false
        #else
        UIDevice.current.userInterfaceIdiom == .phone
        #endif
    }

    // List and detail side by side (the landscape iPad, the Mac) — an empty
    // detail column would fill half the shot with "Kein Aufzug ausgewählt".
    private var hasDetailColumn: Bool {
        #if targetEnvironment(macCatalyst)
        true
        #else
        UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }

    // Opens the broken favorite beside the list, where there is room for it.
    private func fillDetailColumn() {
        guard hasDetailColumn else { return }
        tap(app.buttons["elevatorRow.broken"], "broken favorite")
        require(app.buttons["detailMap"], "detail map", timeout: 20)
        // Map tiles and the Look Around preview need a moment.
        sleep(4)
    }

    // A classic phone screen (width/height ~0.46) — not iPhone Duo's wide
    // outer display (~0.69), whose simulator ignores the lock button and
    // has no editable home screen.
    private var hasPhoneScreen: Bool {
        let size = XCUIScreen.main.screenshot().image.size
        return isPhone && min(size.width, size.height) / max(size.width, size.height) < 0.6
    }

    // The Lock Screen and the widget gallery are scripted on the iPhone
    // only: the Mac has neither, the iPad's Lock Screen comes out black.
    private func requireLiveActivities() throws {
        guard hasPhoneScreen else { throw XCTSkip("Lock Screen shot is iPhone-only (not iPhone Duo)") }
    }

    private func requireHomeScreen() throws {
        guard hasPhoneScreen else { throw XCTSkip("home screen shot is iPhone-only (not iPhone Duo)") }
    }

    // MARK: - System UI labels (de/en)

    private enum System {
        static let allowLocation = ["Beim Verwenden der App erlauben", "Allow While Using App"]
        static let allow = ["Erlauben", "Allow"]
        static let edit = ["Bearbeiten", "Edit"]
        static let addWidget = ["Widget hinzufügen", "Add Widget"]
        static let done = ["Fertig", "Done"]
        static let statusWidget = ["Aufzug-Status", "Elevator status"]
        static let nearbyWidget = ["In der Nähe", "Nearby"]
    }

    // MARK: - Steps

    private func launch(_ arguments: [String] = []) {
        app.launchArguments = ["-HissiDemoData", "YES", "-HissiDemoFavorites", "YES"] + arguments
        #if !targetEnvironment(macCatalyst)
        // The iPad set is landscape: list and detail side by side, the
        // toolbar actions in the detail's bar.
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = .landscapeLeft
        }
        #endif
        app.launch()
    }

    private func waitForFavorites() {
        require(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "elevatorRow.")).firstMatch, "favorites")
        // Let the on-appear refresh land (instant in demo mode) and the
        // list settle.
        sleep(1)
    }

    // A toolbar button — or, where a narrow bar moved it into the overflow
    // menu, the same action from there.
    private func toolbarButton(_ identifier: String) -> XCUIElement {
        let button = app.buttons[identifier]
        if button.waitForExistence(timeout: 3), button.isHittable { return button }
        let overflow = app.buttons["TopOverflowBarButtonItem"]
        if overflow.exists { overflow.tap() }
        return button
    }

    private func search(_ term: String) {
        let field = app.searchFields.firstMatch
        // iPhone Duo's outer display collapses the field into a search
        // button in the side bar; the field appears once it is tapped.
        if !field.waitForExistence(timeout: 5) {
            app.buttons.matching(NSPredicate(format: "label IN %@", ["Suchen", "Search", "Station finden", "Find Station"])).firstMatch.tap()
        }
        tap(field, "search field")
        // Focus, not the keyboard: the iPad simulator may have a hardware
        // keyboard attached, in which case none is drawn.
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        if XCTWaiter.wait(for: [focused], timeout: 5) != .completed { field.tap() }
        field.typeText(term + "\n")
    }

    // The location prompt comes from SpringBoard (absent once granted).
    private func allowLocation() {
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 8) else { return }
        let allow = alert.buttons.matching(NSPredicate(format: "label IN %@", System.allowLocation)).firstMatch
        if allow.exists { allow.tap() } else { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
    }

    // Home screen edit mode → widget gallery → Hissi → the kind's first
    // page (small) → `swipes` sizes further → add.
    private func addWidget(named names: [String], swipes: Int) throws {
        // A location prompt for the previous widget may still be up.
        allowSystemPrompt()
        // The location prompt can drop the gallery back to its search
        // results — then it is still open, already searched for Hissi.
        let hissi = springboard.cells.matching(NSPredicate(format: "label CONTAINS %@", "Hissi")).firstMatch
        if !hissi.exists {
            let editButton = springboard.buttons.matching(NSPredicate(format: "label IN %@", System.edit)).firstMatch
            if !editButton.waitForExistence(timeout: 2) {
                springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)).press(forDuration: 1.5)
            }
            tap(editButton, "home screen edit")
            tap(springboard.buttons.matching(NSPredicate(format: "label IN %@", System.addWidget)).firstMatch, "add widget menu")
            let searchField = springboard.searchFields.firstMatch
            tap(searchField, "widget search")
            searchField.typeText("Hissi")
        }
        tap(hissi, "Hissi in the widget gallery")
        let title = springboard.staticTexts.matching(NSPredicate(format: "label IN %@", names)).firstMatch
        let pager = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45))
        let previous = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.45))
        // The nearby widget's preview already asks for the location.
        allowSystemPrompt()
        for _ in 0..<8 where !(title.exists && title.isHittable) {
            if hissi.exists, hissi.isHittable { hissi.tap(); sleep(1); continue }
            pager.press(forDuration: 0.05, thenDragTo: previous)
            sleep(1)
            allowSystemPrompt(timeout: 1)
        }
        // 20 s, not the default 10: the hosted runner draws the gallery slower
        // than a Mac, and a miss here costs a three-minute retry.
        require(title, "widget \(names[0])", timeout: 20)
        for _ in 0..<swipes {
            pager.press(forDuration: 0.05, thenDragTo: previous)
            sleep(1)
            allowSystemPrompt(timeout: 1)
        }
        // The button's label leads with an icon glyph (" Add Widget").
        let add = springboard.buttons.matching(NSPredicate(
            format: "label ENDSWITH %@ OR label ENDSWITH %@", System.addWidget[0], System.addWidget[1]
        )).firstMatch
        // A location prompt landing at the same moment swallows the tap;
        // the button stays up until the add went through.
        tap(add, "add widget button")
        allowSystemPrompt()
        for _ in 0..<2 where add.exists && add.isHittable {
            add.tap()
            allowSystemPrompt()
        }
        sleep(1)
    }

    // The home button — absent on the Mac, where the tests that need it
    // are skipped anyway.
    private func pressHome() {
        #if !targetEnvironment(macCatalyst)
        XCUIDevice.shared.press(.home)
        #endif
    }

    // "Erlauben" on a SpringBoard prompt, if one shows up.
    private func allowSystemPrompt(timeout: TimeInterval = 5) {
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", System.allow)).firstMatch
        if allow.waitForExistence(timeout: timeout) { allow.tap(); sleep(1) }
    }

    // The Lock Screen with the running Live Activity. Locking goes through a
    // private selector that exists on the simulator; false where the shot
    // can't be taken (no selector, or the lock leaves the app in front, as
    // on iPhone Duo's simulator).
    @discardableResult
    private func lockScreenShot(_ name: String) -> Bool {
        let lock = Selector(("pressLockButton"))
        guard XCUIDevice.shared.responds(to: lock) else { return false }
        XCUIDevice.shared.perform(lock)
        sleep(2)
        // Wakes the display onto the Lock Screen.
        pressHome()
        let activity = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Hissi:")).firstMatch
        // The activity can take a while to land on the Lock Screen.
        require(activity, "Live Activity on the Lock Screen", timeout: 30)
        // The first Live Activity of an app asks for permission below it;
        // the display dims meanwhile. A second home press would unlock, so
        // lock again and wake once more.
        allowSystemPrompt()
        XCUIDevice.shared.perform(lock)
        sleep(2)
        pressHome()
        require(activity, "Live Activity after waking")
        // The wallpaper fades in after the activity.
        sleep(4)
        snap(name)
        pressHome()
        return true
    }

    // MARK: - Capture

    private func tap(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 10) {
        require(element, what, timeout: timeout)
        element.tap()
    }

    // Waits for an element the flow depends on; on a miss it leaves the
    // element hierarchy and a screenshot next to the output, then fails.
    private func require(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 10) {
        if element.waitForExistence(timeout: timeout) { return }
        if let outputDirectory {
            try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
            for (host, hierarchy) in [("app", app.debugDescription), ("springboard", springboard.debugDescription)] {
                try? hierarchy.write(
                    to: outputDirectory.appendingPathComponent("failure-\(what)-\(host).txt"), atomically: true, encoding: .utf8
                )
            }
        }
        snap("failure-\(what)")
        XCTFail("\(what) did not appear within \(Int(timeout)) s")
    }

    private func snap(_ name: String) {
        #if targetEnvironment(macCatalyst)
        // The Mac shot is the window alone; the script centres it on a
        // canvas of the App Store size.
        let screenshot = app.windows.firstMatch.screenshot()
        #else
        let screenshot = XCUIScreen.main.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let outputDirectory else { return }
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try? upright(screenshot.image).write(to: outputDirectory.appendingPathComponent("\(name).png"))
    }

    // A landscape screenshot comes as portrait pixels plus an EXIF rotation,
    // which App Store Connect ignores — it checks the raw dimensions. Redrawn,
    // the pixels themselves are landscape.
    private func upright(_ image: UIImage) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).pngData { _ in
            image.draw(at: .zero)
        }
    }
}
