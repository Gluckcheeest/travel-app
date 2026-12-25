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

        app.buttons["Поездка"].tap()
        let lock = app.buttons["Закрепить время"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 10))
        let open = app.buttons.matching(identifier: "Закрепить время").count
        lock.tap()
        XCTAssertEqual(app.buttons.matching(identifier: "Закрепить время").count, open - 1)

        app.buttons["Добавить"].tap()
        app.buttons["Место"].tap()
        XCTAssertTrue(app.buttons["Музей"].waitForExistence(timeout: 10))
        app.buttons["Музей"].tap()
        let save = app.buttons["Сохранить без дня"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 30), "поиск музеев ничего не вернул")
        save.tap()
        app.swipeDown(velocity: .fast)
        if app.textFields["Название или адрес"].exists { app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.09)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95))) }

        app.buttons["Места"].tap()
        XCTAssertTrue(app.staticTexts["16 мест"].waitForExistence(timeout: 10))

        app.buttons["Поездка"].tap()
        app.buttons["Бюджет"].tap()
        app.buttons["Трата"].firstMatch.tap()
        let sum = app.textFields["Сумма"]
        XCTAssertTrue(sum.waitForExistence(timeout: 10))
        sum.tap(); sum.typeText("12,50")
        app.buttons["Записать трату"].tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "12,50")).firstMatch.waitForExistence(timeout: 10), "трата не появилась в списке")

        app.buttons["Дневник"].tap()
        app.buttons["Запись"].firstMatch.tap()
        let title = app.textFields["Заголовок"].exists ? app.textFields["Заголовок"] : app.textViews["Заголовок"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(); title.typeText("Test day")
        app.buttons["Сохранить"].tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Test day")).firstMatch.waitForExistence(timeout: 10), "запись не появилась в дневнике")
        app.terminate()
        app.launch()
        app.buttons["Места"].tap()
        XCTAssertTrue(app.staticTexts["16 мест"].waitForExistence(timeout: 10), "место не сохранилось после перезапуска")
    }
}
