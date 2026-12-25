import XCTest

/// Проходит приложение как человек: пример, поиск, добавление, правка, отмена, перезапуск.
final class FlowTests: XCTestCase {
    func testMainFlow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)"]
        app.launch()
        let start = app.buttons["Посмотреть на примере"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()

        app.buttons["План"].tap()
        let lock = app.buttons["Закрепить время"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 10))
        let open = app.buttons.matching(identifier: "Закрепить время").count
        lock.tap()
        XCTAssertEqual(app.buttons.matching(identifier: "Закрепить время").count, open - 1)

        app.buttons["Добавить место"].tap()
        XCTAssertTrue(app.buttons["Музей"].waitForExistence(timeout: 10))
        app.buttons["Музей"].tap()
        let save = app.buttons["Сохранить без дня"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 30), "поиск музеев ничего не вернул")
        save.tap()
        app.swipeDown(velocity: .fast)
        if app.textFields["Название или адрес"].exists { app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.09)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95))) }

        app.buttons["Места"].tap()
        XCTAssertTrue(app.staticTexts["16 мест"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        app.buttons["Места"].tap()
        XCTAssertTrue(app.staticTexts["16 мест"].waitForExistence(timeout: 10), "место не сохранилось после перезапуска")
    }
}
