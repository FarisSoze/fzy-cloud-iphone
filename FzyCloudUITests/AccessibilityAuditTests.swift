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
    @MainActor func testBackupScreen() throws { try audit("backupdone") }
    @MainActor func testHomeWhileBackupRuns() throws { try audit("running") }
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
    @MainActor func testBackupScreenLargeText() throws { try audit("backupdone", largeText: true) }
    @MainActor func testBackupClock() throws { try audit("clock") }
    @MainActor func testBackupClockNoNext() throws { try audit("clocknonext") }
    @MainActor func testBackupClockLargeText() throws { try audit("clock", largeText: true) }

    // MARK: - Flows (demo data, nothing leaves the simulator)

    /// A button whose label is exactly `label`, or only contains it (`contains`), once it exists.
    @MainActor
    private func button(_ app: XCUIApplication, _ label: String, contains: Bool = false, timeout: TimeInterval = 8) -> XCUIElement? {
        let query = contains
            ? app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label))
            : app.buttons.matching(NSPredicate(format: "label == %@", label))
        guard query.firstMatch.waitForExistence(timeout: timeout) else { return nil }
        // With a sheet over a sheet both have a "تم": the one that can be tapped is the front one.
        let all = query.allElementsBoundByIndex
        return all.last(where: { $0.isHittable }) ?? all.last
    }

    /// Anything on screen (a heading, a line of text, a combined row) whose label is exactly `label`.
    @MainActor
    private func shown(_ app: XCUIApplication, _ label: String, timeout: TimeInterval = 0) -> Bool {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
        return timeout > 0 ? found.waitForExistence(timeout: timeout) : found.exists
    }

    @MainActor
    @discardableResult
    private func tap(_ app: XCUIApplication, _ label: String, contains: Bool = false, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        guard let found = button(app, label, contains: contains) else {
            print("FLOW|missing button: \(label)")
            XCTFail("no button '\(label)'", file: file, line: line)
            return false
        }
        found.tap()
        sleep(1)
        return true
    }

    /// The dock's three pages and Settings: each opens and shows its own title.
    @MainActor
    func testFlowDockNavigation() throws {
        let app = launch("home")
        tap(app, "الأحداث")
        XCTAssertTrue(shown(app, "كل اللي صار في سحابة البيت، الأحدث فوق.", timeout: 5), "the events page did not open")
        tap(app, "التقرير")
        XCTAssertEqual(app.state, .runningForeground, "the app stopped on the report page")
        tap(app, "الرئيسية")
        XCTAssertNotNil(button(app, "انسخ الآن"), "Home did not come back with its backup button")
        tap(app, "الإعدادات")
        XCTAssertNotNil(button(app, "ترتيب الرئيسية", contains: true), "Settings did not open")
        tap(app, "تم")
        XCTAssertNotNil(button(app, "انسخ الآن"), "Settings did not close")
        print("FLOW|dock navigation done")
    }

    /// "انسخ الآن" on Home: asks first, then the card says a backup is running and the button steps aside;
    /// the demo backup ends by itself and the button comes back.
    @MainActor
    func testFlowBackupNow() throws {
        let app = launch("home")
        XCTAssertNotNil(button(app, "آخر نسخة سليمة", contains: true), "the backup card does not say the last backup is fine")
        tap(app, "انسخ الآن")
        tap(app, "ابدأ النسخ")
        XCTAssertNotNil(button(app, "النسخ شغّال الحين", contains: true), "the card did not switch to 'running'")
        XCTAssertTrue(shown(app, "آخر نسخة مكتملة"), "'last finished copy' is not named apart from the running backup")
        XCTAssertFalse(app.buttons["انسخ الآن"].exists, "the start button stayed while a backup runs")
        XCTAssertNotNil(button(app, "آخر نسخة سليمة", contains: true, timeout: 45), "the card did not go back to 'last backup fine'")
        XCTAssertNotNil(button(app, "انسخ الآن"), "the start button did not come back")
        print("FLOW|backup now done")
    }

    /// The backup card opens the backup screen (now, last finished, schedule) and "تم" closes it.
    @MainActor
    func testFlowBackupScreen() throws {
        let app = launch("home")
        tap(app, "آخر نسخة سليمة", contains: true)
        XCTAssertTrue(shown(app, "الجدول", timeout: 5), "the backup screen did not open")
        XCTAssertTrue(shown(app, "الحين"), "no 'now' section")
        XCTAssertTrue(shown(app, "آخر نسخة مكتملة"), "no 'last finished' section")
        XCTAssertNotNil(button(app, "انسخ الآن"), "no start button on the backup screen")
        tap(app, "انسخ الآن")
        tap(app, "ابدأ النسخ")
        XCTAssertTrue(shown(app, "النسخ شغّال الحين", timeout: 8), "the backup screen did not switch to 'running'")
        tap(app, "تم")
        sleep(1)
        XCTAssertFalse(shown(app, "الجدول"), "the backup screen did not close")
        print("FLOW|backup screen done")
    }

    /// The rows with exactly this label that speak a value, and that value. The automation tree also lists the
    /// plain text inside a row (and Home's own texts behind the sheet); those carry no value and are not VoiceOver stops.
    @MainActor
    private func row(_ app: XCUIApplication, _ label: String) -> (count: Int, value: String) {
        let found = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
        _ = found.firstMatch.waitForExistence(timeout: 6)
        let values = found.allElementsBoundByIndex.compactMap { $0.value as? String }.filter { !$0.isEmpty }
        return (values.count, values.first ?? "")
    }

    /// The schedule under the clock: each time is one element (so VoiceOver reads it once), a time carries its day,
    /// a missing time says so in words, and the drive's state stays.
    @MainActor
    func testFlowBackupClockRows() throws {
        var app = launch("clock")
        var last = row(app, "آخر نسخة ناجحة")
        var next = row(app, "النسخة الجاية")
        let drive = row(app, "قرص النسخ (E)")
        print("FLOW|clock rows: last=\(last.count) '\(last.value)' next=\(next.count) '\(next.value)' drive=\(drive.count) '\(drive.value)'")
        XCTAssertEqual(last.count, 1, "'last successful' is not exactly one element")
        XCTAssertEqual(next.count, 1, "'next run' is not exactly one element")
        XCTAssertEqual(drive.count, 1, "the drive row is not exactly one element")
        XCTAssertTrue(last.value.contains("اليوم") || last.value.contains("أمس"), "the last backup has no day: \(last.value)")
        XCTAssertTrue(last.value.contains(":"), "the last backup has no time: \(last.value)")
        XCTAssertTrue(next.value.contains("اليوم") || next.value.contains("بكرة"), "the next run has no day: \(next.value)")
        XCTAssertTrue(next.value.contains(":"), "the next run has no time: \(next.value)")
        XCTAssertEqual(drive.value, "موصّل", "the drive's state is not shown")

        app = launch("clocknonext")
        last = row(app, "آخر نسخة ناجحة")
        next = row(app, "النسخة الجاية")
        print("FLOW|clock no next: last='\(last.value)' next='\(next.value)'")
        XCTAssertEqual(next.value, "ما فيه موعد محدد", "a missing next run is not said in words")
        XCTAssertTrue(last.value.contains(":"), "the last backup lost its time when the next run is missing")

        app = launch("clocknolast")
        last = row(app, "آخر نسخة ناجحة")
        next = row(app, "النسخة الجاية")
        print("FLOW|clock no last: last='\(last.value)' next='\(next.value)'")
        XCTAssertEqual(last.value, "ما فيه للحين", "a missing last backup is not said in words")
        XCTAssertTrue(next.value.contains(":"), "the next run lost its time when there is no backup yet")

        app = launch("clockclose")
        last = row(app, "آخر نسخة ناجحة")
        next = row(app, "النسخة الجاية")
        print("FLOW|clock same minute: last='\(last.value)' next='\(next.value)'")
        XCTAssertEqual(last.value.split(separator: " ").dropFirst().joined(separator: " "),
                       next.value.split(separator: " ").dropFirst().joined(separator: " "),
                       "the same-minute case does not show the same time of day")
        print("FLOW|backup clock done")
    }

    /// Settings → ترتيب الرئيسية: hiding a section takes it off Home, and the reset button brings it back.
    @MainActor
    func testFlowHomeLayout() throws {
        let app = launch("home")
        XCTAssertTrue(shown(app, "التطبيقات", timeout: 8), "Home has no apps section to begin with")

        tap(app, "الإعدادات")
        tap(app, "ترتيب الرئيسية", contains: true)
        let toggle = app.switches.matching(NSPredicate(format: "label == %@", "التطبيقات")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "the order sheet has no switch for the apps section")
        flip(toggle)
        XCTAssertEqual(toggle.value as? String, "0", "the apps switch did not turn off")
        tap(app, "تم")
        tap(app, "تم")
        sleep(1)
        XCTAssertFalse(shown(app, "التطبيقات"), "the hidden section is still on Home")
        print("FLOW|section hidden: \(!shown(app, "التطبيقات"))")

        // Put it back (the order is kept on the phone, so later tests must find Home as it was).
        tap(app, "الإعدادات")
        tap(app, "ترتيب الرئيسية", contains: true)
        tap(app, "رجّع الترتيب الأصلي")
        tap(app, "تم")
        tap(app, "تم")
        XCTAssertTrue(shown(app, "التطبيقات", timeout: 5), "the section did not come back after the reset")
        print("FLOW|home layout done")
    }

    /// Turns a switch the other way. A tap in the middle of a list row can land on its label, so the knob's own
    /// spot is tried too (on the left here: the screen is right to left).
    @MainActor
    private func flip(_ toggle: XCUIElement) {
        let before = toggle.value as? String
        let knob = toggle.switches.firstMatch
        if knob.exists { knob.tap() } else { toggle.tap() }
        sleep(1)
        for side in [0.08, 0.92] where (toggle.value as? String) == before {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: side, dy: 0.5)).tap()
            sleep(1)
        }
    }

    /// Walks the dock and pulls to refresh; fails only if the app crashes or hangs.
    @MainActor
    func testTabsDoNotCrash() throws {
        let app = launch("home")
        for label in ["الأحداث", "التقرير", "الرئيسية"] {
            tap(app, label)
            XCTAssertEqual(app.state, .runningForeground, "the app stopped after the \(label) page")
        }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        sleep(2)
        XCTAssertEqual(app.state, .runningForeground, "the app stopped after pull to refresh")
        print("FLOW|done")
    }
}
