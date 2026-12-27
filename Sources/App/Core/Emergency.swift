import Foundation

/// Номера только из источников, которые можно открыть. Остальные страны честно «не проверены».
enum Emergency {
    static var checked: String { DocDate.text("2026-12-25") }
    struct Info { var main: String; var more: [(String, String)] = []; var source: String; var url: String }
    private static let nl: Set<String> = ["AL", "BA", "IS", "XK", "LI", "MD", "ME", "MK", "NO", "RS", "CH", "TR"]

    static func info(_ code: String?) -> Info? {
        guard let code else { return nil }
        if Schengen.eu.contains(code) { return Info(main: "112", source: L("Еврокомиссия"), url: "https://digital-strategy.ec.europa.eu/en/policies/112") }
        if nl.contains(code) { return Info(main: "112", source: L("Правительство Нидерландов"), url: "https://www.government.nl/faq/emergency-number-112/can-i-also-call-112-from-abroad") }
        if code == "UA" { return Info(main: "112", more: [(L("Пожарные"), "101"), (L("Полиция"), "102"), (L("Скорая"), "103")], source: "GOV.UK", url: "https://www.gov.uk/foreign-travel-advice/ukraine/getting-help") }
        return nil
    }

    /// Официальные сайты министерств иностранных дел.
    static let ministries: [String: String] = ["UA": "https://mfa.gov.ua", "RO": "https://www.mae.ro", "MD": "https://mfa.gov.md", "KZ": "https://www.gov.kz/memleket/entities/mfa", "PL": "https://www.gov.pl/web/diplomacy", "DE": "https://www.auswaertiges-amt.de", "GB": "https://www.gov.uk/world/embassies", "US": "https://www.usembassy.gov", "ES": "https://www.exteriores.gob.es", "FR": "https://www.diplomatie.gouv.fr", "IT": "https://www.esteri.it", "LV": "https://www.mfa.gov.lv"]
}

