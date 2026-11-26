import XCTest

final class Old: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "GNG-WatchAPP.SchoolAssistant.watchkitapp")
    var i = 0
    func pause(_ s: Double = 1.8) { Thread.sleep(forTimeInterval: s) }
    func shot(_ name: String) {
        i += 1
        try? FileManager.default.createDirectory(atPath: "/tmp/triplet-shots", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/triplet-shots/old-\(String(format: "%02d", i))-\(name).png"))
    }
    func tapScrolling(_ e: XCUIElement) { var n = 0; while !e.isHittable && n < 8 { app.swipeUp(); n += 1 }; e.tap() }

    func testOldVersion() {
        app.launch()
        pause(3)
        shot("home-typed-activities")
        // Creating an activity means typing on the watch.
        app.buttons["+ Add Activity"].tap()
        pause()
        shot("new-activity-form")
        app.textFields.firstMatch.tap()
        pause(2.5)
        shot("typing-on-watch-keyboard")
        print("KB\n" + app.debugDescription)
        let cancel = app.buttons.matching(NSPredicate(format: "label IN {'Cancel','Annuler'}")).firstMatch
        if cancel.exists { cancel.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        pause()
        tapScrolling(app.buttons["Icon"].exists ? app.buttons["Icon"] : app.buttons.element(boundBy: 1))
        pause()
        shot("icon-picker")
        app.swipeDown(); pause(1)
        let close = app.buttons.matching(NSPredicate(format: "label IN {'Close','Fermer','Cancel'}")).firstMatch
        if close.exists { close.tap() }
        pause()
        // Reminder flow.
        tapScrolling(app.buttons["Test Reminder (15s)"])
        pause(1)
        XCUIDevice.shared.press(.home)
        let carousel = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        if carousel.images["SchoolAssistant"].firstMatch.waitForExistence(timeout: 25) {
            pause(2)
            shot("notification")
            carousel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        pause(3)
        shot("reminder")
        app.swipeLeft(); pause()
        shot("all-steps-at-once")
        tapScrolling(app.buttons["✓ Done"])
        pause(2.5)
        shot("done")
    }
}
