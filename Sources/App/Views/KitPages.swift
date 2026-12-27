import CoreLocation
import MapKit
import SwiftUI

/// Инструменты, которые работают без поездки.
enum Kit: String, CaseIterable, Identifiable {
    case flight, radius, clocks, sky, compass, money, tips
    var id: String { rawValue }
    var title: String { switch self { case .flight: L("Полёт"); case .radius: L("Радиус"); case .clocks: L("Часы и звонки"); case .sky: L("Солнце и луна"); case .compass: L("Компас"); case .money: L("Валюты"); case .tips: L("Чаевые") } }
    var sub: String { switch self { case .flight: L("Расстояние и время, с пересадками"); case .radius: L("Куда можно доехать отсюда"); case .clocks: L("Время в городах и когда звонить"); case .sky: L("Свет для съёмки на любой день"); case .compass: L("Стороны света, солнце и дом"); case .money: L("Работает без интернета"); case .tips: L("Обычаи и счёт на всех") } }
    var icon: String { switch self { case .flight: "airplane"; case .radius: "circle.dashed"; case .clocks: "clock.fill"; case .sky: "sun.horizon.fill"; case .compass: "safari.fill"; case .money: "eurosign.arrow.circlepath"; case .tips: "banknote.fill" } }
    var hex: UInt32 { switch self { case .flight: 0x1669C0; case .radius: 0x0F6170; case .clocks: 0x4338B8; case .sky: 0xA35C00; case .compass: 0xC4213A; case .money: 0x16834F; case .tips: 0x9A2340 } }
}

struct KitsPage: View {
    /// Ответы плиток считаются после появления листа: база городов большая и держала открытие.
    @State private var facts: [Kit: (String, String)] = [:]
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Инструменты")).title()
                // Плитки сразу показывают ответ: открывать нужно, только если хочется подробнее.
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(Kit.allCases) { k in Button { ui.page = .kit(k) } label: { tile(k) }.buttonStyle(Press()) }
                    Button { ui.page = .tool(.photos) } label: { tile("photo.stack.fill", 0x9A2C8F, L("Из фото"), L("Найти"), L("поездки по снимкам")) }.buttonStyle(Press())
                }
                Head(L("Паспорт и планы"))
                list([("wave.3.right", L("Чип паспорта"), L("Имя, фото и срок по NFC, без интернета"), 0x14614A, .chip), ("seal.fill", L("Штампы в паспорте"), L("Камера прочитает страну и дату"), 0x8A4B10, .stamps), ("calendar", L("Места из календаря"), L("События с адресом в план поездки"), 0xB4470B, .agenda), ("text.viewfinder", L("Билеты со скриншотов"), L("Найти и сохранить в документы"), 0x4338B8, .screens)])
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .task {
            await Task.detached(priority: .userInitiated) { _ = Cities.shared }.value
            guard !Task.isCancelled else { return }
            let r = Dictionary(uniqueKeysWithValues: Kit.allCases.map { ($0, live($0)) })
            if facts.isEmpty { facts = r } else { withAnimation(DS.quick) { facts = r } }
        }
    }
    private func tile(_ k: Kit) -> some View { let l = facts[k]; return tile(k.icon, k.hex, k.title, l?.0 ?? " ", l?.1 ?? k.sub) }
    private func tile(_ i: String, _ h: UInt32, _ name: String, _ big: String, _ small: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) { Image(systemName: i).font(.footnote.weight(.semibold)).frame(width: 18); Text(name).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 0) {
                Text(big).font(.face(23, .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText()).frame(height: 28)
                Text(small).font(.caption).foregroundStyle(DS.mut).lineLimit(1).minimumScaleFactor(0.75).frame(height: 17)
            }
        }
        .foregroundStyle(DS.ink).padding(13).frame(maxWidth: .infinity, alignment: .leading).card(24).contentShape(.rect).accessibilityElement(children: .combine)
    }
    /// Живой ответ инструмента: число и пояснение.
    private func live(_ k: Kit) -> (String, String) {
        let home = store.baseTown, there = store.tripTown, town = there ?? home, code = store.trip?.code ?? store.world.home?.code
        switch k {
        case .flight:
            if let a = home, let b = there, a.id != b.id { return ("≈ " + Fmt.span(Geo.flight(Planner.distance(a.coord, b.coord))), "\(a.name) – \(b.name)") }
            return (L("Откуда?"), L("время и расстояние"))
        case .radius: return (Fmt.km(5), L("пешком от центра за час"))
        case .clocks: return town.map { (Fmt.time(DayText.minute(store.now, tz: $0.tz)), $0.name) } ?? ("24:00", L("время в городах"))
        case .sky:
            guard let t = town, let s = Sun(t.coord, day: store.now, tz: t.tz) else { return (L("Солнце"), L("закат и луна")) }
            return (Fmt.time(s.set), L("закат, \(t.name)"))
        case .compass: return (L("Север"), L("и где твой дом"))
        case .money:
            let a = store.trip?.currency ?? "EUR", b = store.world.home?.code.flatMap { Facts.all[$0]?.c } ?? (a == "USD" ? "EUR" : "USD")
            guard a != b, let r = Rates.rate(a, b) else { return (a, L("любая валюта")) }
            return (Money.text((r * 100).rounded() / 100, b), L("за 1 \(a)"))
        case .tips: let h = Tips.habit(code); return (h.high == 0 ? L("Не нужны") : h.low == 0 ? L("до \(h.high)%") : "\(h.low)–\(h.high)%", code.map(Atlas.name) ?? L("обычаи стран"))
        }
    }
    private func list(_ r: [(String, String, String, UInt32, Page)]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(r.enumerated()), id: \.offset) { i, x in
                if i > 0 { Divider().padding(.leading, 43) }
                Button { ui.page = x.4 } label: { Row(icon: x.0, title: x.1, sub: x.2, hex: x.3) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.vertical, 3) }.buttonStyle(Press())
            }
        }
        .padding(.horizontal, 12).card()
    }
}

