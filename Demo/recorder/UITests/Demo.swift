import XCTest

final class Demo: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "GNG-WatchAPP.SchoolAssistant.watchkitapp")
    let shots = "/tmp/triplet-demo/shots"
    var shotIndex = 0
    func hold(_ s: Double = 2.2) { Thread.sleep(forTimeInterval: s) }
    func shot(_ name: String) {
        shotIndex += 1
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(shots)/new-\(String(format: "%02d", shotIndex))-\(name).png"))
    }

    func testNewVersion() {
        app.launchArguments = ["-demoReminder", "YES"]
        app.launch()
        hold(2)
        shot("empty-before-calendar")
        // The recording script adds the event in the Mac's Calendar app now (signal file).
        FileManager.default.createFile(atPath: "/tmp/triplet-demo/ADD_EVENT", contents: nil)
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'row-Science'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 40), "event never appeared")
        hold(3)
        shot("event-appears-live")
        XCUIDevice.shared.press(.home)
        let carousel = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        guard carousel.images["SchoolAssistant"].firstMatch.waitForExistence(timeout: 30) else {
            XCTFail("notification not shown"); return
        }
        hold(2.8)
        shot("notification")
        carousel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        hold(2.8)
        shot("reminder-photo")
        app.buttons["readTitle"].tap()
        hold(2)
        app.swipeLeft()
        hold(2.2)
        shot("step-1")
        app.buttons["nextStep"].tap(); hold()
        shot("step-2")
        app.buttons["nextStep"].tap(); hold()
        shot("step-3")
        app.buttons["doneButton"].tap()
        hold(3)
        shot("done")
    }
}
