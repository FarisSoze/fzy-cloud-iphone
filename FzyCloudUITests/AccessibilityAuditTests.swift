import XCTest

/// Runs Apple's accessibility audit on every screen in demo mode (no network), in the simulator on GitHub Actions.
/// Report only: every issue is printed as one `A11Y|screen|type|summary|detail|element` line and never fails the build,
/// so `scripts/a11y.sh` can collect them into out/a11y.txt. A crash or a screen that stops responding does fail.
final class AccessibilityAuditTests: XCTestCase {

    @MainActor
    private func launch(_ screen: String, largeText: Bool = false) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-screen", screen, "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "\(screen): the app did not come to the foreground")
        sleep(3)
        return app
    }

    private static func kind(_ type: XCUIAccessibilityAuditType) -> String {
        if type == .contrast { return "contrast" }
        if type == .elementDetection { return "elementDetection" }
        if type == .hitRegion { return "hitRegion" }
        if type == .sufficientElementDescription { return "description" }
        if type == .dynamicType { return "dynamicType" }
        if type == .textClipped { return "textClipped" }
        if type == .trait { return "trait" }
        return "other(\(type.rawValue))"
    }

    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "|", with: "/")
    }

    @MainActor
    private func audit(_ screen: String, largeText: Bool = false) throws {
        let app = launch(screen, largeText: largeText)
        let name = screen + (largeText ? "+largeText" : "")
        try app.performAccessibilityAudit(for: .all) { issue in
            var element = "-"
            if let item = issue.element {
                element = "type=\(item.elementType.rawValue) label='\(Self.clean(item.label))' id='\(item.identifier)' frame=\(item.frame)"
            }
            print("A11Y|\(name)|\(Self.kind(issue.auditType))|\(Self.clean(issue.compactDescription))|\(Self.clean(issue.detailedDescription))|\(element)")
            return true
        }
        print("A11Y-DONE|\(name)")
        XCTAssertEqual(app.state, .runningForeground, "\(name): the app stopped")
    }

    @MainActor func testWelcome() throws { try audit("welcome") }
    @MainActor func testHome() throws { try audit("home") }
    @MainActor func testBackupRunning() throws { try audit("backup") }
    @MainActor func testEvents() throws { try audit("events") }
    @MainActor func testReport() throws { try audit("report") }
    @MainActor func testSettings() throws { try audit("settings") }
    @MainActor func testOffline() throws { try audit("offline") }
    @MainActor func testProblems() throws { try audit("problems") }
    @MainActor func testAllApps() throws { try audit("apps") }
    @MainActor func testAppDetail() throws { try audit("appdetail") }
    @MainActor func testMode() throws { try audit("mode") }
    @MainActor func testAppDetailLargeText() throws { try audit("appdetail", largeText: true) }
    @MainActor func testHomeLargeText() throws { try audit("home", largeText: true) }
    @MainActor func testEventsLargeText() throws { try audit("events", largeText: true) }
    @MainActor func testSettingsLargeText() throws { try audit("settings", largeText: true) }

    /// Walks the tabs and pulls to refresh; fails only if the app crashes or hangs.
    @MainActor
    func testTabsDoNotCrash() throws {
        let app = launch("home")
        let tabs = app.tabBars.buttons
        print("FLOW|tab buttons: \(tabs.count)")
        for index in 0..<tabs.count {
            tabs.element(boundBy: index).tap()
            sleep(1)
            XCTAssertEqual(app.state, .runningForeground, "the app stopped after tab \(index)")
        }
        if tabs.count > 0 { tabs.element(boundBy: 0).tap() }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground, "the app stopped after pull to refresh")
        print("FLOW|done")
    }
}