/// Готовые фразы работают без интернета.
enum Phrase: CaseIterable, Identifiable {
    case taxi, help, doctor, nuts, dog, bill, advise, water, mild, card
    case hello, thanks, sorry, lost, english, toilet, seat, price, bag, find, size, receipt, checkin, gate, late, luggage, booking
    case breakfast, wifi, store, checkout, stopHere, center, ticket, station, ill, hurts, allergy, pharmacy, ambulance, police, robbed, passport
    var id: Self { self }
    var ru: String {
        switch self {
        case .taxi: "Пожалуйста, отвезите меня по этому адресу:"
        case .help: "Помогите, пожалуйста!"
        case .doctor: "Мне нужен врач"
        case .nuts: "Здесь есть орехи?"
        case .dog: "Можно с собакой?"
        case .bill: "Счёт, пожалуйста"
        case .advise: "Что посоветуете?"
        case .water: "Воду без газа, пожалуйста"
        case .mild: "Без острого, пожалуйста"
        case .card: "Можно картой?"
        default: Self.more["ru"]![Self.allCases.firstIndex(of: self)! - 10]
        }
    }
    /// Подпись под фразой на языке приложения.
    var own: String { Lang.en ? text("en") : ru }
    static let language: [String: String] = ["ES": "es", "MX": "es", "AR": "es", "CO": "es", "CL": "es", "PE": "es", "RO": "ro", "MD": "ro", "HU": "hu", "GR": "el", "CY": "el", "UA": "uk", "IT": "it", "SM": "it", "VA": "it", "FR": "fr", "MC": "fr", "BE": "fr", "LU": "fr", "DE": "de", "AT": "de", "CH": "de", "LI": "de", "PT": "pt", "BR": "pt", "PL": "pl", "TR": "tr", "CZ": "cs", "BG": "bg"]
    static let voice: [String: String] = ["es": "es-ES", "ro": "ro-RO", "hu": "hu-HU", "el": "el-GR", "uk": "uk-UA", "it": "it-IT", "fr": "fr-FR", "de": "de-DE", "pt": "pt-PT", "pl": "pl-PL", "tr": "tr-TR", "cs": "cs-CZ", "bg": "bg-BG", "en": "en-GB"]
    private static let table: [String: [String]] = [
        "en": ["Please take me to this address:", "Help me, please!", "I need a doctor", "Does this contain nuts?", "Is my dog allowed?", "The bill, please", "What do you recommend?", "Still water, please", "Not spicy, please", "Can I pay by card?"],
        "es": ["Por favor, lléveme a esta dirección:", "¡Ayúdeme, por favor!", "Necesito un médico", "¿Lleva frutos secos?", "¿Se puede entrar con perro?", "La cuenta, por favor", "¿Qué me recomienda?", "Agua sin gas, por favor", "Sin picante, por favor", "¿Puedo pagar con tarjeta?"],
        "ro": ["Vă rog, duceți-mă la această adresă:", "Ajutați-mă, vă rog!", "Am nevoie de un medic", "Conține nuci?", "Pot intra cu câinele?", "Nota, vă rog", "Ce îmi recomandați?", "Apă plată, vă rog", "Fără picant, vă rog", "Pot plăti cu cardul?"],
        "hu": ["Kérem, vigyen erre a címre:", "Segítsen, kérem!", "Orvosra van szükségem", "Van benne dió vagy mogyoró?", "Behozhatom a kutyámat?", "Kérem a számlát", "Mit ajánl?", "Szénsavmentes vizet kérek", "Ne legyen csípős, kérem", "Fizethetek kártyával?"],
        "el": ["Παρακαλώ, πηγαίνετέ με σε αυτή τη διεύθυνση:", "Βοήθεια, παρακαλώ!", "Χρειάζομαι γιατρό", "Περιέχει ξηρούς καρπούς;", "Επιτρέπεται ο σκύλος;", "Τον λογαριασμό, παρακαλώ", "Τι μου προτείνετε;", "Νερό χωρίς ανθρακικό, παρακαλώ", "Όχι καυτερό, παρακαλώ", "Μπορώ να πληρώσω με κάρτα;"],
        "uk": ["Будь ласка, відвезіть мене за цією адресою:", "Допоможіть, будь ласка!", "Мені потрібен лікар", "Тут є горіхи?", "Можна з собакою?", "Рахунок, будь ласка", "Що порадите?", "Воду без газу, будь ласка", "Без гострого, будь ласка", "Можна карткою?"],
        "it": ["Per favore, mi porti a questo indirizzo:", "Mi aiuti, per favore!", "Ho bisogno di un medico", "Contiene frutta a guscio?", "Posso entrare con il cane?", "Il conto, per favore", "Cosa mi consiglia?", "Acqua naturale, per favore", "Non piccante, per favore", "Posso pagare con la carta?"],
        "fr": ["S'il vous plaît, conduisez-moi à cette adresse :", "Aidez-moi, s'il vous plaît !", "J'ai besoin d'un médecin", "Est-ce que ça contient des noix ?", "Les chiens sont-ils acceptés ?", "L'addition, s'il vous plaît", "Que me conseillez-vous ?", "De l'eau plate, s'il vous plaît", "Pas épicé, s'il vous plaît", "Puis-je payer par carte ?"],
        "de": ["Bitte bringen Sie mich zu dieser Adresse:", "Helfen Sie mir, bitte!", "Ich brauche einen Arzt", "Sind da Nüsse drin?", "Darf mein Hund mit hinein?", "Die Rechnung, bitte", "Was empfehlen Sie?", "Stilles Wasser, bitte", "Nicht scharf, bitte", "Kann ich mit Karte zahlen?"],
        "pt": ["Por favor, leve-me a esta morada:", "Ajude-me, por favor!", "Preciso de um médico", "Isto tem frutos secos?", "Posso entrar com o cão?", "A conta, por favor", "O que recomenda?", "Água sem gás, por favor", "Sem picante, por favor", "Posso pagar com cartão?"],
        "pl": ["Proszę zawieźć mnie pod ten adres:", "Proszę o pomoc!", "Potrzebuję lekarza", "Czy są w tym orzechy?", "Czy można wejść z psem?", "Poproszę rachunek", "Co pan/pani poleca?", "Poproszę wodę niegazowaną", "Poproszę bez ostrych przypraw", "Czy można zapłacić kartą?"],
        "tr": ["Lütfen beni bu adrese götürün:", "Yardım edin, lütfen!", "Doktora ihtiyacım var", "İçinde fındık veya ceviz var mı?", "Köpekle girebilir miyim?", "Hesap, lütfen", "Ne önerirsiniz?", "Gazsız su, lütfen", "Acısız olsun, lütfen", "Kartla ödeyebilir miyim?"],
        "cs": ["Prosím, odvezte mě na tuto adresu:", "Pomozte mi, prosím!", "Potřebuji lékaře", "Obsahuje to ořechy?", "Můžu dovnitř se psem?", "Účet, prosím", "Co doporučujete?", "Neperlivou vodu, prosím", "Nepálivé, prosím", "Můžu platit kartou?"],
        "bg": ["Моля, закарайте ме на този адрес:", "Помощ, моля!", "Имам нужда от лекар", "Има ли ядки в това?", "Може ли с куче?", "Сметката, моля", "Какво препоръчвате?", "Негазирана вода, моля", "Без лютиво, моля", "Мога ли да платя с карта?"]]
    static func lang(_ code: String?) -> String { code.flatMap { language[$0] } ?? "en" }
    func text(_ lang: String) -> String {
        let i = Self.allCases.firstIndex(of: self)!
        return i < 10 ? (Self.table[lang] ?? Self.table["en"]!)[i] : (Self.more[lang] ?? Self.more["en"]!)[i - 10]
    }
}
