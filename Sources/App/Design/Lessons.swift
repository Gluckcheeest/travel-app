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
        case .docs: return l("docs", "lock.doc.fill", 0xB02A4E, nil, [("plus", L("Добавь паспорт и брони"), L("Сфотографируй, выбери файл или найди билет среди скриншотов.")), ("faceid", L("Всё под замком"), L("Открывается по Face ID, файлы зашифрованы и лежат только здесь.")), ("bell.badge.fill", L("Следи за сроком"), L("Скажу, если документ кончается раньше поездки."))])
        case .budget: return l("budget", "creditcard.fill", 0x16834F, L("Лимит, валюта и попутчики"), [("creditcard.fill", L("Задай лимит"), L("На «Сейчас» и в «Деньгах» видно, сколько осталось.")), ("person.2.fill", L("Впиши попутчиков"), L("Траты делятся, и видно, кто кому должен."))])
        case .place: return l("place", "mappin", 0x1669C0)
        case .expense: return l("expense", "creditcard.fill", 0x16834F, nil, [("doc.text.viewfinder", L("Сними чек"), L("Камера сама прочитает сумму.")), ("eurosign.arrow.circlepath", L("Любая валюта"), L("Пересчитаю в валюту поездки по курсу.")), ("person.2.fill", L("Раздели на всех"), L("Отметь, кто платил и за кого."))])
        case .entry: return l("entry", "book.fill", 0xD0326A, nil, [("photo.fill", L("Добавь снимки"), L("Они станут страницей дневника за этот день.")), ("mic.fill", L("Скажи вслух"), L("Голос превратится в текст."))])
        case .tool(let t): return t.lesson
        case .country: return l("country", "flag.fill", 0xC76A00, nil, [("flag.fill", L("Отметь страну"), L("Был, планирую или мечтаю: цвет на глобусе поменяется.")), ("map.fill", L("Открой регионы"), L("Закрась только те, где был."))])
        case .countries: return l("countries", "globe.europe.africa.fill", 0xC76A00, nil, [("hand.tap.fill", L("Нажми на страну"), L("Одно касание отмечает, что ты там был.")), ("magnifyingglass", L("Найди поиском"), L("Пиши название на своём языке."))])
        case .incoming: return l("incoming", "envelope.open.fill", 0x0F6170, L("Поездка от друга"))
        case .hotel: return l("hotel", "bed.double.fill", 0x5B35B8, L("Дорога каждого дня начнётся отсюда"), [("bed.double.fill", L("Выбери отель"), L("Найди по названию или адресу.")), ("calendar", L("Поставь ночи"), L("Дорога этих дней начнётся и закончится здесь."))])
        case .spot: return l("spot", "bookmark.fill", 0x6A45C8)
        case .list: return l("list", "list.star", 0x6A45C8)
        case .sorter: return l("sorter", "tray.full.fill", 0x6A45C8, L("Выбери список и нажимай на места"), [("list.star", L("Выбери список"), L("Он подсветится сверху.")), ("hand.tap.fill", L("Нажимай на места"), L("Каждое сразу улетает в этот список."))])
        case .find: return l("find", "bookmark.fill", 0x6A45C8, L("Для коллекции, по всему миру"), [("magnifyingglass", L("Ищи где угодно"), L("Место попадёт в коллекцию, а не в поездку.")), ("bookmark.fill", L("Сохрани на потом"), L("Из коллекции оно переедет в план, когда будет поездка."))])
        case .guides: return l("guides", "signpost.right.fill", 0xE8501F, L("Главное в городе, уже по дням"), [("building.2.fill", L("Выбери город"), L("Внутри места, время и дорога между ними.")), ("calendar", L("Поставь первый день"), L("Маршрут станет твоей поездкой.")), ("hand.draw.fill", L("Меняй как хочешь"), L("Убирай, двигай и добавляй места, как в любом плане."))])
        case .guide: return l("guide1", "signpost.right.fill", 0xE8501F)
        case .passport: return l("passport", "book.closed.fill", 0x14614A, nil, [("book.closed.fill", L("Твой паспорт"), L("Имя, фото и штампы стран, где ты был.")), ("square.and.arrow.up", L("Поделись"), L("Страница сохраняется картинкой."))])
        case .stats: return l("stats", "chart.bar.fill", 0x1669C0, L("Всё, что ты проехал"))
        case .heritage: return l("heritage", "building.columns.fill", 0x8A4B10, nil, [("checkmark.circle.fill", L("Отметь, где был"), L("Счёт вверху вырастет.")), ("map.fill", L("Листай карту"), L("Точки появляются для видимой части.")), ("location.north.fill", L("Построй путь"), L("Открой место: там маршрут от тебя."))])
        case .visit: return l("visit", "flag.fill", 0xC76A00)
        case .regions: return l("regions", "map.fill", 0xC76A00, nil, [("hand.tap.fill", L("Закрась регионы"), L("Нажимай на те, где был.")), ("percent", L("Смотри долю"), L("Видно, сколько страны уже открыто."))])
        case .settings: return l("settings", "gearshape.fill", 0x4F6BD8)
        case .home: return l("home", "house.fill", 0x16834F)
        case .backup: return l("backup", "externaldrive.fill.badge.icloud", 0x0F6170, L("Всё в одном файле, на случай нового телефона"), [("doc.zipper", L("Создай копию"), L("Поездки, дневник, траты, коллекция и фото станут одним файлом.")), ("icloud.fill", L("Положи в iCloud Drive"), L("Выбери папку, и копия будет обновляться раз в неделю, когда ты открываешь приложение.")), ("arrow.counterclockwise", L("Верни на новом телефоне"), L("Открой файл копии, и всё появится на месте."))])
        case .build: return l("build", "wand.and.stars", 0x6A45C8, L("Места сами разойдутся по дням"), [("wand.and.stars", L("Места уже по дням"), L("Близкие попадают в один день, чтобы меньше ехать.")), ("calendar", L("Поменяй число дней"), L("План пересоберётся сам."))])
        case .arrange: return l("arrange", "line.3.horizontal", 0x6A45C8)
        case .timeline: return l("timeline", "clock.arrow.circlepath", 0x6A45C8, L("Все поездки по годам"))
        case .atlas: return l("atlas", "map.fill", 0x0F6170, L("Картинка для друзей"), [("paintpalette.fill", L("Выбери вид"), L("Карта, страны и годы на одной картинке.")), ("square.and.arrow.up", L("Отправь друзьям"), L("Или поставь на обои."))])
        case .photos: return l("photos", "photo.on.rectangle.angled", 0x9A2C8F, L("Прошлые поездки по твоим снимкам"), [("photo.stack.fill", L("Дай доступ к фото"), L("Снимки остаются на телефоне, никуда не отправляются.")), ("map.fill", L("Карта соберётся сама"), L("Страны, города и поездки найдутся по геометкам.")), ("magnifyingglass", L("Ищи словами"), L("«Закат на море» или «Испания 2025»."))])
        case .photoCountry, .outing: return l("photos1", "photo.fill", 0x9A2C8F)
        case .memories: return l("memories", "sparkles.rectangle.stack.fill", 0xB02A66, L("Этот же день, но в прошлые годы"))
        case .albums: return l("albums", "rectangle.stack.fill", 0x9A2C8F)
        case .strange: return l("strange", "calendar.badge.exclamationmark", 0xB4470B)
        case .screens: return l("screens", "ticket.fill", 0x9A2C8F, L("Нахожу билеты и брони среди снимков"), [("checklist", L("Выбери, что искать"), L("Посадочные, отели, поезда или билеты на вход.")), ("text.viewfinder", L("Нажми «Найти билеты»"), L("Телефон прочитает последние скриншоты сам, без интернета.")), ("lock.doc.fill", L("Сохрани нужное"), L("Номер и дата уже вписаны, останется проверить."))])
        case .milestones: return l("milestones", "flag.checkered", 0xC76A00, L("Большие рубежи твоих путешествий"), [("flag.checkered", L("Рубежи считаются сами"), L("По странам, поездкам и снимкам.")), ("hand.tap.fill", L("Открой рубеж"), L("Видно, чего не хватает до следующего."))])
        case .milestone: return l("milestone", "flag.checkered", 0xC76A00)
        case .goals: return l("goals", "target", 0xD0326A, L("Прогресс считается сам"), [("plus.circle.fill", L("Выбери цель"), L("Страны, города, поездки или дни в пути за год.")), ("chart.pie.fill", L("Просто путешествуй"), L("Кольцо заполнится само по поездкам, визитам и снимкам.")), ("minus.forwardslash.plus", L("Меняй число"), L("Кнопками минус и плюс, в любой момент."))])
        case .temper: return l("temper", "figure.walk", 0x8B2C6B, L("По твоим поездкам и снимкам, без теста"))
        case .calendar: return l("calendar", "calendar", 0xB4470B, L("Дни, когда ты был не дома"), [("calendar", L("Цветные дни"), L("Это дни не дома: из поездок, визитов и снимков.")), ("hand.tap.fill", L("Нажми на день"), L("Узнаешь, где ты был."))])
        case .lit: return l("lit", "flashlight.on.fill", 0xC76A00)
        case .compare: return l("compare", "qrcode", 0x16834F, L("Где были оба и куда хотите вместе"), [("qrcode", L("Покажи свой код"), L("В нём имя и список стран, больше ничего.")), ("camera.viewfinder", L("Сними код друга"), L("Камерой прямо отсюда.")), ("heart.fill", L("Найдите общее"), L("Карта покажет, где были оба и о чём мечтаете вместе."))])
        case .source: return l("source", "link", 0x6A45C8)
        case .ready: return l("ready", "checklist", 0x16834F, nil, [("checklist", L("Пройди сверху вниз"), L("Сначала то, без чего не полететь.")), ("hand.tap.fill", L("Нажми на строку"), L("Откроется нужный экран."))])
        case .why: return l("why", "questionmark.bubble.fill", 0x1669C0)
        case .send: return l("send", "qrcode", 0x16834F, nil, [("qrcode", L("Покажи код"), L("Друг наведёт камеру и увидит места.")), ("square.and.arrow.up", L("Или отправь файлом"), L("Подойдёт любой мессенджер."))])
        case .parcel: return l("parcel", "person.2.fill", 0x16834F)
        case .when: return l("when", "calendar", 0x1669C0, L("Названия, даты и обложка"))
        case .widgets: return l("widgets", "rectangle.3.group.fill", 0x1669C0, L("День поездки без открытия приложения"))
        case .kits: return l("kits", "wrench.and.screwdriver.fill", 0x0F6170, L("Мелочи, которые выручают в дороге"), [("square.grid.2x2.fill", L("Ответ уже на плитке"), L("Время, закат и курс для города поездки.")), ("hand.tap.fill", L("Нажми, чтобы подробнее"), L("Города и даты можно менять.")), ("wave.3.right", L("Ниже паспорт и планы"), L("Чип, штампы, календарь и билеты."))])
        case .kit(let k): return l("kit-" + k.rawValue, k.icon, k.hex, k.sub, k.steps)
        case .chip: return l("chip", "wave.3.right", 0x14614A, L("Имя, фото и срок прямо из паспорта"), [("camera.viewfinder", L("Сними низ страницы с фото"), L("Две строки с буквами и цифрами это ключ к чипу.")), ("iphone.radiowaves.left.and.right", L("Приложи телефон"), L("Верхним краем к обложке, пока не прочитает.")), ("lock.fill", L("Данные остаются здесь"), L("Ничего не уходит в интернет."))])
        case .stamps: return l("stamps", "seal.fill", 0x6A45C8, L("Страны из старых штампов"), [("camera.fill", L("Сними страницу"), L("Можно несколько подряд или взять фото из галереи.")), ("text.viewfinder", L("Проверь найденное"), L("Телефон предложит страну и дату, ты подтвердишь.")), ("lock.fill", L("Снимки не сохраняются"), L("Остаётся только запись о поездке."))])
        case .agenda: return l("agenda", "calendar.badge.plus", 0xE8501F, L("Ужины, концерты и встречи в план"), [("calendar", L("Открой события"), L("Покажу те, у которых есть адрес.")), ("checkmark.circle.fill", L("Выбери нужные"), L("Они станут местами поездки.")), ("clock.fill", L("Время уже стоит"), L("Если дата подходит, место встанет в план дня."))])
        case .cities: return l("cities", "point.topleft.down.to.point.bottomright.curvepath", 0x1669C0, nil, [("plus", L("Добавь города"), L("У каждого свои дни, погода, поиск мест и жильё.")), ("line.3.horizontal", L("Потяни за полоски"), L("Город встанет на новое место вместе со своим планом, а даты сдвинутся сами.")), ("tram.fill", L("Выбери дорогу"), L("Нажми на поезд между городами: там самолёт, автобус, машина и маршрут."))])
        case .memo: return l("memo", "note.text", 0xC76A00, nil, [("paperclip", L("Прикрепи что угодно"), L("Фото, видео, PDF и ссылки лежат в одной заметке.")), ("calendar", L("Выбери, к чему она"), L("К дню, месту или всей поездке.")), ("iphone", L("Всё открывается без сети"), L("Файлы копируются в приложение и попадают в резервную копию."))])
        case .limits: return l("limits", "hourglass", 0xB4470B, nil, [("plus", L("Добавь страну"), L("Впиши, сколько дней разрешено: число есть в визе или на сайте посольства.")), ("calendar", L("Дни считаются сами"), L("Из поездок, визитов и снимков. День въезда и день выезда входят оба.")), ("bell.badge.fill", L("Предупрежу заранее"), L("За две недели и за три дня до последнего дня."))])
        case .borders: return l("borders", "flag.fill", 0x16834F, nil, [("location.fill", L("Телефон замечает страну"), L("Когда открываешь приложение, а с разрешением «Всегда» и в кармане.")), ("seal.fill", L("Поставь штамп"), L("Визит запишется сам, даты продлятся до отъезда.")), ("lock.fill", L("Всё остаётся здесь"), L("Хранятся только страна и день, без адресов."))])
        case .export: return l("export", "tablecells", 0x0F6170, nil, [("calendar", L("Выбери годы и страны"), L("В анкетах обычно спрашивают поездки за пять или десять лет.")), ("pencil", L("Проверь даты"), L("Снимки знают дни, но не часы на границе.")), ("square.and.arrow.up", L("Отправь файл"), L("PDF для анкеты или таблица для Excel и Numbers."))])
        case .film: return l("film", "film.stack", 0xC02860, nil, [("play.fill", L("Смотри сразу"), L("Черновик играет ещё до сохранения.")), ("slider.horizontal.3", L("Поменяй формат"), L("Для историй, ленты или телевизора.")), ("square.and.arrow.up", L("Сохрани видео"), L("Музыку добавишь там, куда выложишь."))])
        case .card: return l("card", "envelope.fill", 0xB02A4E, nil, [("photo.on.rectangle", L("Выбери снимки"), L("Из поездки или из всей галереи.")), ("square.grid.2x2.fill", L("Выбери вид"), L("Открытка, коллаж, плёнка или талон.")), ("pencil.line", L("Подпиши"), L("Пара слов, город и дата."))])
        case .year: return l("year", "sparkles", 0xA35C00, nil, [("hand.draw.fill", L("Листай"), L("Страны, дни, самое далёкое и новое.")), ("square.and.arrow.up", L("Поделись карточкой"), L("Каждая сохраняется отдельной картинкой."))])
        case .welcome: return l("welcome", "globe.europe.africa.fill", 0x1669C0)
        }
    }
}

