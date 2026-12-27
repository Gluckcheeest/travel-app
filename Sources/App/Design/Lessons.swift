import Foundation

extension Page {
    /// У знакомства и карты света свои кнопки.
    var closes: Bool { switch self { case .welcome: false; default: true } }
    /// Значок, цвет и объяснение каждого листа.
    var lesson: Lesson {
        func l(_ id: String, _ icon: String, _ hex: UInt32, _ line: String? = nil, _ s: [(String, String, String)] = []) -> Lesson {
            Lesson(id: id, icon: icon, hex: hex, line: line, steps: s.map { .init(icon: $0.0, title: $0.1, text: $0.2) })
        }
        switch self {
        case .add: return l("add", "magnifyingglass", 0x1669C0, L("Пиши на своём языке, найду на местном"), [("character.bubble.fill", L("Напиши как привык"), L("«Парк» или «смотровая» сами превратятся в слово на языке страны.")), ("calendar.badge.plus", L("Выбери день"), L("Место встанет в план с учётом дороги. Можно сохранить и без дня.")), ("bookmark.fill", L("Или отложи в коллекцию"), L("Она общая для всех поездок."))])
        case .trips: return l("trips", "suitcase.rolling.fill", 0x1669C0, L("Прошлые, текущая и будущие"), [("hand.tap.fill", L("Выбери поездку"), L("План, карта, дневник и бюджет переключатся на неё.")), ("ellipsis", L("Измени даты и обложку"), L("Кнопка с тремя точками на карточке.")), ("square.and.arrow.up.fill", L("Поделись с друзьями"), L("Они откроют тот же план в своём приложении."))])
        case .newTrip: return l("new", "airplane.departure", 0x0E8A66, L("Город, даты и первые места"))
        case .docs: return l("docs", "lock.doc.fill", 0xB02A4E)
        case .budget: return l("budget", "creditcard.fill", 0x16834F, L("Лимит, валюта и попутчики"))
        case .place: return l("place", "mappin", 0x1669C0)
        case .expense: return l("expense", "creditcard.fill", 0x16834F)
        case .entry: return l("entry", "book.fill", 0xD0326A)
        case .tool(let t): return t.lesson
        case .country: return l("country", "flag.fill", 0xC76A00)
        case .countries: return l("countries", "globe.europe.africa.fill", 0xC76A00)
        case .incoming: return l("incoming", "envelope.open.fill", 0x0F6170, L("Поездка от друга"))
        case .hotel: return l("hotel", "bed.double.fill", 0x5B35B8, L("Дорога каждого дня начнётся отсюда"))
        case .spot: return l("spot", "bookmark.fill", 0x6A45C8)
        case .list: return l("list", "list.star", 0x6A45C8)
        case .sorter: return l("sorter", "tray.full.fill", 0x6A45C8, L("Выбери список и нажимай на места"))
        case .find: return l("find", "bookmark.fill", 0x6A45C8, L("Для коллекции, по всему миру"))
        case .guides: return l("guides", "signpost.right.fill", 0xE8501F, L("Главное в городе, уже по дням"), [("building.2.fill", L("Выбери город"), L("Внутри места, время и дорога между ними.")), ("calendar", L("Поставь первый день"), L("Маршрут станет твоей поездкой.")), ("hand.draw.fill", L("Меняй как хочешь"), L("Убирай, двигай и добавляй места, как в любом плане."))])
        case .guide: return l("guide1", "signpost.right.fill", 0xE8501F)
        case .passport: return l("passport", "book.closed.fill", 0x14614A)
        case .stats: return l("stats", "chart.bar.fill", 0x1669C0, L("Всё, что ты проехал"))
        case .heritage: return l("heritage", "building.columns.fill", 0x8A4B10)
        case .visit: return l("visit", "flag.fill", 0xC76A00)
        case .regions: return l("regions", "map.fill", 0xC76A00)
        case .settings: return l("settings", "gearshape.fill", 0x4F6BD8)
        case .home: return l("home", "house.fill", 0x16834F)
        case .backup: return l("backup", "externaldrive.fill.badge.icloud", 0x0F6170, L("Всё в одном файле, на случай нового телефона"), [("doc.zipper", L("Создай копию"), L("Поездки, дневник, траты, коллекция и фото станут одним файлом.")), ("icloud.fill", L("Положи в iCloud Drive"), L("Выбери папку, и копия будет обновляться раз в неделю, когда ты открываешь приложение.")), ("arrow.counterclockwise", L("Верни на новом телефоне"), L("Открой файл копии, и всё появится на месте."))])
        case .build: return l("build", "wand.and.stars", 0x6A45C8, L("Места сами разойдутся по дням"))
        case .arrange: return l("arrange", "line.3.horizontal", 0x6A45C8)
        case .timeline: return l("timeline", "clock.arrow.circlepath", 0x6A45C8, L("Все поездки по годам"))
        case .atlas: return l("atlas", "map.fill", 0x0F6170, L("Картинка для друзей"))
        case .photos: return l("photos", "photo.on.rectangle.angled", 0x9A2C8F, L("Прошлые поездки по твоим снимкам"), [("photo.stack.fill", L("Дай доступ к фото"), L("Снимки остаются на телефоне, никуда не отправляются.")), ("map.fill", L("Карта соберётся сама"), L("Страны, города и поездки найдутся по геометкам.")), ("magnifyingglass", L("Ищи словами"), L("«Закат на море» или «Испания 2025»."))])
        case .photoCountry, .outing: return l("photos1", "photo.fill", 0x9A2C8F)
        case .memories: return l("memories", "sparkles.rectangle.stack.fill", 0xB02A66, L("Этот же день, но в прошлые годы"))
        case .albums: return l("albums", "rectangle.stack.fill", 0x9A2C8F)
        case .strange: return l("strange", "calendar.badge.exclamationmark", 0xB4470B)
        case .screens: return l("screens", "ticket.fill", 0x9A2C8F, L("Нахожу билеты и брони среди снимков"))
        case .milestones: return l("milestones", "flag.checkered", 0xC76A00, L("Большие рубежи твоих путешествий"))
        case .milestone: return l("milestone", "flag.checkered", 0xC76A00)
        case .goals: return l("goals", "target", 0xD0326A, L("Прогресс считается сам"), [("plus.circle.fill", L("Выбери цель"), L("Страны, города, поездки или дни в пути за год.")), ("chart.pie.fill", L("Просто путешествуй"), L("Кольцо заполнится само по поездкам, визитам и снимкам.")), ("minus.forwardslash.plus", L("Меняй число"), L("Кнопками минус и плюс, в любой момент."))])
        case .temper: return l("temper", "figure.walk", 0x8B2C6B, L("По твоим поездкам и снимкам, без теста"))
        case .calendar: return l("calendar", "calendar", 0xB4470B, L("Дни, когда ты был не дома"))
        case .lit: return l("lit", "flashlight.on.fill", 0xC76A00)
        case .compare: return l("compare", "qrcode", 0x16834F, L("Где были оба и куда хотите вместе"), [("qrcode", L("Покажи свой код"), L("В нём имя и список стран, больше ничего.")), ("camera.viewfinder", L("Сними код друга"), L("Камерой прямо отсюда.")), ("heart.fill", L("Найдите общее"), L("Карта покажет, где были оба и о чём мечтаете вместе."))])
        case .source: return l("source", "link", 0x6A45C8)
        case .ready: return l("ready", "checklist", 0x16834F)
        case .why: return l("why", "questionmark.bubble.fill", 0x1669C0)
        case .send: return l("send", "qrcode", 0x16834F)
        case .parcel: return l("parcel", "person.2.fill", 0x16834F)
        case .when: return l("when", "calendar", 0x1669C0, L("Названия, даты и обложка"))
        case .widgets: return l("widgets", "rectangle.3.group.fill", 0x1669C0, L("День поездки без открытия приложения"))
        case .kits: return l("kits", "wrench.and.screwdriver.fill", 0x0F6170, L("Мелочи, которые выручают в дороге"))
        case .kit(let k): return l("kit-" + k.rawValue, k.icon, k.hex, k.sub)
        case .chip: return l("chip", "wave.3.right", 0x14614A, L("Имя, фото и срок прямо из паспорта"))
        case .stamps: return l("stamps", "seal.fill", 0x6A45C8, L("Страны из старых штампов"), [("camera.fill", L("Сними страницу"), L("Можно несколько подряд или взять фото из галереи.")), ("text.viewfinder", L("Проверь найденное"), L("Телефон предложит страну и дату, ты подтвердишь.")), ("lock.fill", L("Снимки не сохраняются"), L("Остаётся только запись о поездке."))])
        case .agenda: return l("agenda", "calendar.badge.plus", 0xE8501F, L("Ужины, концерты и встречи в план"), [("calendar", L("Открой события"), L("Покажу те, у которых есть адрес.")), ("checkmark.circle.fill", L("Выбери нужные"), L("Они станут местами поездки.")), ("clock.fill", L("Время уже стоит"), L("Если дата подходит, место встанет в план дня."))])
        case .welcome: return l("welcome", "globe.europe.africa.fill", 0x1669C0)
        }
    }
}

