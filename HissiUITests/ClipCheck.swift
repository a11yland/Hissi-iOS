import XCTest

final class ClipCheck: XCTestCase {
    private let clip = XCUIApplication(bundleIdentifier: "com.a11yland.Hissi.Clip")
    private func snap(_ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }
    private func launch(_ extra: [String] = []) {
        clip.launchArguments = ["-HissiDemoData", "YES", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + extra
        clip.launch()
    }
    private func audit(_ screen: String) throws {
        try clip.performAccessibilityAudit { issue in
            print("AUDIT \(screen): \(issue.compactDescription) | \(issue.element?.label ?? "-")")
            return true
        }
    }
    private func openStation() {
        let field = clip.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap(); field.typeText("Alexanderplatz")
        let row = clip.buttons["clipStation"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        snap("2-results")
        row.tap()
        XCTAssertTrue(clip.descendants(matching: .any)["clipVerdict"].waitForExistence(timeout: 20))
    }
    func test1Search() throws {
        launch(); XCTAssertTrue(clip.searchFields.firstMatch.waitForExistence(timeout: 20)); sleep(1)
        snap("1-start"); try audit("start")
        openStation(); sleep(1)
        snap("3-station"); try audit("station")
    }
    func test2Nearby() throws {
        launch()
        clip.buttons["clipNearbyButton"].tap()
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = sb.alerts.firstMatch
        if alert.waitForExistence(timeout: 8) { snap("4-permission"); alert.buttons.element(boundBy: 1).tap() }
        let row = clip.descendants(matching: .any)["clipNearbyStation"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30)); sleep(2)
        snap("5-nearby"); try audit("nearby")
        row.tap()
        XCTAssertTrue(clip.descendants(matching: .any)["clipVerdict"].waitForExistence(timeout: 20)); snap("6-nearby-station")
    }
    func test3LargeText() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        sleep(2); snap("7-large-start"); openStation(); sleep(1); snap("8-large-station")
    }
    func test4AppOpensSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["-HissiDemoData", "YES", "-HissiDemoFavorites", "YES", "-HissiDemoOpen", "search", "-AppleLanguages", "(de)"]
        app.launch()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 15) || app.buttons["backToFavoritesButton"].waitForExistence(timeout: 5))
        sleep(1); snap("9-app-search")
    }
    func test5HeadersScale() throws {
        for (name, size) in [("L", "UICTContentSizeCategoryL"), ("AX", "UICTContentSizeCategoryAccessibilityXL")] {
            launch(["-UIPreferredContentSizeCategoryName", size]); sleep(2)
            let link = clip.descendants(matching: .any)["Sozialhelden e.V."].firstMatch
            let header = clip.staticTexts["Daten"].firstMatch
            var tries = 0
            while !(link.exists && link.isHittable) && tries < 6 { clip.swipeUp(velocity: .slow); tries += 1 }
            sleep(1); snap("10-scrolled-\(name)")
            print("AUDIT size \(name): header \(header.exists ? "\(header.frame.height)" : "-") link \(link.exists ? "\(link.frame.height)" : "-")")
            if name == "L" { try audit("scrolled") }
        }
    }
}