struct KitPage: View {
    var kit: Kit
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(kit.title).title()
                switch kit {
                case .flight: FlightKit()
                case .radius: RadiusKit()
                case .clocks: ClocksKit()
                case .sky: SkyKit()
                case .compass: CompassKit()
                case .money: MoneyKit()
                case .tips: TipsKit()
                }
            }
            .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Поле выбора города: база на телефоне, без интернета.
struct TownField: View {
    var title: String
    @Binding var town: Town?
    @State private var asking = false
    var body: some View {
        Button { asking = true } label: {
            HStack { Text(title).foregroundStyle(DS.mut); Spacer(); Text(town.map { "\(Atlas.flag($0.code)) \($0.name)" } ?? L("Выбрать")).foregroundStyle(town == nil ? DS.ink : DS.ink).fontWeight(.medium).lineLimit(1) }.frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(Press())
        .sheet(isPresented: $asking) { TownSearch { town = $0 }.sheetLook() }
    }
}
struct TownSearch: View {
    var done: (Town) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var list: [Town] = []
    @FocusState private var on: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(DS.mut); TextField(L("Город"), text: $text).focused($on).autocorrectionDisabled() }.padding(.horizontal, 13).frame(minHeight: 46).background(DS.card, in: .rect(cornerRadius: 16, style: .continuous)).padding(.top, 24)
            ForEach(list) { t in
                Button { done(t); dismiss() } label: { HStack(spacing: 10) { Text(Atlas.flag(t.code)).font(.body); VStack(alignment: .leading, spacing: 0) { Text(t.name).font(.subheadline.weight(.medium)); Text(Atlas.name(t.code)).font(.caption).foregroundStyle(DS.mut) }; Spacer() }.frame(minHeight: 42).contentShape(.rect) }.buttonStyle(Press())
            }
            Spacer()
        }
        .foregroundStyle(DS.ink).padding(.horizontal, 16)
        .onAppear { on = true }
        .task(id: text) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let q = text
            let r = await Task.detached(priority: .userInitiated) { Cities.shared.find(q) }.value
            if !Task.isCancelled { list = r }
        }
    }
}

extension Store {
    /// Город, с которого удобно начать: дом или место съёмок.
    var baseTown: Town? { (world.home.flatMap { Cities.shared.at($0.coord) } ?? trip.flatMap { Cities.shared.at($0.center) })?.town }
    var tripTown: Town? { trip.flatMap { Cities.shared.at($0.center)?.town } }
}

