import XCTest
final class Flow:XCTestCase {
    @MainActor func testScreens() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-fixture"]
        app.launch()
        func capture(_ name:String) {
            let item = XCTAttachment(screenshot:app.screenshot())
            item.name = name
            item.lifetime = .keepAlways
            add(item)
        }
        func tap(_ id:String) {
            let b = app.buttons[id].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout:10),id)
            b.tap()
        }
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout:15))
        capture("Home")
        for i in 1...3 {
            app.tabBars.buttons.element(boundBy:i).tap()
            capture(["","Tools","Scan","Files"][i])
        }
        app.tabBars.buttons.element(boundBy:0).tap()
        tap("tool-compose")
        tap("up")
        capture("Order")
        tap("process")
        XCTAssertTrue(app.buttons["save"].waitForExistence(timeout:10))
        capture("Preview")
        tap("save")
        XCTAssertTrue(app.buttons["share"].waitForExistence(timeout:10))
        capture("Saved")
        tap("done")
        app.tabBars.buttons.element(boundBy:3).tap()
        capture("History")
    }
}
