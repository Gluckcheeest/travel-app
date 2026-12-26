import SwiftUI

struct GuidePage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(WeatherStore.self) private var weather
    @State private var chat: [Line] = []
    @State private var text = ""
    private struct Line: Identifiable { let id = UUID(); var me: Bool; var text: String; var answer: Answer? }
    private let ideas: [(String, String, UInt32)] = [(L("Что дальше?"), "location.north.fill", 0x1669C0), (L("Где встретить закат?"), "sunset.fill", 0xE8501F), (L("Что поесть рядом?"), "fork.knife", 0xA34A06), (L("Сколько могу потратить?"), "creditcard.fill", 0x16834F), (L("Какая погода?"), "cloud.sun.fill", 0x2F6BD8), (L("Что завтра?"), "calendar", 0x6A45C8)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { r in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Circle().fill(RadialGradient(colors: [Color(hex: 0xFFC2A3), Color(hex: 0xFF6B3D), Color(hex: 0xC43A10)], center: .init(x: 0.35, y: 0.3), startRadius: 2, endRadius: 62)).frame(width: 50, height: 50).shadow(color: Color(hex: 0xEB4E1F).opacity(0.3), radius: 12, y: 6).scaleEffect(chat.isEmpty ? 1 : 0.8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L("Куда идём дальше?")).font(.title2.bold()).tracking(-0.5)
                                Text(L("Отвечаю по твоему плану, погоде и бюджету. Без интернет-догадок.")).font(.footnote).foregroundStyle(DS.mut).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.trailing, 44).padding(.top, 24).padding(.bottom, 8)
                        if chat.isEmpty {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                                ForEach(ideas.indices, id: \.self) { i in
                                    Button { ask(ideas[i].0) } label: {
                                        VStack(alignment: .leading, spacing: 14) { Plate(icon: ideas[i].1, hex: ideas[i].2, size: 40); Text(ideas[i].0).font(.headline).foregroundStyle(DS.ink).multilineTextAlignment(.leading).lineLimit(2, reservesSpace: true) }
                                            .padding(14).frame(maxWidth: .infinity, alignment: .leading).card().contentShape(.rect)
                                    }
                                    .buttonStyle(Press()).accessibilityLabel(ideas[i].0).rise(i)
                                }
                            }
                        }
                        ForEach(chat) { m in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(m.text)
                                if let a = m.answer, let b = a.button { Button(b) { act(a.action) }.font(.footnote.bold()).foregroundStyle(DS.ink).padding(.horizontal, 16).frame(minHeight: 34).background(DS.card, in: .capsule).buttonStyle(Press()) }
                            }
                            .foregroundStyle(m.me ? DS.onSolid : DS.ink).padding(14).background(m.me ? DS.solid : DS.card, in: .rect(cornerRadius: 22, style: .continuous))
                            .frame(maxWidth: .infinity, alignment: m.me ? .trailing : .leading).padding(m.me ? .leading : .trailing, 40).id(m.id)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 12)
                }
                .onChange(of: chat.count) { if let l = chat.last { withAnimation { r.scrollTo(l.id, anchor: .bottom) } } }
            }
            if !chat.isEmpty { ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(ideas, id: \.0) { i in Chip(title: i.0, icon: i.1, on: false) { ask(i.0) } } }.padding(.horizontal, 16).padding(.vertical, 2) }.scrollIndicators(.hidden) }
            HStack(spacing: 8) {
                TextField(L("Спроси про поездку"), text: $text).submitLabel(.send).onSubmit { ask(text) }.padding(.horizontal, 18).frame(minHeight: 50).track(.capsule)
                Button { ask(text) } label: { Image(systemName: "arrow.up").font(.subheadline.bold()).foregroundStyle(DS.onSolid).frame(width: 50, height: 50).background(DS.solid, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Отправить"))
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    private func ask(_ q: String) {
        let s = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        text = ""
        let day: Int = if case .during(let d) = trip.phase(at: store.now) { d } else { 0 }
        let a = GuideBrain.answer(s, trip: trip, now: store.now, sky: weather.sky(trip, day: day)) ?? Answer(text: L("Этого я пока не умею. Спроси про план, погоду, закат, еду, деньги, въезд или вещи. Или поищу это на карте."), button: L("Искать «\(s.prefix(24))»"), action: .add(s))
        withAnimation(DS.move) { chat.append(Line(me: true, text: s)); chat.append(Line(me: false, text: a.text, answer: a)) }
    }
    private func act(_ a: Answer.Action) {
        switch a {
        case .none: break
        case .planB: ui.page = .tool(.planB)
        case .pet: ui.page = .tool(.pet)
        case .sos: ui.page = .tool(.sos)
        case .pack: ui.page = .tool(.pack)
        case .entry: ui.page = .tool(.entry)
        case .budget: if trip.budget == nil { ui.page = .budget } else { ui.page = nil; ui.segment = .money; ui.tab = .plan }
        case .add(let q): ui.searchText = q; ui.page = .add
        case .directions(let id): if let p = trip.place(id) { Directions.open(p, walk: false) }
        case .day(let d): ui.page = nil; ui.whole = false; ui.day = d; ui.segment = .plan; ui.tab = .plan
        }
    }
}