/// Полёт посадочным талоном: города крупно, время вылета двигаешь, прилёт по местному считается сам.
private struct FlightKit: View {
    @Environment(Store.self) private var store
    @State private var a: Town?
    @State private var b: Town?
    @State private var stops: [Town] = []
    @State private var pick: Pick?
    @State private var out = 600
    @State private var turn = 0.0
    private enum Pick: String, Identifiable { case from, to, stop; var id: String { rawValue } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                end(a, L("Откуда"), .leading) { pick = .from }
                Button { withAnimation(.spring(duration: 0.45, bounce: 0.25)) { swap(&a, &b); stops.reverse(); turn += 180 } } label: { Image(systemName: "airplane").font(.subheadline.weight(.semibold)).foregroundStyle(DS.ink).rotationEffect(.degrees(turn)).frame(width: 42, height: 42).contentShape(.circle) }
                    .buttonStyle(Press()).glass(.circle).disabled(a == nil && b == nil).accessibilityLabel(L("Поменять местами"))
                end(b, L("Куда"), .trailing) { pick = .to }
            }
            .padding(16)
            ForEach(Array(stops.enumerated()), id: \.element.id) { i, s in
                Divider().padding(.horizontal, 16)
                HStack(spacing: 10) { Image(systemName: "arrow.triangle.branch").font(.footnote).foregroundStyle(DS.mut); Text(L("Пересадка")).foregroundStyle(DS.mut); Spacer(); Text("\(Atlas.flag(s.code)) \(s.name)").fontWeight(.semibold); Button { withAnimation(DS.quick) { _ = stops.remove(at: i) } } label: { Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(DS.mut).frame(width: 34, height: 40).contentShape(.rect) }.accessibilityLabel(L("Убрать")) }.padding(.leading, 16).padding(.trailing, 6).frame(minHeight: 44)
            }
            if let a, let b { times(a, b) }
        }
        .card(28)
        .onAppear { if a == nil { a = store.baseTown; b = store.tripTown; if a?.id == b?.id { b = nil } } }
        .sheet(item: $pick) { p in TownSearch { t in withAnimation(DS.quick) { switch p { case .from: a = t; case .to: b = t; case .stop: stops.append(t) } } }.sheetLook() }
        .sensoryFeedback(.impact(weight: .light), trigger: turn)
        if let a, let b {
            let path = [a] + stops + [b], legs = zip(path, path.dropFirst()).map { Planner.distance($0.coord, $1.coord) }, sum = legs.reduce(0, +), direct = Planner.distance(a.coord, b.coord)
            Map(initialPosition: .automatic, interactionModes: [.pan, .zoom]) {
                MeMark()
                ForEach(Array(zip(path, path.dropFirst()).enumerated()), id: \.offset) { _, p in MapPolyline(coordinates: Geo.arc(p.0.coord, p.1.coord).map(\.cl)).stroke(DS.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
                ForEach(path) { t in Annotation(t.name, coordinate: t.coord.cl) { Circle().fill(.white).frame(width: 12, height: 12).overlay { Circle().strokeBorder(DS.accent, lineWidth: 3) } } }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll)).id(path.map(\.id).joined()).frame(height: 230).clipShape(.rect(cornerRadius: 24, style: .continuous))
            HStack(spacing: 8) {
                fact(Fmt.km(sum), stops.isEmpty ? L("по прямой") : L("весь путь"))
                fact("\(Int((sum / 40075 * 100).rounded()))%", L("оборота Земли"))
                fact(Geo.gap(a.tz, b.tz, at: store.now), L("разница"))
            }
            if !stops.isEmpty { Text(L("С пересадками длиннее прямого на \(Fmt.km(sum - direct))")).font(.footnote).foregroundStyle(DS.mut) }
            lag((b.tz.secondsFromGMT(for: store.now) - a.tz.secondsFromGMT(for: store.now)) / 3600)
        }
        Button { pick = .stop } label: { Label(L("Пересадка"), systemImage: "plus") }.buttonStyle(Pill(wide: true))
        Text(L("Время примерное: 830 км/ч и полчаса на взлёт и посадку. Без ожидания в аэропортах.")).font(.caption).foregroundStyle(DS.mut)
    }

    private func end(_ t: Town?, _ hint: String, _ side: HorizontalAlignment, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: side, spacing: 2) {
                Text(hint).font(.caption).foregroundStyle(DS.mut)
                Text(t.flatMap(port) ?? t.map { String($0.name.prefix(3)).uppercased() } ?? "?").font(.face(34, .bold)).tracking(1).contentTransition(.numericText())
                Text(t.map { "\(Atlas.flag($0.code)) \($0.name)" } ?? L("Выбрать")).font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: Alignment(horizontal: side, vertical: .center)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel("\(hint): \(t?.name ?? L("Выбрать"))")
    }
    /// Код ближайшего аэропорта, если он рядом с городом.
    private func port(_ t: Town) -> String? {
        Heritage.all(.air).filter { $0.w != nil && Planner.distance($0.coord, t.coord) < 60 }.min { Planner.distance($0.coord, t.coord) < Planner.distance($1.coord, t.coord) }?.w
    }
    private func times(_ a: Town, _ b: Town) -> some View {
        let path = [a] + stops + [b], air = zip(path, path.dropFirst()).reduce(0) { $0 + Geo.flight(Planner.distance($1.0.coord, $1.1.coord)) } + stops.count * 90
        let day = DayText.text(store.now, tz: a.tz), land = DayText.date(day, tz: a.tz, minute: out).addingTimeInterval(Double(air) * 60)
        let next = DayText.days(from: day, to: DayText.text(land, tz: b.tz))
        return VStack(spacing: 0) {
            // Линия отрыва, как у талона.
            Capsule().stroke(DS.grab, style: StrokeStyle(lineWidth: 1.2, dash: [4, 5])).frame(height: 1).padding(.horizontal, 16)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) { Text(L("Вылет")).font(.caption).foregroundStyle(DS.mut); MinutePicker(minute: $out).frame(height: 32) }
                Spacer()
                VStack(spacing: 4) { Text(stops.isEmpty ? L("В воздухе") : L("В пути")).font(.caption).foregroundStyle(DS.mut); Text("≈ " + Fmt.span(air)).font(.subheadline.weight(.semibold)).contentTransition(.numericText()).frame(height: 32) }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) { Text(L("Прилёт")).font(.caption).foregroundStyle(DS.mut); HStack(alignment: .top, spacing: 2) { Text(Fmt.time(DayText.minute(land, tz: b.tz))).font(.title3.weight(.bold)).monospacedDigit().contentTransition(.numericText()); if next > 0 { Text("+\(next)").font(.caption2.bold()).foregroundStyle(DS.mut) } }.frame(height: 32) }
            }
            .padding(16).animation(DS.quick, value: out)
        }
    }
    /// Что почувствует тело: совет зависит от разницы поясов.
    @ViewBuilder private func lag(_ gap: Int) -> some View {
        let n = abs(gap)
        Row(icon: n < 3 ? "face.smiling.fill" : gap > 0 ? "sunrise.fill" : "sunset.fill", title: n == 0 ? L("Часы переводить не нужно") : n < 3 ? L("Джетлага почти не будет") : L("Привыкать около \(Fmt.plural(max(1, n * 2 / 3), L("день"), L("дня"), L("дней")))"),
            sub: n == 0 ? L("Там то же время, что и дома") : n < 3 ? L("Часы сдвинутся на \(Fmt.span(n * 60))") : gap > 0 ? L("Летишь на восток: за пару дней ложись раньше") : L("Летишь на запад: за пару дней ложись позже"), hex: 0xE08A00)
            .padding(.horizontal, 13).padding(.vertical, 6).card()
    }
}
private func fact(_ a: String, _ b: String) -> some View { VStack(spacing: 1) { Text(a).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6).monospacedDigit(); Text(b).font(.caption2).foregroundStyle(DS.mut).lineLimit(1) }.frame(maxWidth: .infinity).padding(.vertical, 11).padding(.horizontal, 4).card(18) }

