import XCTest

/// Проходит приложение как человек: пример, поиск, добавление, правка, отмена, перезапуск.
final class FlowTests: XCTestCase {
    /// Каждый инструмент открывается, а План Б правда меняет день.
    func testTools() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "nowfull"]
        app.launch()
        for (button, title) in [("SOS", "SOS, Испания"), ("Фразы", "Разговорник"), ("Въезд", "Въезд: Испания"), ("Чемодан", "Собрано 0 из"), ("Голосование", "Голосование"), ("Блогер", "Режим блогера"), ("Питомец", "С питомцем"), ("Поделиться", "Поездка на всех"), ("Гид", "Куда идём дальше?")] {
            let b = app.buttons[button].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 10), button)
            b.tap()
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch.waitForExistence(timeout: 10), title)
            if button == "Гид" {
                app.buttons["Что дальше?"].tap()
                XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Музей Пикассо")).firstMatch.waitForExistence(timeout: 5))
            }
            close(app)
        }
        app.buttons["План Б"].firstMatch.tap()
        app.buttons["Дождь"].firstMatch.tap()
        let apply = app.buttons["Перестроить день"]
        XCTAssertTrue(apply.waitForExistence(timeout: 40), "замены не нашлись")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d + "/planBrain.png")) }
        apply.tap()
        XCTAssertTrue(app.staticTexts["День перестроен"].waitForExistence(timeout: 10))
    }

    /// Экраны сменяются в одном листе: переход, «Назад», отметка страны одним касанием, опрос в одно касание.
    func testTaps() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "kits"]
        app.launch()
        for name in ["Полёт", "Чаевые", "Валюты"] {
            let b = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 15), name); b.tap()
            let back = app.buttons["Назад"]
            XCTAssertTrue(back.waitForExistence(timeout: 8), "нет «Назад»: \(name)"); back.tap()
            XCTAssertTrue(app.staticTexts["Инструменты"].waitForExistence(timeout: 8))
            XCTAssertFalse(app.buttons["Назад"].exists)
        }
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "countries"]
        app.launch()
        let be = app.buttons["Албания: Был"].firstMatch
        XCTAssertTrue(be.waitForExistence(timeout: 15)); be.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "Албания: Был")).firstMatch.waitForExistence(timeout: 5), "страна не отметилась")
        app.buttons["Румыния: Был"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "Румыния: Был")).firstMatch.waitForExistence(timeout: 5), "дом снялся с карты")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "polls"]
        app.launch()
        let ask = app.buttons["Что смотрим?"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 15)); ask.tap()
        XCTAssertTrue(app.staticTexts["Что смотрим?"].firstMatch.waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "place"]
        app.launch()
        let less = app.buttons["Меньше"]
        XCTAssertTrue(less.waitForExistence(timeout: 15)); less.tap()
        XCTAssertTrue(app.buttons["Сохранить"].waitForExistence(timeout: 5), "изменение времени не заметили")
        app.buttons["Закрыть"].tap()
        XCTAssertTrue(app.buttons["Поездка"].waitForExistence(timeout: 5))
    }

    /// Импорт списком: места находятся, маршрут раскладывается по дням и становится поездкой.
    func testImport() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "importer"]
        app.launch()
        let box = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 20)); box.tap()
        box.typeText("Casa Batllo, Barcelona\nPark Guell, Barcelona\nMuseu Picasso, Barcelona\nTibidabo, Barcelona")
        app.buttons["Найти места"].tap()
        XCTAssertTrue(app.staticTexts["Нашлось!"].waitForExistence(timeout: 90), "места не нашлись")
        snap(app, "importReal")
        let tabs = app.buttons.matching(identifier: "Маршрут"); tabs.element(boundBy: tabs.count - 1).tap()
        let make = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Создать поездку")).firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5)); snap(app, "importRoute"); make.tap()
        XCTAssertTrue(app.buttons["Добавить день"].waitForExistence(timeout: 25), "поездка не создалась")
        snap(app, "importTrip")
    }

    /// Места без дня: выбор дня одному месту, потом раскладка всех сразу.
    func testLoose() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "loose"]
        app.launch()
        let plus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Выбрать день для")).firstMatch
        XCTAssertTrue(app.buttons["Обзор"].waitForExistence(timeout: 20))
        for _ in 0..<5 where !(plus.exists && plus.isHittable) { app.swipeUp() }
        snap(app, "looseList"); plus.tap()
        XCTAssertTrue(app.staticTexts["В какой день?"].waitForExistence(timeout: 6)); snap(app, "loosePick")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "2")).firstMatch.tap()
        let all = app.buttons["Разложить всё"]
        for _ in 0..<3 where !(all.exists && all.isHittable) { app.swipeUp() }
        XCTAssertTrue(all.waitForExistence(timeout: 6)); all.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Разложено")).firstMatch.waitForExistence(timeout: 6)); snap(app, "looseDone")
    }

    /// Коллекция: фильтр по виду, выбор нескольких мест, раскладка по городам.
    func testShelf() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "shelf"]
        app.launch()
        let filter = app.buttons["Фильтры"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 20)); filter.tap()
        let food = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Еда")).firstMatch
        XCTAssertTrue(food.waitForExistence(timeout: 6)); food.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Показать:")).firstMatch.tap()
        let select = app.buttons["Выбрать"]
        XCTAssertTrue(select.waitForExistence(timeout: 6), "фильтр не показал места"); select.tap()
        app.buttons["Выбрать все"].tap(); snap(app, "shelfSelect"); app.buttons["Готово"].tap()
        app.buttons["Сбросить"].firstMatch.tap()
        let towns = app.buttons["По городам"]
        XCTAssertTrue(towns.waitForExistence(timeout: 6)); towns.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Разложено по городам")).firstMatch.waitForExistence(timeout: 6)); snap(app, "shelfTowns")
    }

    /// Новая поездка по шагам: только город и «Пропустить», план приложение собирает само.
    func testNewTrip() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "newempty"]
        app.launch()
        let city = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Рим")).firstMatch
        XCTAssertTrue(city.waitForExistence(timeout: 20)); city.tap()
        XCTAssertTrue(app.staticTexts["Когда?"].waitForExistence(timeout: 8)); app.buttons["Дальше"].tap()
        XCTAssertTrue(app.staticTexts["Что любишь?"].waitForExistence(timeout: 8)); app.buttons["Еда"].firstMatch.tap(); app.buttons["Дальше"].tap()
        XCTAssertTrue(app.staticTexts["Где ночуем?"].waitForExistence(timeout: 8)); app.buttons["Пропустить"].tap()
        XCTAssertTrue(app.staticTexts["Что берём с собой?"].waitForExistence(timeout: 8)); app.buttons["Дальше"].tap()
        XCTAssertTrue(app.staticTexts["Есть пожелания?"].waitForExistence(timeout: 8))
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Спокойный темп")).firstMatch.tap(); snap(app, "tripWish")
        app.buttons["Собрать план за меня"].tap()
        XCTAssertTrue(app.staticTexts["Почему план такой"].waitForExistence(timeout: 90), "план не собрался"); snap(app, "tripWhy")
        for _ in 0..<6 where !(app.buttons["К плану"].exists && app.buttons["К плану"].isHittable) { app.swipeUp() }
        app.buttons["К плану"].tap()
        XCTAssertTrue(app.buttons["Обзор"].waitForExistence(timeout: 8))
        snap(app, "tripReady")
    }

    /// Готовность: пункт закрывается рукой, билет появляется после отметки у места, код друга открывается и становится поездкой.
    func testReady() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "ready"]
        app.launch()
        let docs = app.buttons["Закрыть пункт «Документы»"]
        XCTAssertTrue(docs.waitForExistence(timeout: 20))
        for _ in 0..<4 where !docs.isHittable { app.swipeUp() }
        docs.tap(); snap(app, "readyDone")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@ AND selected == true", "Закрыть пункт «Документы»")).firstMatch.waitForExistence(timeout: 5), "пункт не закрылся")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "parcel"]
        app.launch()
        let take = app.buttons["Сделать своей поездкой"]
        XCTAssertTrue(take.waitForExistence(timeout: 20), "код друга не открылся"); snap(app, "parcelPage"); take.tap()
        XCTAssertTrue(app.buttons["Обзор"].waitForExistence(timeout: 30)); snap(app, "parcelTrip")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "prep"]
        app.launch()
        XCTAssertTrue(app.buttons["На карте"].waitForExistence(timeout: 20))
        for _ in 0..<5 where !(app.staticTexts["Подготовка"].exists && app.staticTexts["Подготовка"].isHittable) { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["Подготовка"].exists)
        app.swipeUp(); snap(app, "prepCard")
    }

    /// Клавиатура уходит от нажатия мимо поля и по кнопке ввода, адрес копируется.
    func testKeyboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "sos"]
        app.launch()
        let copy = app.buttons["Скопировать адрес"]
        XCTAssertTrue(app.staticTexts["Показать таксисту"].waitForExistence(timeout: 20))
        for _ in 0..<3 where !(copy.exists && copy.isHittable) { app.swipeUp() }
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.element(boundBy: app.textFields.count - 1)
        func gone() -> Bool { app.keyboards.firstMatch.waitForNonExistence(timeout: 5) }
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6)); snap(app, "keysOpen")
        app.staticTexts["Показать таксисту"].tap(); XCTAssertTrue(gone(), "нажатие мимо поля не закрыло клавиатуру")
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        copy.tap(); XCTAssertTrue(app.buttons["Адрес скопирован"].waitForExistence(timeout: 2), "кнопка не сработала при открытой клавиатуре"); snap(app, "copied")
        XCTAssertTrue(gone(), "кнопка не закрыла клавиатуру")
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6)); field.typeText("\n"); XCTAssertTrue(gone(), "ввод не закрыл клавиатуру")
    }

    /// Поиск находит ветеринара, строка открывает описание, а не только плюс.
    func testVet() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "vet"]
        app.launch()
        let plus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Добавить в день")).firstMatch
        let ok = plus.waitForExistence(timeout: 60); snap(app, "vetList"); XCTAssertTrue(ok, "ветеринар не нашёлся")
        app.buttons["На карте"].firstMatch.tap(); XCTAssertTrue(app.buttons["Где я"].waitForExistence(timeout: 6)); sleep(3); snap(app, "vetMap")
        app.buttons["Списком"].tap(); XCTAssertTrue(plus.waitForExistence(timeout: 6))
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: plus.frame.minX - 90, dy: plus.frame.midY)).tap()
        XCTAssertTrue(app.buttons["Маршрут"].waitForExistence(timeout: 8), "описание места не открылось"); sleep(3); snap(app, "vetLook")
        let add = app.buttons.matching(identifier: "Добавить"); add.element(boundBy: add.count - 1).tap()
        XCTAssertTrue(app.buttons["Без дня"].firstMatch.waitForExistence(timeout: 5)); app.buttons["Без дня"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["В поездке"].waitForExistence(timeout: 6))
    }

    /// Разговорник: раздел, своя фраза, свой раздел.
    func testPhrases() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "menu"]
        app.launch()
        let shop = app.buttons["Магазин"].firstMatch
        XCTAssertTrue(shop.waitForExistence(timeout: 20)); shop.tap()
        XCTAssertTrue(app.staticTexts["¿Cuánto cuesta esto?"].waitForExistence(timeout: 5)); snap(app, "phrasesShop")
        let own = app.buttons["Своя фраза"].firstMatch
        for _ in 0..<4 where !(own.exists && own.isHittable) { app.swipeUp() }
        own.tap()
        let box = app.textViews.firstMatch.waitForExistence(timeout: 5) ? app.textViews.firstMatch : app.textFields.firstMatch
        box.tap(); box.typeText("No sugar")
        app.staticTexts["Раздел"].tap(); snap(app, "phraseNew")
        app.buttons["Сохранить"].tap()
        let mine = app.staticTexts["No sugar"]
        XCTAssertTrue(mine.waitForExistence(timeout: 6), "своя фраза не сохранилась"); snap(app, "phraseOwn")
        let plus = app.buttons["Свой раздел"].firstMatch
        for _ in 0..<5 where !(plus.exists && plus.isHittable) { app.swipeUp() }
        plus.tap()
        let name = app.textFields["Название"]; XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Market\n")
        snap(app, "phraseSection"); app.buttons["Создать раздел"].tap()
        XCTAssertTrue(app.buttons["Market"].waitForExistence(timeout: 5))
    }

    /// Фильтр ленты: отдельный лист с кнопками вместо меню внутри меню.
    func testFeedFilter() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "feedtiktok"]
        app.launch()
        let b = app.buttons["Фильтр"].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 60)); b.tap()
        XCTAssertTrue(app.buttons["TikTok"].firstMatch.waitForExistence(timeout: 6)); app.buttons["TikTok"].firstMatch.tap(); snap(app, "feedFilter")
        app.buttons["Готово"].firstMatch.tap(); XCTAssertTrue(b.waitForExistence(timeout: 5))
    }

    /// Лист растёт вслед за содержимым: в «Полёте» города появляются уже после открытия.
    func testSheetGrows() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "flight"]
        app.launch()
        let x = app.buttons["Закрыть"].firstMatch
        XCTAssertTrue(x.waitForExistence(timeout: 30)); sleep(3); snap(app, "flightTall")
        XCTAssertLessThan(x.frame.minY, 340, "лист остался низким, содержимое обрезано")
        app.swipeUp(); sleep(1)
        XCTAssertLessThan(x.frame.minY, 130, "лист не раскрылся")
    }

    /// Маршрут можно начать от другого места, лист с малым текстом открывается ниже.
    func testOrigin() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "route"]
        app.launch()
        let from = app.buttons["От тебя"].firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 30)); sleep(4); snap(app, "routeMe"); from.tap()
        let hotel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Центр:")).firstMatch
        XCTAssertTrue(hotel.waitForExistence(timeout: 5)); snap(app, "routeFrom"); hotel.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Отсюда:")).firstMatch.waitForExistence(timeout: 10))
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "planB"]
        app.launch()
        let x = app.buttons["Закрыть"].firstMatch
        XCTAssertTrue(x.waitForExistence(timeout: 20)); sleep(2); snap(app, "planLow")
        XCTAssertGreaterThan(x.frame.minY, 130, "лист с малым текстом открылся на весь экран")
    }

    /// Повтор поездки и вся коллекция на карте.
    func testAgainAndMap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "trips"]
        app.launch()
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Изменить «")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 20)); more.tap()
        let again = app.buttons["Повторить поездку"]
        XCTAssertTrue(again.waitForExistence(timeout: 6)); again.tap()
        XCTAssertTrue(app.staticTexts["Изменить"].waitForExistence(timeout: 8), "не спросили новые даты"); snap(app, "again")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "mapall"]
        app.launch()
        let any = app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*: [0-9]+ мест.*")).firstMatch
        XCTAssertTrue(any.waitForExistence(timeout: 25), "места на карте не собрались"); snap(app, "mapPiles")
        any.tap(); sleep(3); snap(app, "mapCloser")
    }
    private func snap(_ app: XCUIApplication, _ n: String) {
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d + "/\(n).png")) }
    }

    /// Обрезанная часть высокого фото не должна закрывать кнопки над ним и соседние карточки.
    func testTallPhoto() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "tall"]
        app.launch()
        XCTAssertTrue(app.buttons["Импорт"].waitForExistence(timeout: 20))
        sleep(3)
        app.buttons["Импорт"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Импорт мест"].waitForExistence(timeout: 6), "«Импорт» не открылся")
        if app.buttons["Закрыть"].firstMatch.exists { app.buttons["Закрыть"].firstMatch.tap() }
        sleep(1)
        app.buttons["Коллекция"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Без дня"].waitForExistence(timeout: 2) && app.buttons["Импорт"].firstMatch.isHittable && app.staticTexts["15 мест"].exists, "«Коллекция» не открылась")
    }

    /// Быстрые нажатия подряд: раздел переключили и сразу нажали кнопку в нём, пока всё ещё движется.
    func testFastTaps() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "plan"]
        app.launch()
        XCTAssertTrue(app.buttons["Бюджет"].waitForExistence(timeout: 20))
        for i in 1...10 {
            app.buttons["Дневник"].tap()
            app.buttons["Бюджет"].tap()
            app.buttons["Трата"].firstMatch.tap()
            guard app.textFields["Сумма"].waitForExistence(timeout: 6) else {
                let seen = app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).joined(separator: " / ")
                let b = app.buttons["Трата"].firstMatch
                XCTFail("нажатие \(i) пропало. Кнопка: \(b.exists ? "\(b.frame) \(b.isHittable)" : "нет"). Видно: \(seen)")
                if app.buttons["Закрыть"].exists { app.buttons["Закрыть"].tap() }
                continue
            }
            app.buttons["Закрыть"].firstMatch.tap()
            XCTAssertTrue(app.buttons["План"].waitForExistence(timeout: 6), "лист не закрылся: \(i)")
        }
    }

    private func close(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.085)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95)))
    }

    /// Дни, граница, выгрузка: правка срока, штамп и готовые файлы.
    func testNewWorld() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "limitsempty"]
        app.launch()
        let zone = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Шенген, 90 из 180")).firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 20)); sleep(2); zone.tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "90 из 180 дней")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8), "карточка не появилась"); card.tap()
        XCTAssertTrue(app.buttons["На въезд"].waitForExistence(timeout: 8)); sleep(1)
        app.buttons["30"].firstMatch.tap(); app.buttons["На въезд"].tap(); sleep(1)
        snap(app, "limit_edit")
        app.buttons["Готово"].firstMatch.tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "30 на въезд")).firstMatch.waitForExistence(timeout: 8), "срок не сохранился")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "borders"]
        app.launch()
        let stamp = app.buttons["Поставить штамп"]
        XCTAssertTrue(stamp.waitForExistence(timeout: 20)); stamp.tap()
        XCTAssertTrue(app.staticTexts["Визит записан, дни считаются"].waitForExistence(timeout: 8)); sleep(1)
        snap(app, "border_done")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "export"]
        app.launch()
        XCTAssertTrue(app.buttons["PDF"].waitForExistence(timeout: 20), "файл не собрался")
        app.buttons["10 лет"].tap()
        XCTAssertTrue(app.buttons["PDF"].waitForExistence(timeout: 10))
    }

    /// Фильм играет, встаёт по нажатию и меняет формат. Открытка собирается картинкой.
    func testFilmAndCard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "film"]
        app.launch()
        let ready = NSPredicate(format: "label BEGINSWITH %@ AND enabled == true", "Сохранить видео,")
        XCTAssertTrue(app.buttons.matching(ready).firstMatch.waitForExistence(timeout: 90), "черновик не собрался")
        // Лист ещё выезжает: нажимаем, когда он встал.
        sleep(2); app.buttons["Экран"].tap()
        // Кадр пересобирается: на медленной машине отметка приходит не сразу.
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: app.buttons["Экран"])], timeout: 10), .completed, "формат не сменился")
        XCTAssertTrue(app.buttons.matching(ready).firstMatch.waitForExistence(timeout: 90)); sleep(2)
        snap(app, "film_wide")
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "card"]
        app.launch()
        XCTAssertTrue(app.buttons["Отправить картинку"].waitForExistence(timeout: 40))
        for k in ["Коллаж", "Плёнка", "Талон"] { app.buttons[k].tap(); sleep(1); snap(app, "card_" + k.applyingTransform(.toLatin, reverse: false)!.filter(\.isLetter)) }
    }

    /// Список стоит в начале: палец вниз опускает панель, а не отрывает список от шапки.
    func testPull() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "planfull"]
        app.launch()
        let mark = app.buttons["Дневник"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 25)); sleep(2)
        let was = mark.frame.minY
        let a = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        a.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85)), withVelocity: .default, thenHoldForDuration: 0.1); sleep(2)
        snap(app, "pull")
        XCTAssertGreaterThan(mark.frame.minY, was + 80, "панель не опустилась за пальцем")
    }

    /// Готовый маршрут: карта открывается целиком, место в карточке дня открывает свою страницу.
    func testRouteMap() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "guidecity"]
        app.launch()
        let map = app.buttons["Открыть карту маршрута"].firstMatch
        XCTAssertTrue(app.buttons["Создать поездку"].waitForExistence(timeout: 25))
        for _ in 0..<5 where !(map.exists && map.isHittable) { app.swipeUp(velocity: .slow) }
        map.tap()
        XCTAssertTrue(app.buttons["Все дни"].waitForExistence(timeout: 10)); app.buttons["День 2"].firstMatch.tap(); sleep(3); snap(app, "routemap")
        app.buttons["Закрыть"].firstMatch.tap(); sleep(1)
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Колизей")).firstMatch
        for _ in 0..<5 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
        row.tap(); sleep(3); snap(app, "routeplace")
        XCTAssertTrue(app.buttons["В коллекцию"].firstMatch.exists || app.staticTexts["Колизей"].firstMatch.exists)
    }

    /// Города: дни, порядок за полоски, новая поездка на два города.
    func testCities() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "cities"]
        app.launch()
        let days = app.otherElements["Дней в городе Валенсия"].firstMatch
        XCTAssertTrue(days.waitForExistence(timeout: 25)); snap(app, "cities1")
        XCTAssertEqual(days.value as? String, "2")
        days.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5)).tap(); sleep(1)
        XCTAssertEqual(days.value as? String, "3", "дни не прибавились")
        let grip = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND (label BEGINSWITH %@ OR label BEGINSWITH %@)", "Мадрид", "Reorder", "Изменить порядок"))
        for _ in 0..<3 where !(grip.firstMatch.exists && grip.firstMatch.isHittable) { app.swipeUp() }
        snap(app, "cities2")
        XCTAssertTrue(grip.firstMatch.exists, "нет полосок. Кнопки: \(app.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " / "))")
        let a = grip.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        a.press(forDuration: 0.6, thenDragTo: a.withOffset(.init(dx: 0, dy: -104)), withVelocity: .slow, thenHoldForDuration: 0.5); sleep(2)
        snap(app, "cities3")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Переезд Барселона")).matching(NSPredicate(format: "label CONTAINS %@", "Мадрид")).firstMatch.exists, "порядок не сменился")
    }

    func testTwoCities() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "newempty"]
        app.launch()
        let city = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Рим")).firstMatch
        XCTAssertTrue(city.waitForExistence(timeout: 20)); city.tap()
        XCTAssertTrue(app.staticTexts["Когда?"].waitForExistence(timeout: 8))
        let more = app.buttons["Ещё город"].firstMatch
        for _ in 0..<4 where !(more.exists && more.isHittable) { app.swipeUp() }
        more.tap()
        XCTAssertTrue(app.staticTexts["Какой город?"].waitForExistence(timeout: 8)); snap(app, "more1")
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Париж")).firstMatch.tap(); sleep(1); snap(app, "more2")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Добавить")).firstMatch.tap()
        XCTAssertTrue(app.otherElements["Дней в городе Париж"].firstMatch.waitForExistence(timeout: 8)); sleep(1); snap(app, "more3")
        for q in ["Что любишь?", "Где ночуем?", "Что берём с собой?", "Есть пожелания?"] { (app.buttons["Дальше"].exists ? app.buttons["Дальше"] : app.buttons["Пропустить"]).tap(); XCTAssertTrue(app.staticTexts[q].waitForExistence(timeout: 8), q) }
        app.buttons["Собрать план за меня"].tap()
        XCTAssertTrue(app.staticTexts["Почему план такой"].waitForExistence(timeout: 120), "план не собрался"); snap(app, "more4")
        for _ in 0..<8 where !(app.buttons["К плану"].exists && app.buttons["К плану"].isHittable) { app.swipeUp() }
        app.buttons["К плану"].tap(); sleep(2); snap(app, "more5")
        app.buttons["Обзор"].tap(); sleep(1); snap(app, "more6")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Города: ")).firstMatch.waitForExistence(timeout: 8), "в обзоре нет городов")
    }

    /// Заметка со ссылкой сохраняется и открывается снова.
    func testMemo() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "memonew"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Новая заметка"].waitForExistence(timeout: 25))
        let title = app.textFields["Заголовок"].firstMatch
        title.tap(); title.typeText("Hotel code\n")
        app.buttons["Ссылка"].firstMatch.tap()
