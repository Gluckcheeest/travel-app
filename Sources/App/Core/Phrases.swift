import Foundation

extension Phrase {
    /// Вторая часть фраз: разговорник по разделам, работает без интернета.
    static let more: [String: [String]] = [
        "ru": ["Здравствуйте", "Спасибо", "Извините", "Я не понимаю", "Вы говорите по-английски?", "Где туалет?", "Столик на двоих, пожалуйста", "Сколько это стоит?", "Пакет, пожалуйста", "Где у вас вода?", "Есть другой размер?", "Чек, пожалуйста", "Где стойка регистрации?", "Как пройти к выходу на посадку?", "Я опаздываю на рейс", "Мой багаж не пришёл", "У меня бронь", "Во сколько завтрак?", "Какой пароль от Wi-Fi?", "Можно оставить багаж?", "Можно выехать позже?", "Остановите здесь, пожалуйста", "Сколько стоит до центра?", "Один билет, пожалуйста", "Где ближайшая станция?", "Мне плохо", "Болит здесь", "У меня аллергия", "Где ближайшая аптека?", "Вызовите скорую, пожалуйста", "Вызовите полицию", "Меня обокрали", "У меня пропал паспорт"],
        "en": ["Hello", "Thank you", "Excuse me", "I don't understand", "Do you speak English?", "Where is the toilet?", "A table for two, please", "How much is this?", "A bag, please", "Where can I find water?", "Do you have another size?", "The receipt, please", "Where is the check-in desk?", "How do I get to the gate?", "I'm late for my flight", "My luggage hasn't arrived", "I have a reservation", "What time is breakfast?", "What's the Wi-Fi password?", "Can I leave my luggage here?", "Can I check out later?", "Stop here, please", "How much is it to the centre?", "One ticket, please", "Where is the nearest station?", "I feel unwell", "It hurts here", "I have an allergy", "Where is the nearest pharmacy?", "Please call an ambulance", "Please call the police", "I've been robbed", "I've lost my passport"],
        "es": ["Hola", "Gracias", "Disculpe", "No entiendo", "¿Habla inglés?", "¿Dónde está el baño?", "Una mesa para dos, por favor", "¿Cuánto cuesta esto?", "Una bolsa, por favor", "¿Dónde está el agua?", "¿Tiene otra talla?", "El recibo, por favor", "¿Dónde está el mostrador de facturación?", "¿Cómo llego a la puerta de embarque?", "Llego tarde a mi vuelo", "Mi equipaje no ha llegado", "Tengo una reserva", "¿A qué hora es el desayuno?", "¿Cuál es la contraseña del wifi?", "¿Puedo dejar el equipaje aquí?", "¿Puedo salir más tarde?", "Pare aquí, por favor", "¿Cuánto cuesta hasta el centro?", "Un billete, por favor", "¿Dónde está la estación más cercana?", "Me encuentro mal", "Me duele aquí", "Tengo alergia", "¿Dónde está la farmacia más cercana?", "Llame a una ambulancia, por favor", "Llame a la policía, por favor", "Me han robado", "He perdido el pasaporte"],
        "ro": ["Bună ziua", "Mulțumesc", "Scuzați-mă", "Nu înțeleg", "Vorbiți engleză?", "Unde este toaleta?", "O masă pentru doi, vă rog", "Cât costă?", "O pungă, vă rog", "Unde găsesc apă?", "Aveți altă mărime?", "Bonul, vă rog", "Unde este ghișeul de check-in?", "Cum ajung la poarta de îmbarcare?", "Întârzii la zbor", "Bagajul meu nu a sosit", "Am o rezervare", "La ce oră este micul dejun?", "Care este parola de la Wi-Fi?", "Pot lăsa bagajul aici?", "Pot elibera camera mai târziu?", "Opriți aici, vă rog", "Cât costă până în centru?", "Un bilet, vă rog", "Unde este cea mai apropiată stație?", "Mă simt rău", "Mă doare aici", "Am o alergie", "Unde este cea mai apropiată farmacie?", "Chemați o ambulanță, vă rog", "Chemați poliția, vă rog", "Am fost jefuit", "Mi-am pierdut pașaportul"],
        "hu": ["Jó napot", "Köszönöm", "Elnézést", "Nem értem", "Beszél angolul?", "Hol van a mosdó?", "Egy asztalt két főre, kérem", "Mennyibe kerül?", "Egy zacskót kérek", "Hol találom a vizet?", "Van másik méretben?", "Kérem a blokkot", "Hol van az utasfelvétel?", "Hogyan jutok el a beszállókapuhoz?", "Elkések a járatomról", "Nem érkezett meg a poggyászom", "Van foglalásom", "Mikor van reggeli?", "Mi a wifi jelszava?", "Itt hagyhatom a csomagomat?", "Kijelentkezhetek később?", "Álljon meg itt, kérem", "Mennyibe kerül a központig?", "Egy jegyet kérek", "Hol van a legközelebbi állomás?", "Rosszul vagyok", "Itt fáj", "Allergiás vagyok", "Hol van a legközelebbi gyógyszertár?", "Hívjon mentőt, kérem", "Hívja a rendőrséget, kérem", "Kiraboltak", "Elvesztettem az útlevelemet"],
        "el": ["Γεια σας", "Ευχαριστώ", "Συγγνώμη", "Δεν καταλαβαίνω", "Μιλάτε αγγλικά;", "Πού είναι η τουαλέτα;", "Ένα τραπέζι για δύο, παρακαλώ", "Πόσο κάνει αυτό;", "Μια σακούλα, παρακαλώ", "Πού είναι τα νερά;", "Έχετε άλλο μέγεθος;", "Την απόδειξη, παρακαλώ", "Πού είναι το check-in;", "Πώς πάω στην πύλη επιβίβασης;", "Αργώ για την πτήση μου", "Δεν έφτασε η αποσκευή μου", "Έχω κράτηση", "Τι ώρα είναι το πρωινό;", "Ποιος είναι ο κωδικός του Wi-Fi;", "Μπορώ να αφήσω εδώ τις αποσκευές μου;", "Μπορώ να φύγω πιο αργά;", "Σταματήστε εδώ, παρακαλώ", "Πόσο κάνει μέχρι το κέντρο;", "Ένα εισιτήριο, παρακαλώ", "Πού είναι ο πιο κοντινός σταθμός;", "Δεν αισθάνομαι καλά", "Πονάω εδώ", "Έχω αλλεργία", "Πού είναι το πιο κοντινό φαρμακείο;", "Καλέστε ασθενοφόρο, παρακαλώ", "Καλέστε την αστυνομία, παρακαλώ", "Με έκλεψαν", "Έχασα το διαβατήριό μου"],
        "uk": ["Добрий день", "Дякую", "Перепрошую", "Я не розумію", "Ви говорите англійською?", "Де туалет?", "Столик на двох, будь ласка", "Скільки це коштує?", "Пакет, будь ласка", "Де у вас вода?", "Є інший розмір?", "Чек, будь ласка", "Де стійка реєстрації?", "Як пройти до виходу на посадку?", "Я запізнююся на рейс", "Мій багаж не прибув", "У мене бронювання", "О котрій сніданок?", "Який пароль від Wi-Fi?", "Можна залишити багаж?", "Можна виїхати пізніше?", "Зупиніть тут, будь ласка", "Скільки коштує до центру?", "Один квиток, будь ласка", "Де найближча станція?", "Мені погано", "Болить тут", "У мене алергія", "Де найближча аптека?", "Викличте швидку, будь ласка", "Викличте поліцію, будь ласка", "Мене обікрали", "У мене зник паспорт"],
        "it": ["Buongiorno", "Grazie", "Mi scusi", "Non capisco", "Parla inglese?", "Dov'è il bagno?", "Un tavolo per due, per favore", "Quanto costa?", "Un sacchetto, per favore", "Dove trovo l'acqua?", "Ha un'altra taglia?", "Lo scontrino, per favore", "Dov'è il banco del check-in?", "Come arrivo al gate?", "Sono in ritardo per il volo", "Il mio bagaglio non è arrivato", "Ho una prenotazione", "A che ora è la colazione?", "Qual è la password del Wi-Fi?", "Posso lasciare qui i bagagli?", "Posso fare il check-out più tardi?", "Si fermi qui, per favore", "Quanto costa fino al centro?", "Un biglietto, per favore", "Dov'è la stazione più vicina?", "Mi sento male", "Mi fa male qui", "Ho un'allergia", "Dov'è la farmacia più vicina?", "Chiami un'ambulanza, per favore", "Chiami la polizia, per favore", "Mi hanno derubato", "Ho perso il passaporto"],
        "fr": ["Bonjour", "Merci", "Excusez-moi", "Je ne comprends pas", "Parlez-vous anglais ?", "Où sont les toilettes ?", "Une table pour deux, s'il vous plaît", "Combien ça coûte ?", "Un sac, s'il vous plaît", "Où se trouve l'eau ?", "Avez-vous une autre taille ?", "Le ticket, s'il vous plaît", "Où est le comptoir d'enregistrement ?", "Comment aller à la porte d'embarquement ?", "Je suis en retard pour mon vol", "Mon bagage n'est pas arrivé", "J'ai une réservation", "À quelle heure est le petit-déjeuner ?", "Quel est le mot de passe du Wi-Fi ?", "Puis-je laisser mes bagages ici ?", "Puis-je partir plus tard ?", "Arrêtez-vous ici, s'il vous plaît", "Combien ça coûte jusqu'au centre ?", "Un ticket, s'il vous plaît", "Où est la station la plus proche ?", "Je ne me sens pas bien", "J'ai mal ici", "J'ai une allergie", "Où est la pharmacie la plus proche ?", "Appelez une ambulance, s'il vous plaît", "Appelez la police, s'il vous plaît", "On m'a volé", "J'ai perdu mon passeport"],
        "de": ["Guten Tag", "Danke", "Entschuldigung", "Ich verstehe nicht", "Sprechen Sie Englisch?", "Wo ist die Toilette?", "Einen Tisch für zwei, bitte", "Was kostet das?", "Eine Tüte, bitte", "Wo finde ich Wasser?", "Haben Sie eine andere Größe?", "Den Kassenbon, bitte", "Wo ist der Check-in-Schalter?", "Wie komme ich zum Gate?", "Ich bin spät dran für meinen Flug", "Mein Gepäck ist nicht angekommen", "Ich habe eine Reservierung", "Wann gibt es Frühstück?", "Wie lautet das WLAN-Passwort?", "Kann ich mein Gepäck hier lassen?", "Kann ich später auschecken?", "Halten Sie bitte hier", "Was kostet es bis ins Zentrum?", "Eine Fahrkarte, bitte", "Wo ist die nächste Station?", "Mir geht es nicht gut", "Es tut hier weh", "Ich habe eine Allergie", "Wo ist die nächste Apotheke?", "Rufen Sie bitte einen Krankenwagen", "Rufen Sie bitte die Polizei", "Ich wurde bestohlen", "Ich habe meinen Reisepass verloren"],
        "pt": ["Olá", "Obrigado", "Com licença", "Não compreendo", "Fala inglês?", "Onde fica a casa de banho?", "Uma mesa para dois, por favor", "Quanto custa?", "Um saco, por favor", "Onde está a água?", "Tem outro tamanho?", "O recibo, por favor", "Onde fica o balcão de check-in?", "Como chego à porta de embarque?", "Estou atrasado para o voo", "A minha bagagem não chegou", "Tenho uma reserva", "A que horas é o pequeno-almoço?", "Qual é a palavra-passe do Wi-Fi?", "Posso deixar aqui a bagagem?", "Posso sair mais tarde?", "Pare aqui, por favor", "Quanto custa até ao centro?", "Um bilhete, por favor", "Onde fica a estação mais próxima?", "Não me sinto bem", "Dói-me aqui", "Tenho uma alergia", "Onde fica a farmácia mais próxima?", "Chame uma ambulância, por favor", "Chame a polícia, por favor", "Fui roubado", "Perdi o passaporte"],
        "pl": ["Dzień dobry", "Dziękuję", "Przepraszam", "Nie rozumiem", "Czy mówi pan/pani po angielsku?", "Gdzie jest toaleta?", "Poproszę stolik dla dwóch osób", "Ile to kosztuje?", "Poproszę torbę", "Gdzie znajdę wodę?", "Czy jest inny rozmiar?", "Poproszę paragon", "Gdzie jest stanowisko odprawy?", "Jak dojść do bramki?", "Spóźnię się na lot", "Mój bagaż nie dotarł", "Mam rezerwację", "O której jest śniadanie?", "Jakie jest hasło do Wi-Fi?", "Czy mogę zostawić tu bagaż?", "Czy mogę wymeldować się później?", "Proszę się tu zatrzymać", "Ile kosztuje kurs do centrum?", "Poproszę jeden bilet", "Gdzie jest najbliższa stacja?", "Źle się czuję", "Boli mnie tutaj", "Mam alergię", "Gdzie jest najbliższa apteka?", "Proszę wezwać karetkę", "Proszę wezwać policję", "Okradziono mnie", "Nie mam paszportu, zginął"],
        "tr": ["Merhaba", "Teşekkür ederim", "Affedersiniz", "Anlamıyorum", "İngilizce biliyor musunuz?", "Tuvalet nerede?", "İki kişilik bir masa, lütfen", "Bu ne kadar?", "Bir poşet, lütfen", "Su nerede?", "Başka bedeni var mı?", "Fişi alabilir miyim, lütfen?", "Check-in kontuarı nerede?", "Biniş kapısına nasıl giderim?", "Uçağıma geç kalıyorum", "Bagajım gelmedi", "Rezervasyonum var", "Kahvaltı saat kaçta?", "Wi-Fi şifresi nedir?", "Bagajımı burada bırakabilir miyim?", "Daha geç çıkış yapabilir miyim?", "Burada durun, lütfen", "Merkeze ne kadar?", "Bir bilet, lütfen", "En yakın istasyon nerede?", "Kendimi iyi hissetmiyorum", "Burası ağrıyor", "Alerjim var", "En yakın eczane nerede?", "Lütfen ambulans çağırın", "Lütfen polisi arayın", "Soyuldum", "Pasaportumu kaybettim"],
        "cs": ["Dobrý den", "Děkuji", "Promiňte", "Nerozumím", "Mluvíte anglicky?", "Kde je toaleta?", "Stůl pro dva, prosím", "Kolik to stojí?", "Tašku, prosím", "Kde najdu vodu?", "Máte jinou velikost?", "Účtenku, prosím", "Kde je odbavovací přepážka?", "Jak se dostanu k bráně?", "Nestíhám let", "Moje zavazadlo nedorazilo", "Mám rezervaci", "V kolik hodin je snídaně?", "Jaké je heslo k Wi-Fi?", "Můžu si tu nechat zavazadla?", "Můžu se odhlásit později?", "Zastavte tady, prosím", "Kolik stojí cesta do centra?", "Jednu jízdenku, prosím", "Kde je nejbližší stanice?", "Není mi dobře", "Bolí mě tady", "Mám alergii", "Kde je nejbližší lékárna?", "Zavolejte sanitku, prosím", "Zavolejte policii, prosím", "Okradli mě", "Ztratil se mi pas"],
        "bg": ["Здравейте", "Благодаря", "Извинете", "Не разбирам", "Говорите ли английски?", "Къде е тоалетната?", "Маса за двама, моля", "Колко струва това?", "Торбичка, моля", "Къде е водата?", "Имате ли друг размер?", "Касовата бележка, моля", "Къде е гишето за чекиране?", "Как да стигна до изхода за качване?", "Закъснявам за полета", "Багажът ми не пристигна", "Имам резервация", "В колко часа е закуската?", "Каква е паролата за Wi-Fi?", "Мога ли да оставя багажа си тук?", "Мога ли да напусна по-късно?", "Спрете тук, моля", "Колко струва до центъра?", "Един билет, моля", "Къде е най-близката станция?", "Не се чувствам добре", "Боли ме тук", "Имам алергия", "Къде е най-близката аптека?", "Извикайте линейка, моля", "Извикайте полиция, моля", "Обраха ме", "Загубих си паспорта"]
    ]
}