private struct RadiusKit: View {
    @Environment(Store.self) private var store
    @State private var town: Town?
    @State private var level = 5.0
    @State private var camera: MapCameraPosition = .automatic
    private static let steps: [Double] = [1, 2, 5, 10, 25, 50, 100, 200, 300, 500, 750, 1000, 1500, 2000, 3000, 5000, 7500, 10000]
    var body: some View {
        let km = Self.steps[Int(level)]
        VStack(spacing: 0) { TownField(title: L("Центр"), town: $town) }.padding(.horizontal, 13).card()
            .onAppear { if town == nil { town = store.tripTown ?? store.baseTown } }
            .task { if big.isEmpty { big = await Task.detached(priority: .userInitiated) { Cities.shared.top(1500) }.value } }
        if let town {
            Map(position: $camera, interactionModes: [.pan, .zoom]) {
                MeMark()
                MapPolygon(coordinates: (0..<180).map { Geo.shift(town.coord, km: km, bearing: Double($0) * 2).cl }).foregroundStyle(DS.accent.opacity(0.16)).stroke(DS.accent, lineWidth: 2)
                Annotation(town.name, coordinate: town.coord.cl) { Circle().fill(DS.accent).frame(width: 12, height: 12).overlay { Circle().strokeBorder(.white, lineWidth: 2) } }
            }
            .mapStyle(.standard(elevation: km > 2500 ? .realistic : .flat, emphasis: .muted, pointsOfInterest: .excludingAll)).frame(height: 300).clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay(alignment: .topTrailing) { LocateButton { c in if let t = Cities.shared.at(c)?.town { withAnimation(DS.quick) { self.town = t } } }.environment(\.onMap, true).padding(10) }
            .onChange(of: "\(town.id)\(km)", initial: true) { withAnimation(.easeInOut(duration: 0.5)) { camera = .camera(MapCamera(centerCoordinate: town.coord.cl, distance: min(40_000_000, km * 5600))) } }
            HStack { Text(Fmt.km(km)).font(.title2.bold()).monospacedDigit().contentTransition(.numericText()); Spacer(); Text(how(km)).font(.footnote).foregroundStyle(DS.mut) }
            Slider(value: $level.animation(DS.quick), in: 0...Double(Self.steps.count - 1), step: 1).accessibilityLabel(L("Радиус"))
            let inside = near(town, km)
            if !inside.isEmpty {
                Head(L("Внутри круга"))
                Wrap(gap: 6, line: 6) { ForEach(inside) { t in Tag(text: "\(Atlas.flag(t.code)) \(t.name), \(Fmt.km(Planner.distance(t.coord, town.coord)))") } }
            }
        }
    }
    private func how(_ km: Double) -> String { km <= 5 ? L("можно дойти пешком") : km <= 100 ? L("около \(Fmt.span(Int(km / 70 * 60) / 5 * 5)) на машине") : km <= 600 ? L("день на машине или поезд") : L("≈ \(Fmt.span(Geo.flight(km))) самолётом") }
    private func near(_ c: Town, _ km: Double) -> [Town] { big.filter { $0.id != c.id && Planner.distance($0.coord, c.coord) < km }.prefix(14).map { $0 } }
    @State private var big: [Town] = []
}

