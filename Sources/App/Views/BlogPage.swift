import SwiftUI

struct BlogPage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @State private var after = false
    @State private var text = ""

    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(L("Режим блогера")).title()
            Segments([(false, L("Съёмка")), (true, L("После поездки"))], $after.animation(DS.move))
            if after { result } else { shoot }
        }
        .onAppear {
            if case .after = trip.phase(at: store.now) { after = true }
            #if DEBUG
            if UserDefaults.standard.string(forKey: "shot") == "blogafter" { after = true }
            #endif
        }
    }

    @ViewBuilder private var shoot: some View {
        let d = min(ui.day, trip.days.count - 1)
        if trip.undated { Note(text: L("Выбери даты поездки, и здесь появится лучший свет на каждый день.")) } else if let s = Sun(trip.center(d), day: trip.date(ofDay: d), tz: trip.zone(d)) {
            light(s, d)
            let views = trip.places.filter { $0.kind == .view || $0.kind == .nature }.sorted { ($0.kind == .view ? 0 : 1) < ($1.kind == .view ? 0 : 1) }
            Head(L("Где встретить закат"))
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(views.prefix(6)) { p in
                        Button { ui.page = .place(p.id, day: nil, stop: nil) } label: {
                            PlacePicture(place: p, size: 500).frame(width: 156, height: 128)
                                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .center, endPoint: .bottom) }
                                .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 1) { Text(p.name).font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading); Text((p.closes.map { $0 < s.set } ?? false) ? L("Закроется в \(Fmt.time(p.closes!))") : L("Приходи к \(Fmt.time(Planner.up5(max(0, s.golden - 15))))")).font(.caption2).opacity(0.85) }.foregroundStyle(.white).padding(11) }
                                .clipShape(.rect(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(Press())
                    }
                    Button { ui.searchText = L("Смотровая площадка"); ui.page = .add } label: {
                        VStack(spacing: 8) { Image(systemName: "binoculars.fill").font(.title3); Text(L("Найти точку")).font(.footnote.weight(.semibold)) }.foregroundStyle(DS.ink).frame(width: views.isEmpty ? 240 : 128, height: 128).card(22).contentShape(.rect)
                    }
                    .buttonStyle(Press())
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden).scrollClipDisabled().padding(.horizontal, -16)
        }
        shots
        Button { ui.page = .entry(nil) } label: { Row(icon: "mic.fill", title: L("Надиктовать в дневник"), sub: L("Мысли после съёмки, пока свежие"), hex: 0xB3213A) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 13).padding(.vertical, 5).card() }.buttonStyle(Press())
    }

    /// Свет дня одной полосой: утро, золотой час, синий час.
    private func light(_ s: Sun, _ d: Int) -> some View {
        let low = Double(s.rise - 60), high = Double(s.blue + 50), k: (Int) -> Double = { min(1, max(0, (Double($0) - low) / (high - low))) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Лучший свет, \(RuDate.long(trip.date(ofDay: d), trip.timeZone))")).font(.footnote).opacity(0.85)
                    Text("\(Fmt.time(s.golden)) – \(Fmt.time(s.set))").font(.face(33, .bold)).tracking(-1).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 6)
                VStack(spacing: 2) {
                    Image(systemName: "location.north.fill").font(.body.weight(.bold)).rotationEffect(.degrees(Double(s.setAzimuth))).frame(width: 38, height: 38).background(.white.opacity(0.18), in: .circle)
                    Text(Sun.side(s.setAzimuth)).font(.caption2.weight(.medium)).lineLimit(1)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(L("Солнце сядет на \(Sun.side(s.setAzimuth)), \(s.setAzimuth)°"))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(stops: [.init(color: Color(hex: 0x2A3170), location: 0), .init(color: Color(hex: 0xF0906A), location: k(s.rise)), .init(color: Color(hex: 0xFFCF6B), location: k((s.rise + s.goldenEnd) / 2)), .init(color: Color(hex: 0x9AD3F5), location: k(s.goldenEnd + 40)), .init(color: Color(hex: 0x9AD3F5), location: k(s.golden - 40)), .init(color: Color(hex: 0xFFCF6B), location: k((s.golden + s.set) / 2)), .init(color: Color(hex: 0xEE6A45), location: k(s.set)), .init(color: Color(hex: 0x34408F), location: k(s.blue)), .init(color: Color(hex: 0x1A2757), location: 1)], startPoint: .leading, endPoint: .trailing)).frame(height: 14)
                    Capsule().strokeBorder(.white, lineWidth: 2.5).frame(width: max(18, g.size.width * (k(s.set) - k(s.golden))), height: 20).offset(x: g.size.width * k(s.golden))
                }
                .frame(height: 20)
            }
            .frame(height: 20).accessibilityHidden(true)
            HStack(alignment: .top) {
                part(L("Утром"), "\(Fmt.time(s.rise)) – \(Fmt.time(s.goldenEnd))", .leading); Spacer()
                part(L("Золотой"), "\(Fmt.time(s.golden)) – \(Fmt.time(s.set))", .center); Spacer()
                part(L("Синий"), "\(Fmt.time(s.set)) – \(Fmt.time(s.blue))", .trailing)
            }
        }
        .foregroundStyle(.white).padding(16).background(LinearGradient(colors: [Color(hex: 0xC4502C), Color(hex: 0x7D2F5E)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 26, style: .continuous))
    }
    private func part(_ t: String, _ v: String, _ a: HorizontalAlignment) -> some View { VStack(alignment: a, spacing: 0) { Text(t).font(.caption2).opacity(0.8); Text(v).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1) } }

    /// Кадры списком, свой добавляется последней строкой.
    private var shots: some View {
        let done = trip.shots.filter(\.done).count
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) { Head(L("Что снять")); Spacer(); if !trip.shots.isEmpty { Text(L("\(done) из \(trip.shots.count)")).font(.footnote.weight(.semibold)).foregroundStyle(DS.mut).monospacedDigit().contentTransition(.numericText()) } }
            VStack(spacing: 0) {
                if trip.shots.isEmpty {
                    Button { withAnimation(DS.move) { store.change(L("Кадры добавлены")) { $0.shots = ShotIdeas.make($0) } } } label: { Row(icon: "wand.and.stars", title: L("Составить по плану"), sub: L("Идеи кадров для каждого места"), hex: 0xC02860) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.vertical, 4) }.buttonStyle(Press())
                    Divider().padding(.leading, 45)
                }
                ForEach(trip.shots) { s in
                    Button { withAnimation(DS.quick) { store.change(nil) { t in if let i = t.shots.firstIndex(where: { $0.id == s.id }) { t.shots[i].done.toggle() } } } } label: {
                        HStack(spacing: 11) {
                            Check(on: s.done)
                            VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.subheadline.weight(.medium)).strikethrough(s.done).multilineTextAlignment(.leading); if let p = s.placeID.flatMap(trip.place) { Text(p.name).font(.caption).foregroundStyle(DS.mut).lineLimit(1) } }.opacity(s.done ? 0.5 : 1)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(DS.ink).padding(.vertical, 8).frame(minHeight: 46).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(s.done ? .isSelected : [])
                    .contextMenu { Button(role: .destructive) { store.change(L("Кадр убран")) { $0.shots.removeAll { $0.id == s.id } } } label: { Label(L("Убрать"), systemImage: "trash") } }
                    Divider().padding(.leading, 35)
                }
                HStack(spacing: 11) {
                    // Плюс открывает клавиатуру, а с текстом добавляет кадр.
                    Button { if text.trimmingCharacters(in: .whitespaces).isEmpty { typing = true } else { add() } } label: { Image(systemName: "plus").font(.footnote.bold()).foregroundStyle(text.isEmpty ? DS.ink : DS.onSolid).frame(width: 34, height: 34).background(text.isEmpty ? DS.fill : DS.solid, in: .circle).contentShape(Rectangle().inset(by: -6)) }.buttonStyle(Press()).accessibilityLabel(L("Добавить кадр"))
                    TextField(L("Свой кадр"), text: $text).focused($typing).submitLabel(.done).onSubmit(add)
                }
                .frame(minHeight: 52)
            }
            .padding(.horizontal, 13).card(24)
        }
    }

    @ViewBuilder private var result: some View {
        Button { ui.page = .film("trip/\(trip.id)") } label: {
            Backdrop(trip: trip, colors: [Color(hex: 0xC4502C), Color(hex: 0x7D2F5E)]).frame(height: 132)
                .overlay(alignment: .bottomLeading) { VStack(alignment: .leading, spacing: 1) { Text(L("Фильм поездки")).font(.title3.weight(.bold)); Text(L("Перелёт, дорога каждого дня и твои снимки")).font(.caption).opacity(0.85) }.foregroundStyle(.white).padding(14) }
                .overlay(alignment: .topTrailing) { Image(systemName: "play.fill").font(.body).foregroundStyle(.white).frame(width: 42, height: 42).background(.black.opacity(0.4), in: .circle).padding(12) }
                .clipShape(.rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(Press())
        Head(L("Тексты для ролика"))
        VStack(spacing: 0) {
            let s = Story.script(trip)
            sheet("list.number", L("Сценарий"), L("\(s.count) сцен, \(s.last?.0 ?? "0:00")"), s.map { "\($0.0)  \($0.1)" }.joined(separator: "\n"))
            Divider().padding(.leading, 45)
            sheet("text.alignleft", L("Описание"), L("Под видео: маршрут по дням"), Story.description(trip))
            Divider().padding(.leading, 45)
            let n = trip.places.filter { $0.kind != .move && $0.kind != .stay }.count
            sheet("mappin.and.ellipse", L("Места для подписчиков"), L("\(Fmt.plural(n, L("место"), L("места"), L("мест"))) со ссылками на карты"), Story.places(trip), shown: trip.places.filter { $0.kind != .move && $0.kind != .stay }.map(\.name).joined(separator: "\n"))
        }
        .padding(.horizontal, 13).padding(.vertical, 2).card(24)
        Button { ui.page = .card("trip/\(trip.id)") } label: { Row(icon: "envelope.fill", title: L("Открытка"), sub: L("Картинка для поста или истории"), hex: 0x9A2C8F) { Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(DS.mut) }.padding(.horizontal, 13).padding(.vertical, 5).card() }.buttonStyle(Press())
    }

    @State private var open: String?
    @State private var copied: String?
    /// Текст строкой: нажал, раскрылся. Копирование и отправка рядом.
    private func sheet(_ icon: String, _ title: String, _ sub: String, _ s: String, shown: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Button { withAnimation(DS.move) { open = open == title ? nil : title } } label: { Row(icon: icon, title: title, sub: sub, hex: 0xC02860) { Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(DS.mut).rotationEffect(.degrees(open == title ? 180 : 0)) } }.buttonStyle(Press())
                Button { UIPasteboard.general.string = s; withAnimation(DS.quick) { copied = title } } label: { Image(systemName: copied == title ? "checkmark" : "doc.on.doc").font(.footnote.weight(.semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 38, height: 44).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(L("Копировать: \(title)"))
                ShareLink(item: s) { Image(systemName: "square.and.arrow.up").font(.footnote.weight(.semibold)).frame(width: 34, height: 44).contentShape(.rect) }.accessibilityLabel(L("Отправить: \(title)"))
            }
            .foregroundStyle(DS.ink)
            if open == title { Text(shown ?? s).font(.footnote).lineSpacing(3).foregroundStyle(DS.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 45).padding(.bottom, 10).textSelection(.enabled).transition(.opacity) }
        }
        .padding(.vertical, 4).clipped().sensoryFeedback(.success, trigger: copied) { _, n in n == title }
    }
    private func add() { let s = text.trimmingCharacters(in: .whitespaces); guard !s.isEmpty else { return }; withAnimation(DS.move) { store.change(nil) { $0.shots.append(Shot(title: s)) } }; text = ""; typing = true }
}