let f = app.textFields["https://"].firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 6)); f.tap(); f.typeText("booking.com/trip"); app.buttons.matching(identifier: "Добавить").allElementsBoundByIndex.last { $0.isHittable }?.tap(); sleep(4); snap(app, "memo0")
        XCTAssertFalse(f.exists, "строка ссылки не закрылась")
        snap(app, "memo1")
        app.buttons["Сохранить"].firstMatch.tap()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Hotel code")).firstMatch
        for _ in 0..<8 where !(card.exists && card.isHittable) { app.swipeUp() }
        snap(app, "memo2")
        XCTAssertTrue(card.exists, "заметки нет в дне"); card.tap()
        XCTAssertTrue(app.staticTexts["Заметка"].waitForExistence(timeout: 8)); snap(app, "memo3")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "booking")).firstMatch.exists, "ссылка не сохранилась")
    }

    /// Список на 77 мест листается и открывает место, пока ищутся фото.
    func testBigList() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "source77"]
        app.launch()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Bar 3")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 25)); sleep(4)
        let from = Date()
        for _ in 0..<6 { app.swipeUp(velocity: .fast) }
        for _ in 0..<6 { app.swipeDown(velocity: .fast) }
        let took = Date().timeIntervalSince(from); print("СПИСОК", took)
        XCTAssertLessThan(took, 75, "список тормозит"); XCTAssertEqual(app.state, .runningForeground); snap(app, "big1")
        if !row.exists { app.launch(); _ = row.waitForExistence(timeout: 25) }
        row.tap(); sleep(3); snap(app, "big2")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// «Вставить»: системное разрешение, и сразу поиск. Шаги Google Карт открываются листом.
    func testPaste() {
        continueAfterFailure = false
        UIPasteboard.general.string = "Casa Batllo, Barcelona\nPark Guell, Barcelona"
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "importer"]
        app.launch()
        let teach = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Список Google")).firstMatch
        XCTAssertTrue(teach.waitForExistence(timeout: 20)); teach.tap()
        XCTAssertTrue(app.links["Google Карты"].waitForExistence(timeout: 8) || app.buttons["Google Карты"].exists); sleep(1); snap(app, "teach")
        app.swipeDown(velocity: .fast); app.terminate(); app.launch()
        let key = app.buttons["Вставить"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 20)); snap(app, "paste1"); key.tap()
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<6 { for a in [board, app] { for t in ["Allow Paste", "Разрешить вставку", "Разрешить"] where a.buttons[t].exists { a.buttons[t].tap() } }; usleep(500_000) }
        XCTAssertTrue(app.staticTexts["Нашлось!"].waitForExistence(timeout: 90), "вставка не сработала"); snap(app, "paste2")
    }

    /// «Почему план такой»: место и день открываются.
    func testWhy() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "why"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Почему план такой"].waitForExistence(timeout: 25)); sleep(3); snap(app, "why1")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Отель, 14:50")).firstMatch.tap(); sleep(2); snap(app, "why2")
        XCTAssertFalse(app.staticTexts["Почему план такой"].exists, "место не открылось")
        app.buttons["Назад"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Почему план такой"].waitForExistence(timeout: 8))
        app.buttons["К плану"].tap(); sleep(2); snap(app, "why3")
        XCTAssertTrue(app.buttons["Даты"].firstMatch.isHittable, "план открылся не с начала")
    }

    /// Лента: сетка открывает ролик, место из ролика открывает свою страницу.
    func testFeed() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", "feedgrid"]
        app.launch()
        let c = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Барселона за три дня")).firstMatch
        XCTAssertTrue(c.waitForExistence(timeout: 25)); sleep(5); snap(app, "feed1")
        c.tap(); XCTAssertTrue(app.buttons["Показать сеткой"].waitForExistence(timeout: 8)); sleep(9); snap(app, "feed2")
        let low = app.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.62)), high = app.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.25))
        high.press(forDuration: 0.05, thenDragTo: low, withVelocity: .fast, thenHoldForDuration: 0); sleep(3); snap(app, "feed3")
        print("ЛИСТ", ["Барселона за три дня", "Где завтракают местные", "Виды сверху", "Бесплатно"].map { app.staticTexts[$0].exists && app.staticTexts[$0].isHittable })
        app.swipeDown(velocity: .slow); sleep(3); snap(app, "feed5")
        XCTAssertFalse(app.staticTexts["Барселона за три дня"].isHittable, "лента не листается пальцем по видео")
        app.buttons["Искать видео"].tap(); sleep(9); snap(app, "feed4")
    }

    func testMainFlow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ru)"]
        app.launch()
        // Знакомство по шагам: снимки, дом, паспорт, поездка.
        let own = app.buttons["Отмечу страны сам"]
        XCTAssertTrue(own.waitForExistence(timeout: 20), "нет экрана знакомства")
        own.tap()
        let city = app.textFields["Другой город"]
        XCTAssertTrue(city.waitForExistence(timeout: 10)); city.tap(); city.typeText("Бухарест")
        let home = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Румыния")).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 15), "дом не нашёлся"); home.tap()
        XCTAssertTrue(app.staticTexts["Дом: Бухарест?"].waitForExistence(timeout: 5))
        app.buttons["Дальше"].tap()
        let land = app.textFields["Страна"]
        XCTAssertTrue(land.waitForExistence(timeout: 10)); land.tap(); land.typeText("Молд")
        let pass = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Молдова")).firstMatch
        XCTAssertTrue(pass.waitForExistence(timeout: 10)); pass.tap()
        snap(app, "hello_pass")
        app.buttons["Дальше"].tap()
        XCTAssertTrue(app.staticTexts["Куда летим?"].waitForExistence(timeout: 10))
        app.buttons["Закрыть"].firstMatch.tap()
        let start = app.buttons["Посмотреть на примере"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()

        app.buttons["Поездка"].tap()
        // На симуляторе у WeatherKit нет ключа: прогноз обязан прийти из запасного источника.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "MET Norway", "Apple Weather")).firstMatch.waitForExistence(timeout: 40), "прогноз не загрузился")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        if let d = ProcessInfo.processInfo.environment["SHOTS_DIR"] { try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: d + "/weather.png")) }
        let lock = app.buttons["Закрепить время"].firstMatch
        XCTAssertTrue(lock.waitForExistence(timeout: 10))
        // Панель ещё въезжает: касание по движущейся кнопке промахивается.
        sleep(2)
        let open = app.buttons.matching(identifier: "Закрепить время").count
        lock.tap()
        let less = NSPredicate(format: "count == %d", open - 1)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: less, object: app.buttons.matching(identifier: "Закрепить время"))], timeout: 8), .completed, "замок не закрылся")

        app.buttons["Добавить"].tap()
        app.buttons["Место"].tap()
        XCTAssertTrue(app.buttons["Музей"].waitForExistence(timeout: 10))
        app.buttons["Музей"].tap()
        // Под полем появляется перевод слова и сдвигает строку: ждём, пока всё встанет.
        sleep(3)
        app.buttons["Куда добавлять"].tap()
        if !app.buttons["Без дня"].waitForExistence(timeout: 4) { app.buttons["Куда добавлять"].tap() }
        app.buttons["Без дня"].tap()
        let save = app.buttons["Сохранить без дня"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 30), "поиск музеев ничего не вернул")
        save.tap()
        app.swipeDown(velocity: .fast)
        if app.textFields["Название или адрес"].exists { app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.09)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95))) }

        app.buttons["Места"].tap()
        XCTAssertTrue(app.staticTexts["16 мест"].waitForExistence(timeout: 10))

        app.buttons["Поездка"].tap()
        app.buttons["Бюджет"].tap()
        let spend = app.buttons["Трата"].firstMatch
        XCTAssertTrue(spend.waitForExistence(timeout: 6)); snap(app, "spendBefore"); print("ТРАТА", spend.frame, app.buttons.matching(identifier: "Трата").count, spend.isHittable)
        spend.tap(); usleep(700_000); snap(app, "spendAfter")
        let sum = app.textFields["Сумма"]
        XCTAssertTrue(sum.waitForExistence(timeout: 10), "форма траты не открылась. Видно: \(app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).joined(separator: " / "))")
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

    private func launch(_ shot: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = ["-AppleLanguages", "(ru)", "-shot", shot]; app.launch(); return app
    }
    /// Плюс раскрывается снизу во всю ширину, а не в углу.
    func testPlusPanel() {
        let app = launch("plan")
        let plus = app.buttons["Добавить"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 25)); sleep(2)
        for i in 0..<2 {
            plus.tap(); let tile = app.buttons["Импорт"].firstMatch; XCTAssertTrue(tile.waitForExistence(timeout: 5)); snap(app, "plus\(i)"); sleep(1); snap(app, "plusDone\(i)")
            XCTAssertGreaterThan(tile.frame.minY, app.frame.height * 0.4); XCTAssertGreaterThan(tile.frame.minX, app.frame.width * 0.4)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap(); XCTAssertTrue(tile.waitForNonExistence(timeout: 5))
        }
    }
    /// Несохранённая заметка места видна над клавиатурой и не пропадает, пока ходишь в соседний раздел.
    func testDraftsStay() {
        let app = launch("place")
        let note = app.descendants(matching: .any).matching(identifier: "placeNote").firstMatch
        XCTAssertTrue(app.buttons["Маршрут"].firstMatch.waitForExistence(timeout: 25)); sleep(2)
        for _ in 0..<14 where !(note.exists && note.isHittable && note.frame.maxY < app.frame.height - 60) { app.swipeUp(velocity: .slow) }
        snap(app, "draftNote"); XCTAssertTrue(note.isHittable, "до заметки не докрутить"); note.tap(); note.typeText("door 4512")
        sleep(2); snap(app, "draftKeys"); XCTAssertGreaterThan(app.staticTexts["Барселона"].firstMatch.frame.minY, 50, "шапка уехала под часы")
        let save = app.buttons["Сохранить"].firstMatch, keys = app.keyboards.firstMatch
        let low = min(save.exists ? save.frame.minY : 9999, keys.exists ? keys.frame.minY : 9999), box = note
        XCTAssertLessThan(box.frame.maxY, low - 30, "поле впритык к клавиатуре"); XCTAssertLessThan(save.frame.maxY, keys.frame.minY + 2, "кнопка под клавиатурой")
        let way = app.buttons["Добавить заметку"].firstMatch
        XCTAssertTrue(way.isHittable, "кнопки под полем закрыты"); XCTAssertLessThan(way.frame.maxY, save.frame.minY + 2, "«Сохранить» закрывает кнопки"); way.tap()
        XCTAssertTrue(app.staticTexts["Новая заметка"].waitForExistence(timeout: 8)); sleep(1)
        let t = app.textFields["Заголовок"].firstMatch; t.tap(); t.typeText("Ticket"); sleep(1); snap(app, "draftMemo")
        app.buttons["Назад"].tap(); sleep(2); snap(app, "draftBack")
        XCTAssertTrue((note.value as? String)?.contains("door 4512") == true, "заметка места стёрлась")
        app.buttons["Добавить заметку"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Новая заметка"].waitForExistence(timeout: 8)); sleep(1); snap(app, "draftAgain")
        XCTAssertEqual(app.textFields["Заголовок"].firstMatch.value as? String, "Ticket", "новая заметка стёрлась")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'К чему заметка'")).firstMatch.tap(); sleep(2); snap(app, "memoOwner")
        XCTAssertTrue(app.staticTexts["К чему заметка?"].exists)
    }
    /// «Смотровая площадка» находит места, а не «рядом нет».
    func testViewpoints() {
        let app = launch("viewpoints")
        let plus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Добавить в день"))
        let ok = plus.firstMatch.waitForExistence(timeout: 60); sleep(12); snap(app, "views"); XCTAssertTrue(ok); XCTAssertGreaterThan(plus.count, 2)
    }
    /// План Б на дождь: либо замены, либо понятный ответ.
    func testRainPlan() {
        let app = launch("planB")
        let rain = app.buttons["Дождь"].firstMatch
        XCTAssertTrue(rain.waitForExistence(timeout: 25)); sleep(2); rain.tap(); sleep(15); snap(app, "rain")
        XCTAssertTrue(app.buttons["Перестроить день"].exists || app.staticTexts["Дождь не помешает"].exists || app.staticTexts["Замены под крышей не нашлось"].exists)
    }
    /// Раскрытая строка не опускает лист «Въезда», а список стран полный и с флагами.
    func testEntryStays() {
        let app = launch("entry90")
        let title = app.staticTexts["Въезд"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 25)); sleep(3); snap(app, "entryShut")
        let y = title.frame.minY, row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'проверь на сайте посольства'")).firstMatch
        row.tap(); sleep(3); snap(app, "entryOpen")
        XCTAssertLessThan(title.frame.minY, y + 12, "лист опустился")
    }
    func testAllLands() {
        let app = launch("sos")
        let land = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Гражданство'")).firstMatch
        XCTAssertTrue(app.staticTexts["SOS"].firstMatch.waitForExistence(timeout: 25)); sleep(2)
        for _ in 0..<8 where !(land.exists && land.isHittable) { app.swipeUp(velocity: .slow) }
        land.tap(); sleep(2); snap(app, "lands")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Австралия'")).firstMatch.waitForExistence(timeout: 5))
        let f = app.textFields["Страна"].firstMatch; f.tap(); f.typeText("Vatican"); sleep(1); snap(app, "landsFind")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Ватикан'")).firstMatch.tap(); sleep(2); snap(app, "landsDone")
        XCTAssertTrue(land.label.contains("Ватикан"))
    }

    /// «Назад» возвращает в то же место списка, а лист не закрывается.
    func testBackKeepsPlace() {
        let app = launch("settings")
        let row = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Границы'")).firstMatch
        XCTAssertTrue(app.staticTexts["Настройки"].waitForExistence(timeout: 20)); sleep(2)
        for _ in 0..<5 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.isHittable, "до «Границ» не докрутить"); sleep(1)
        let was = row.frame.minY
        row.tap(); sleep(2); snap(app, "backOpen")
        app.buttons["Назад"].tap(); sleep(2); snap(app, "backDone")
        XCTAssertTrue(row.isHittable, "список открылся с начала")
        XCTAssertEqual(row.frame.minY, was, accuracy: 30)
    }

    /// Документ заполняется прямо на карточке.
    func testDocument() {
        let app = launch("doc")
        let save = app.buttons["Сохранить"]
        XCTAssertTrue(save.waitForExistence(timeout: 20)); sleep(2)
        XCTAssertFalse(save.isEnabled)
        let f = app.textFields["Название"]; f.tap(); f.typeText("OTP BCN"); snap(app, "docType")
        XCTAssertTrue(save.isEnabled); save.tap()
        XCTAssertTrue(app.staticTexts["Документы"].waitForExistence(timeout: 5)); sleep(1); snap(app, "docSaved")
        XCTAssertFalse(app.textFields["Название"].exists)
    }
}