struct ClocksKit: View {
    @Environment(Store.self) private var store
    @State private var shift = 0.0
    @State private var adding = false
    var body: some View {
        let keys = store.world.clocks, towns = keys.compactMap { Cities.shared.byKey($0) }, t = store.now.addingTimeInterval(shift * 60)
        if towns.isEmpty { Text(L("Добавь города: свой, близких и тот, куда едешь.")).foregroundStyle(DS.mut) }
        if let base = towns.first {
            VStack(spacing: 0) {
                ForEach(Array(towns.enumerated()), id: \.element.id) { i, x in
                    if i > 0 { Divider() }
                    HStack(spacing: 11) {
                        Dial(minute: DayText.minute(t, tz: x.tz)).frame(width: 38, height: 38)
                        VStack(alignment: .leading, spacing: 1) { Text(x.name).font(.subheadline.weight(.medium)); Text([when(t, base.tz, x.tz), i == 0 ? nil : Geo.gap(base.tz, x.tz, at: t)].compactMap { $0 }.joined(separator: ", ")).font(.caption).foregroundStyle(DS.mut) }
                        Spacer()
                        Text(Fmt.time(DayText.minute(t, tz: x.tz))).font(.title3.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                    }
                    .frame(minHeight: 56).contentShape(.rect)
                    .contextMenu {
                        if i > 0 { Button { store.changeWorld(nil) { w in w.clocks.removeAll { $0 == x.id }; w.clocks.insert(x.id, at: 0) } } label: { Label(L("Сделать главным"), systemImage: "arrow.up") } }
                        Button(role: .destructive) { store.changeWorld(nil) { $0.clocks.removeAll { $0 == x.id } } } label: { Label(L("Убрать"), systemImage: "trash") }
                    }
                }
            }
            .padding(.horizontal, 13).card()
            VStack(spacing: 4) {
                HStack { Text(shift == 0 ? L("Сейчас") : (shift > 0 ? "+" : "−") + Fmt.span(Int(abs(shift)))).font(.footnote.weight(.semibold)).monospacedDigit(); Spacer(); if shift != 0 { Button(L("Вернуть")) { withAnimation(DS.quick) { shift = 0 } }.font(.footnote.weight(.semibold)) } }
                Slider(value: $shift, in: -720...720, step: 15).accessibilityLabel(L("Сдвинуть время"))
            }
            if towns.count > 1 { calls(towns, base) }
        }
        Button { adding = true } label: { Label(L("Город"), systemImage: "plus") }.buttonStyle(Pill(look: towns.isEmpty ? .dark : .soft, wide: true))
            .sheet(isPresented: $adding) { TownSearch { t in store.changeWorld(nil) { if !$0.clocks.contains(t.id) { $0.clocks.append(t.id) } } }.sheetLook() }
            .onAppear { if keys.isEmpty { let t = [store.baseTown, store.tripTown].compactMap { $0?.id }; if !t.isEmpty { store.changeWorld(nil) { w in for k in t where !w.clocks.contains(k) { w.clocks.append(k) } } } } }
    }
    private func when(_ t: Date, _ a: TimeZone, _ b: TimeZone) -> String? { let d = DayText.days(from: DayText.text(t, tz: a), to: DayText.text(t, tz: b)); return d == 0 ? L("сегодня") : d > 0 ? L("завтра") : L("вчера") }
    @ViewBuilder private func calls(_ towns: [Town], _ base: Town) -> some View {
        let r = Geo.call(towns.map(\.tz), day: store.now)
        Head(L("Когда звонить"))
        VStack(alignment: .leading, spacing: 9) {
            Text(r.isEmpty ? L("Общего времени с 9 до 22 нет ни часа.") : L("\(r.map { "\(Fmt.time($0.lowerBound))–\(Fmt.time($0.upperBound == 1440 ? 1440 : $0.upperBound))" }.joined(separator: ", ")) по времени города \(base.name)")).font(.subheadline.weight(.medium))
            ForEach(towns) { x in
                HStack(spacing: 8) {
                    Text(x.name).font(.caption).foregroundStyle(DS.mut).frame(width: 74, alignment: .leading).lineLimit(1)
                    HStack(spacing: 1.5) {
                        ForEach(0..<24, id: \.self) { h in
                            let start = DayText.calendar(base.tz).startOfDay(for: store.now).addingTimeInterval(Double(h) * 3600 + 1800), m = DayText.minute(start, tz: x.tz)
                            let ok = r.contains { $0.contains(h * 60 + 30) }
                            RoundedRectangle(cornerRadius: 2.5).fill(ok ? DS.accent : m >= 540 && m < 1320 ? DS.sun.opacity(0.75) : DS.grab.opacity(0.7)).frame(height: 18)
                        }
                    }
                }
            }
            Text(L("Жёлтым: день с 9 до 22. Оранжевым: удобно всем.")).font(.caption).foregroundStyle(DS.mut)
        }
        .padding(13).card()
    }
}
/// Циферблат: светлый днём, тёмный ночью.
private struct Dial: View {
    var minute: Int
    var body: some View {
        let day = minute >= 420 && minute < 1200
        ZStack {
            Circle().fill(day ? Color(hex: 0xFFF3D1) : Color(hex: 0x1D2747))
            Capsule().fill(day ? Color(hex: 0x14161B) : .white).frame(width: 2.4, height: 10).offset(y: -5).rotationEffect(.degrees(Double(minute % 720) / 2))
            Capsule().fill(day ? Color(hex: 0x14161B) : .white).frame(width: 1.6, height: 14).offset(y: -7).rotationEffect(.degrees(Double(minute % 60) * 6))
        }
        .overlay { Circle().strokeBorder(DS.line, lineWidth: 1) }.accessibilityHidden(true)
    }
}

private struct SkyKit: View {
    @Environment(Store.self) private var store
    @State private var town: Town?
    @State private var day = Date()
    var body: some View {
        VStack(spacing: 0) { TownField(title: L("Где"), town: $town); Divider(); DatePicker(L("День"), selection: $day, displayedComponents: .date).foregroundStyle(DS.mut).frame(minHeight: 44) }.padding(.horizontal, 13).card()
            .onAppear { if town == nil { town = store.tripTown ?? store.baseTown; day = store.now } }
        if let town {
            let sun = Sun(town.coord, day: day, tz: town.tz), moon = Geo.moon(DayText.calendar(town.tz).startOfDay(for: day).addingTimeInterval(21 * 3600)), mt = Geo.moonTimes(day, tz: town.tz, town.coord)
            if let sun {
                HStack(spacing: 8) { fact(Fmt.time(sun.rise), L("восход")); fact(Fmt.time(sun.set), L("закат")); fact(Fmt.span(sun.set - sun.rise), L("день")) }
                VStack(spacing: 0) {
                    line("sunrise.fill", L("Утренний золотой час"), "\(Fmt.time(sun.rise))–\(Fmt.time(sun.goldenEnd))", 0xA35C00); Divider()
                    line("sun.horizon.fill", L("Вечерний золотой час"), "\(Fmt.time(sun.golden))–\(Fmt.time(sun.set))", 0xB4470B); Divider()
                    line("moon.haze.fill", L("Синий час"), "\(Fmt.time(sun.set))–\(Fmt.time(sun.blue))", 0x155FB3); Divider()
                    line("location.north.line.fill", L("Солнце садится"), Sun.side(sun.setAzimuth), 0x50555E)
                }
                .padding(.horizontal, 12).card()
            } else { Text(L("Полярный день или ночь: солнце сегодня не садится или не встаёт.")).foregroundStyle(DS.mut) }
            HStack(spacing: 14) {
                MoonDisc(moon: moon).frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text(moon.title).font(.subheadline.weight(.semibold))
                    Text(L("Освещена на \(Int((moon.light * 100).rounded()))%")).font(.footnote).foregroundStyle(DS.mut)
                    Text([mt.rise.map { L("взойдёт в \(Fmt.time($0))") }, mt.set.map { L("зайдёт в \(Fmt.time($0))") }].compactMap { $0 }.joined(separator: ", ")).font(.footnote).foregroundStyle(DS.mut)
                }
                Spacer()
            }
            .padding(13).card()
        }
    }
    private func line(_ i: String, _ a: String, _ b: String, _ h: UInt32) -> some View { HStack(spacing: 10) { Image(systemName: i).font(.footnote).foregroundStyle(Color.tint(h)).frame(width: 24); Text(a); Spacer(); Text(b).font(.subheadline.weight(.semibold)).monospacedDigit() }.frame(minHeight: 42) }
}
struct MoonDisc: View {
    var moon: Geo.Moon
    var body: some View {
        Canvas { c, z in
            let r: CGFloat = min(z.width, z.height) / 2 - 1
            let x: CGFloat = z.width / 2, y: CGFloat = z.height / 2
            c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: 0x2A3352)))
            // Граница света: полуэллипс, который меняет сторону в полнолуние.
            let k = CGFloat(cos(moon.phase * 2 * Double.pi)), side: CGFloat = moon.phase < 0.5 ? r : -r
            var edge: [CGPoint] = []
            for i in 0...40 {
                let a: CGFloat = CGFloat(i) / 40 * CGFloat.pi - CGFloat.pi / 2
                edge.append(CGPoint(x: x + side * cos(a), y: y + r * sin(a)))
            }
            for i in 0...40 {
                let a: CGFloat = CGFloat.pi / 2 - CGFloat(i) / 40 * CGFloat.pi
                edge.append(CGPoint(x: x + side * cos(a) * k, y: y + r * sin(a)))
            }
            let p = Path { p in p.addLines(edge); p.closeSubpath() }
            c.fill(p, with: .color(Color(hex: 0xF6EFD9)))
        }
        .accessibilityHidden(true)
    }
}