extension Tool {
    var lesson: Lesson {
        func l(_ line: String?, _ s: [(String, String, String)] = []) -> Lesson { Lesson(id: rawValue, icon: icon == "sos" ? "phone.fill" : icon, hex: color, line: line, steps: s.map { .init(icon: $0.0, title: $0.1, text: $0.2) }) }
        switch self {
        case .guide: return l(nil)
        case .sos: return l(L("Номера, фразы и посольство"))
        case .entry: return l(L("Сколько дней можно и что проверить"))
        case .pack: return l(L("Вещи под погоду, дни и планы"), [("cloud.sun.fill", L("Список уже собран"), L("По погоде, числу дней и местам из плана.")), ("hand.tap.fill", L("Нажимай, что положил"), L("Вещь улетит в чемодан.")), ("arrow.uturn.backward", L("Перед обратной дорогой"), L("Тот же список поможет ничего не забыть в отеле."))])
        case .menu: return l(L("Перевод камерой и фразы для кафе"))
        case .planB: return l(L("Дождь, замены и отменённый рейс"), [("cloud.rain.fill", L("Начался дождь"), L("Места под открытым небом сменятся на крытые, всё сразу.")), ("arrow.triangle.2.circlepath", L("Не хочется в одно место"), L("Нажми на него и выбери замену рядом.")), ("arrow.uturn.backward", L("Передумал?"), L("Прежний план вернётся одной кнопкой."))])
        case .polls: return l(L("Решите вместе, куда идти"), [("questionmark.bubble.fill", L("Задай вопрос"), L("И добавь варианты из мест поездки или свои.")), ("person.2.fill", L("Собери голоса"), L("Передай телефон по кругу или отправь друзьям файл поездки.")), ("calendar.badge.plus", L("Победителя в план"), L("Место встанет в день одной кнопкой."))])
        case .blog: return l(L("Свет, точки и кадры для съёмки"), [("sun.horizon.fill", L("Лови лучший свет"), L("Время золотого часа посчитано для города поездки.")), ("checklist", L("Снимай по списку"), L("Идеи кадров составлены по твоему плану.")), ("film.fill", L("Собери после поездки"), L("Готовый текст и ролик из дневника и фото."))])
        case .pet: return l(L("Документы, вещи и прогулки"))
        case .importer: return l(L("Ролик, статья, список или снимок"), [("doc.on.clipboard.fill", L("Скопируй откуда угодно"), L("TikTok, YouTube, статью, список Google или текст из заметок.")), ("sparkle.magnifyingglass", L("Нажми «Вставить»"), L("Найду каждое место на карте вместе с фото.")), ("checkmark.circle.fill", L("Оставь нужные"), L("Они лягут в поездку, в коллекцию или сразу станут маршрутом по дням."))])
        case .share: return l(L("Один план на всю компанию"), [("square.and.arrow.up.fill", L("Отправь файл"), L("В любой мессенджер.")), ("hand.tap.fill", L("Друг откроет его"), L("У кого есть Daleko, увидит весь план.")), ("arrow.triangle.merge", L("Верните обратно"), L("Места, траты и голоса друзей добавятся к твоим."))])
        case .photos: return Page.photos.lesson
        }
    }
}