extension Tool {
    var lesson: Lesson {
        func l(_ line: String?, _ s: [(String, String, String)] = []) -> Lesson { Lesson(id: rawValue, icon: icon == "sos" ? "phone.fill" : icon, hex: color, line: line, steps: s.map { .init(icon: $0.0, title: $0.1, text: $0.2) }) }
        switch self {
        case .guide: return l(nil, [("sparkles", L("Спроси про поездку"), L("Что дальше, где поесть, успею ли до закрытия.")), ("hand.tap.fill", L("Нажми на ответ"), L("Место, маршрут или план откроются сразу."))])
        case .sos: return l(L("Номера, фразы и посольство"), [("phone.fill", L("Нажми на номер"), L("Телефон сразу позвонит в службы этой страны.")), ("doc.on.doc", L("Покажи адрес таксисту"), L("Скопируй, озвучь или открой крупно.")), ("building.columns.fill", L("Найди посольство"), L("Покажу ближайшее для твоего гражданства."))])
        case .entry: return l(L("Сколько дней можно и что проверить"), [("person.text.rectangle.fill", L("Укажи гражданство"), L("Правила зависят от него.")), ("calendar", L("Проверь дни"), L("Посчитаю 90 из 180 по твоим поездкам.")), ("checkmark.seal.fill", L("Сверься с источником"), L("У каждого правила ссылка и дата проверки."))])
        case .pack: return l(L("Вещи под погоду, дни и планы"), [("cloud.sun.fill", L("Список уже собран"), L("По погоде, числу дней и местам из плана.")), ("hand.tap.fill", L("Нажимай, что положил"), L("Вещь улетит в чемодан.")), ("arrow.uturn.backward", L("Перед обратной дорогой"), L("Тот же список поможет ничего не забыть в отеле."))])
        case .menu: return l(L("Готовые фразы, свои и перевод меню"), [("speaker.wave.2.fill", L("Нажми на фразу"), L("Телефон скажет её на местном языке.")), ("plus", L("Добавь свою"), L("Напиши по-русски, перевод появится сам. Можно завести и свой раздел.")), ("camera.viewfinder", L("Наведи на меню"), L("Камера прочитает и переведёт, отметит орехи и рыбу."))])
        case .planB: return l(L("Дождь, замены и отменённый рейс"), [("cloud.rain.fill", L("Начался дождь"), L("Места под открытым небом сменятся на крытые, всё сразу.")), ("arrow.triangle.2.circlepath", L("Не хочется в одно место"), L("Нажми на него и выбери замену рядом.")), ("arrow.uturn.backward", L("Передумал?"), L("Прежний план вернётся одной кнопкой."))])
        case .polls: return l(L("Решите вместе, куда идти"), [("questionmark.bubble.fill", L("Задай вопрос"), L("И добавь варианты из мест поездки или свои.")), ("person.2.fill", L("Собери голоса"), L("Передай телефон по кругу или отправь друзьям файл поездки.")), ("calendar.badge.plus", L("Победителя в план"), L("Место встанет в день одной кнопкой."))])
        case .blog: return l(L("Свет, точки и кадры для съёмки"), [("sun.horizon.fill", L("Лови лучший свет"), L("Время золотого часа посчитано для города поездки.")), ("checklist", L("Снимай по списку"), L("Идеи кадров составлены по твоему плану.")), ("film.fill", L("Собери после поездки"), L("Готовый текст и ролик из дневника и фото."))])
        case .pet: return l(L("Документы, вещи и прогулки"), [("pawprint.fill", L("Включи «Беру питомца»"), L("Его вещи появятся в чемодане.")), ("checklist", L("Отмечай готовое"), L("Справки и прививки проверь у ветеринара до поездки."))])
        case .importer: return l(L("Ролик, статья, список или снимок"), [("doc.on.clipboard.fill", L("Скопируй откуда угодно"), L("TikTok, YouTube, статью, список Google или текст из заметок.")), ("sparkle.magnifyingglass", L("Нажми «Вставить»"), L("Найду каждое место на карте вместе с фото.")), ("checkmark.circle.fill", L("Оставь нужные"), L("Они лягут в поездку, в коллекцию или сразу станут маршрутом по дням."))])
        case .share: return l(L("Один план на всю компанию"), [("square.and.arrow.up.fill", L("Отправь файл"), L("В любой мессенджер.")), ("hand.tap.fill", L("Друг откроет его"), L("У кого есть Daleko, увидит весь план.")), ("arrow.triangle.merge", L("Верните обратно"), L("Места, траты и голоса друзей добавятся к твоим."))])
        case .photos: return Page.photos.lesson
        }
    }
}