@Observable
final class Heading: NSObject, CLLocationManagerDelegate {
    private(set) var degrees: Double?
    @ObservationIgnored private let m = CLLocationManager()
    func start() { m.delegate = self; m.headingFilter = 1; if CLLocationManager.headingAvailable() { m.startUpdatingHeading() } }
    func stop() { m.stopUpdatingHeading() }
    func locationManager(_ x: CLLocationManager, didUpdateHeading h: CLHeading) { degrees = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading }
}
private struct CompassKit: View {
    @Environment(Store.self) private var store
    @State private var heading = Heading()
    @State private var to: Town?
    private let me = Whereabouts.shared
    var body: some View {
        let c = me.coord ?? store.trip?.center ?? store.world.home?.coord, h = heading.degrees ?? 0
        ZStack {
            Circle().fill(DS.card).overlay { Circle().strokeBorder(DS.rim, lineWidth: 1) }.overlay { Circle().strokeBorder(DS.line, lineWidth: 0.7) }
            ForEach(0..<72, id: \.self) { i in tick(i, h) }
            ForEach(0..<4, id: \.self) { i in letter(i, h) }
            if let c {
                let s = Geo.sun(store.now, c), m = Geo.moonSpot(store.now, c)
                if s.height > -1 { mark("sun.max.fill", s.azimuth - h, Color(hex: 0xF0A21C)) }
                if m.height > 0 { mark("moon.fill", m.azimuth - h, Color(hex: 0x8FA0C8)) }
                if let home = store.world.home, Planner.distance(home.coord, c) > 5 { mark("house.fill", Geo.bearing(c, home.coord) - h, DS.accent) }
                if let to { mark("mappin", Geo.bearing(c, to.coord) - h, DS.bad) }
            }
            VStack(spacing: 0) { Text("\(Int(h.rounded()) % 360)°").font(.face(38, .bold)).monospacedDigit(); Text(Sun.side(Int(h) % 360)).font(.footnote).foregroundStyle(DS.mut) }
            Image(systemName: "arrowtriangle.down.fill").font(.caption).foregroundStyle(DS.bad).offset(y: -146)
        }
        .frame(height: 300).frame(maxWidth: .infinity)
        .animation(.interactiveSpring(duration: 0.25), value: h)
        .onAppear { me.ask(); heading.start() }.onDisappear { heading.stop() }
        if heading.degrees == nil { Text(L("Компас ожидает датчик. В симуляторе и рядом с магнитом он молчит.")).font(.caption).foregroundStyle(DS.mut) }
        VStack(spacing: 0) {
            TownField(title: L("Направление на"), town: $to)
            if let to, let c { Divider(); HStack { Text("\(Int(Geo.bearing(c, to.coord).rounded()))°, \(Sun.side(Int(Geo.bearing(c, to.coord))))"); Spacer(); Text(Fmt.km(Planner.distance(c, to.coord))).fontWeight(.semibold) }.frame(minHeight: 44) }
        }
        .padding(.horizontal, 13).card()
        Text(L("Значки на круге: солнце, луна, дом и выбранный город.")).font(.caption).foregroundStyle(DS.mut)
    }
    private func tick(_ i: Int, _ h: Double) -> some View {
        let big = i % 6 == 0, turn: Double = Double(i) * 5 - h
        return Capsule().fill(i % 18 == 0 ? DS.ink : DS.grab).frame(width: big ? 2 : 1, height: big ? 12 : 7).offset(y: -128).rotationEffect(.degrees(turn))
    }
    private func letter(_ i: Int, _ h: Double) -> some View {
        let s: String = [L("С"), L("В"), L("Ю"), L("З")][i], turn: Double = Double(i) * 90 - h
        return Text(s).font(.headline).foregroundStyle(i == 0 ? DS.bad : DS.ink).rotationEffect(.degrees(-turn)).offset(y: -102).rotationEffect(.degrees(turn))
    }
    private func mark(_ i: String, _ a: Double, _ c: Color) -> some View { Image(systemName: i).font(.footnote.bold()).foregroundStyle(c).rotationEffect(.degrees(-a)).offset(y: -76).rotationEffect(.degrees(a)) }
}

