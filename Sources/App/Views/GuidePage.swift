import SwiftUI

struct GuidePage: View {
    var trip: Trip
    @Environment(Store.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(WeatherStore.self) private var weather
    @State private var chat: [Line] = []
    @State private var text = ""
    private struct Line: Identifiable { let id = UUID(); var me: Bool; var text: String; var answer: Answer? }
    private let ideas = [L("Что дальше?"), L("Где встретить закат?"), L("Что поесть рядом?"), L("Сколько могу потратить?"), L("Какая погода?"), L("Что завтра?")]

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { r in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(spacing: 10) {
                            Circle().fill(RadialGradient(colors: [DS.sun, Color(hex: 0xF0803A), Color(hex: 0xC02860)], center: .init(x: 0.35, y: 0.3), startRadius: 2, endRadius: 62)).frame(width: 56, height: 56).shadow(color: Color(hex: 0xF0803A).opacity(0.45), radius: 18, y: 8)
                            Text(L("Куда идём дальше?")).title()
                            Text(L("Отвечаю по твоему плану, погоде и бюджету. Без интернет-догадок.")).font(.caption).foregroundStyle(DS.mut).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 34).padding(.bottom, 10)
                        ForEach(chat) { m in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(m.text)
                                if let a = m.answer, let b = a.button { Button(b) { act(a.action) }.font(.footnote.bold()).foregroundStyle(DS.ink).padding(.horizontal, 16).frame(minHeight: 34).background(.white, in: .capsule).buttonStyle(Press()) }
                            }
                            .foregroundStyle(m.me ? .white : DS.ink).padding(14).background(m.me ? DS.blue : DS.fill, in: .rect(cornerRadius: 16))
                            .frame(maxWidth: .infinity, alignment: m.me ? .trailing : .leading).padding(m.me ? .leading : .trailing, 40).id(m.id)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 12)
                }
                .onChange(of: chat.count) { if let l = chat.last { withAnimation { r.scrollTo(l.id, anchor: .bottom) } } }
            }
            ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(ideas, id: \.self) { i in Chip(title: i, on: false) { ask(i) } } }.padding(.horizontal, 16) }.scrollIndicators(.hidden)
            HStack(spacing: 8) {
                TextField(L("Спроси про поездку"), text: $text).submitLabel(.send).onSubmit { ask(text) }.padding(.horizontal, 16).frame(minHeight: 42).background(DS.fill, in: .capsule)
                Button { ask(text) } label: { Image(systemName: "arrow.up").font(.subheadline.bold()).foregroundStyle(DS.onSolid).frame(width: 42, height: 42).background(DS.solid, in: .circle) }.buttonStyle(Press()).accessibilityLabel(L("Отправить"))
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