/// Разделы разговорника. Свои разделы и фразы лежат рядом, в PhraseBook.
enum Talk: String, CaseIterable, Identifiable {
    case basic, cafe, shop, air, hotel, ride, doctor, urgent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .basic: L("Основное"); case .cafe: L("Официант"); case .shop: L("Магазин"); case .air: L("Аэропорт")
        case .hotel: L("Отель"); case .ride: L("Такси и метро"); case .doctor: L("Врач"); case .urgent: L("Срочно")
        }
    }
    var icon: String {
        switch self {
        case .basic: "hand.wave.fill"; case .cafe: "fork.knife"; case .shop: "cart.fill"; case .air: "airplane"
        case .hotel: "bed.double.fill"; case .ride: "car.fill"; case .doctor: "cross.case.fill"; case .urgent: "exclamationmark.triangle.fill"
        }
    }
    var phrases: [Phrase] {
        switch self {
        case .basic: [.hello, .thanks, .sorry, .lost, .english, .toilet]
        case .cafe: [.seat, .advise, .bill, .water, .card, .mild, .nuts, .dog]
        case .shop: [.price, .bag, .find, .size, .receipt]
        case .air: [.checkin, .gate, .late, .luggage]
        case .hotel: [.booking, .breakfast, .wifi, .store, .checkout]
        case .ride: [.taxi, .stopHere, .center, .ticket, .station]
        case .doctor: [.doctor, .ill, .hurts, .allergy, .pharmacy]
        case .urgent: [.help, .ambulance, .police, .robbed, .passport]
        }
    }
}