private struct MoneyKit: View {
    @Environment(Store.self) private var store
    @AppStorage("fxFrom") private var from = "EUR"
    @State private var text = "100"
    @State private var fresh = 0
    var body: some View {
        let v = Money.parse(text) ?? 0, mine = list
        HStack(spacing: 10) {
            TextField("100", text: $text).keyboardType(.decimalPad).font(.face(30, .bold)).accessibilityLabel(L("Сумма"))
            Menu { Picker("", selection: $from) { ForEach(all, id: \.self) { Text("\($0) \(name($0))").tag($0) } } } label: { HStack(spacing: 4) { Text(from).font(.headline); Image(systemName: "chevron.up.chevron.down").font(.caption2) }.padding(.horizontal, 12).frame(minHeight: 36).track(.capsule) }
        }
        .padding(13).card()
        .task { await Rates.refresh(); fresh += 1 }
        if let t = Rates.saved {
            VStack(spacing: 0) {
                ForEach(Array(mine.enumerated()), id: \.element) { i, c in
                    if i > 0 { Divider() }
                    Button { if let r = Rates.rate(from, c) { text = Money.input((v * r * 100).rounded() / 100) }; from = c } label: {
                        HStack { VStack(alignment: .leading, spacing: 0) { Text(c).font(.subheadline.weight(.semibold)); Text(name(c)).font(.caption).foregroundStyle(DS.mut) }; Spacer(); Text(Rates.rate(from, c).map { Money.text((v * $0 * 100).rounded() / 100, c) } ?? "").font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText()) }.frame(minHeight: 46).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityHint(L("Считать от этой валюты"))
                }
            }
            .padding(.horizontal, 13).card().animation(DS.quick, value: from)
            Text(L("Курсы от \(DocDate.text(DayText.text(t.time, tz: .current))), работают без интернета. Банк посчитает немного иначе.")).font(.caption).foregroundStyle(DS.mut)
            Link("Rates By Exchange Rate API", destination: URL(string: "https://www.exchangerate-api.com")!).font(.caption2).foregroundStyle(DS.mut)
        } else { Text(L("Курсы загрузятся при первом подключении к интернету.")).foregroundStyle(DS.mut) }
    }
    private var all: [String] { Rates.saved.map { $0.rates.keys.sorted() } ?? Money.popular }
    private var list: [String] {
        var r = [store.trip?.currency, store.world.home?.code.flatMap { Facts.all[$0]?.c }].compactMap { $0 } + ["EUR", "USD", "RON", "GBP", "MDL", "UAH", "HUF", "TRY", "CHF"]
        var seen = Set<String>(); r = r.filter { $0 != from && seen.insert($0).inserted }
        return Array(r.prefix(8))
    }
    private func name(_ c: String) -> String { Lang.locale.localizedString(forCurrencyCode: c) ?? c }
}