extension Kit {
    var steps: [(String, String, String)] {
        switch self {
        case .flight: [("airplane.departure", L("Выбери города"), L("Нажми на любой конец билета.")), ("clock.fill", L("Подвинь вылет"), L("Прилёт посчитается по местному времени.")), ("plus", L("Добавь пересадку"), L("Путь на карте и время изменятся."))]
        case .radius: [("mappin", L("Выбери центр"), L("Город или кнопка «где я» на карте.")), ("slider.horizontal.3", L("Подвинь ползунок"), L("Круг покажет, какие города внутри."))]
        case .clocks: [("plus", L("Добавь города"), L("Свой, близких и тот, куда едешь.")), ("slider.horizontal.3", L("Сдвинь время"), L("Видно, который час будет у всех.")), ("phone.fill", L("Смотри, когда звонить"), L("Подскажу часы, удобные обоим."))]
        case .sky: [("mappin", L("Выбери место и день"), L("Время солнца посчитается для них.")), ("sun.horizon.fill", L("Лови золотой час"), L("Мягкий свет после восхода и перед закатом.")), ("location.north.fill", L("Встань правильно"), L("Сторона заката подскажет, куда смотреть."))]
        case .compass: [("iphone", L("Держи телефон ровно"), L("Стрелка покажет север и направление к дому.")), ("infinity", L("Стрелка врёт?"), L("Покачай телефон восьмёркой, подальше от металла."))]
        case .money: [("eurosign.arrow.circlepath", L("Впиши сумму"), L("Остальные валюты пересчитаются сами.")), ("wifi.slash", L("Работает без сети"), L("Беру последний загруженный курс."))]
        case .tips: [("flag.fill", L("Выбери страну"), L("Покажу, сколько там принято оставлять.")), ("person.2.fill", L("Впиши счёт"), L("Посчитаю чаевые и долю каждого."))]
        }
    }
}