/// Свои фразы и разделы. Перевод хранится по языкам: приехал в другую страну, и фраза переведётся ещё раз.
struct PhraseBook: Codable, Hashable {
    struct Section: Codable, Hashable, Identifiable { var id = UUID().uuidString; var title: String; var icon = "text.bubble.fill" }
    struct Own: Codable, Hashable, Identifiable {
        var id = UUID().uuidString
        var section: String
        var text: String
        var said: [String: String] = [:]
    }
    var sections: [Section] = []
    var items: [Own] = []
    /// Отмеченные звёздочкой: ключи готовых фраз и свои.
    var stars: [String] = []

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        sections = try c.decodeIfPresent([Section].self, forKey: .sections) ?? []
        items = try c.decodeIfPresent([Own].self, forKey: .items) ?? []
        stars = try c.decodeIfPresent([String].self, forKey: .stars) ?? []
    }
    mutating func star(_ k: String) { if let i = stars.firstIndex(of: k) { stars.remove(at: i) } else { stars.append(k) } }
    mutating func save(_ o: Own) { if let i = items.firstIndex(where: { $0.id == o.id }) { items[i] = o } else { items.append(o) } }
    mutating func remove(_ id: String) { items.removeAll { $0.id == id }; stars.removeAll { $0 == id } }
    /// Раздел уходит вместе со своими фразами.
    mutating func drop(section id: String) { for o in items where o.section == id { remove(o.id) }; sections.removeAll { $0.id == id } }
    mutating func absorb(_ o: PhraseBook) {
        sections += o.sections.filter { x in !sections.contains { $0.id == x.id } }
        items += o.items.filter { x in !items.contains { $0.id == x.id } }
        stars += o.stars.filter { !stars.contains($0) }
    }
}