private struct TipsKit: View {
    @Environment(Store.self) private var store
    @State private var code: String?
    @State private var bill = ""
    @State private var tip = 10.0
    @State private var people = 2
    var body: some View {
        let h = Tips.habit(code), v = Money.parse(bill) ?? 0, cur = code.flatMap { Facts.all[$0]?.c } ?? store.trip?.currency ?? "EUR"
        Menu { Picker("", selection: $code) { ForEach(Atlas.countries.map(\.i).filter { Facts.all[$0] != nil }.sorted { Atlas.name($0) < Atlas.name($1) }, id: \.self) { Text("\(Atlas.flag($0)) \(Atlas.name($0))").tag(String?.some($0)) } } } label: {
            HStack { Text(code.map { "\(Atlas.flag($0)) \(Atlas.name($0))" } ?? L("Страна")).font(.subheadline.weight(.semibold)); Spacer(); Text(h.high == 0 ? L("не принято") : h.low == 0 ? L("до \(h.high)%") : "\(h.low)–\(h.high)%").font(.headline).foregroundStyle(DS.ink); Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(DS.mut) }.padding(.horizontal, 13).frame(minHeight: 46).card()
        }
        .onAppear { if code == nil { code = store.trip?.code ?? store.world.home?.code; tip = Double((Tips.habit(code).low + Tips.habit(code).high) / 2) } }
        .onChange(of: code) { tip = Double((Tips.habit(code).low + Tips.habit(code).high) / 2) }
        Text(h.note).font(.footnote).foregroundStyle(DS.mut)
        VStack(spacing: 0) {
            HStack { Text(L("Счёт")); Spacer(); TextField("0", text: $bill).keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.headline); Text(Money.sign(cur)).foregroundStyle(DS.mut) }.frame(minHeight: 44)
            Divider()
            HStack(spacing: 12) { Text(L("Чаевые")); Slider(value: $tip, in: 0...30, step: 1); Text("\(Int(tip))%").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 40, alignment: .trailing) }.frame(minHeight: 44)
            Divider()
            Stepper(value: $people, in: 1...30) { HStack { Text(L("Человек")); Spacer(); Text("\(people)").font(.subheadline.weight(.semibold)) } }.frame(minHeight: 44)
        }
        .padding(.horizontal, 13).card()
        if v > 0 { HStack(spacing: 8) { fact(Money.text(Tips.each(v, tip: Int(tip), people: people), cur), L("с человека")); fact(Money.text((v * tip).rounded() / 100, cur), L("чаевые")); fact(Money.text((v * (100 + tip)).rounded() / 100, cur), L("всего")) } }
        Text(L("Это обычаи, а не правила. Если в счёте уже есть service, coperto или bacșiș, добавлять не нужно.")).font(.caption).foregroundStyle(DS.mut)
    }
}
