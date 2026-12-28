import SwiftUI

/// Виджеты на своей поездке: как они выглядят сейчас и как их поставить.
struct WidgetsPage: View {
    @Environment(Store.self) private var store
    @State private var live = Outside.liveOn
    @State private var brief: Brief?

    var body: some View {
        let g = store.trip.flatMap { $0.undated ? nil : Outside.glance($0, now: store.now) }
        ScrollViewReader { roll in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Виджеты и часы")).title()
                    HStack(spacing: 12) { frame(.small, g); steps }.rise()
                    frame(.medium, g).rise(1)
                    Text(L("Значок чека и плюс в виджете сразу открывают новую трату.")).font(.caption).foregroundStyle(DS.mut).padding(.horizontal, 4)
                    Head(L("Ещё виджеты"))
                    if let brief {
                        HStack(spacing: 12) {
                            tile { WaitBoard(brief: brief, now: store.now, wide: false) }
                            tile { LimitsBoard(brief: brief, now: store.now, wide: false) }
                        }
                        .rise(2)
                        SealsBoard(brief: brief, wide: true).padding(16).frame(maxWidth: .infinity).frame(height: 158).background(SealsBoard.paper, in: .rect(cornerRadius: 24, style: .continuous)).allowsHitTesting(false).environment(\.dynamicTypeSize, .large).rise(3)
                    }
                    Head(L("Экран блокировки"))
                    VStack(alignment: .leading, spacing: 10) {
                        if let c = sample(g) { LiveView(state: c, now: store.now).padding(16).background(Tone.night, in: .rect(cornerRadius: 24, style: .continuous)) }
                        Toggle(isOn: $live) { Row(icon: "lock.iphone", title: L("Показывать в день поездки"), sub: L("Куда идти и сколько осталось до выхода")) }.padding(.horizontal, 13).padding(.vertical, 5).card()
                    }
                    .rise(2)
                    Head(L("Весь день"))
                    frame(.large, g).rise(3).id("large")
                }
                .foregroundStyle(DS.ink).padding(.horizontal, 16).page()
            }
            .onAppear {
                brief = Outside.brief(store)
                #if DEBUG
                if UserDefaults.standard.string(forKey: "shot") == "widgets2" { Task { @MainActor in try? await Task.sleep(for: .seconds(1)); roll.scrollTo("large", anchor: .bottom) } }
                #endif
            }
        }
        .onChange(of: live) { Outside.liveOn = live; Outside.shared.push(store.trip, now: store.now) }
    }

    private func frame(_ s: BoardView.Size, _ g: Glance?) -> some View {
        BoardView(size: s, glance: g, now: store.now).padding(16)
            .frame(maxWidth: s == .small ? 158 : .infinity).frame(height: s == .large ? 354 : 158)
            .background(Tone.card, in: .rect(cornerRadius: 24, style: .continuous)).allowsHitTesting(false).environment(\.dynamicTypeSize, .large)
    }
    private func tile<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        v().padding(16).frame(maxWidth: .infinity).frame(height: 158).background(Tone.card, in: .rect(cornerRadius: 24, style: .continuous)).allowsHitTesting(false).environment(\.dynamicTypeSize, .large)
    }
    private var steps: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array([L("Удержи пустое место на экране «Домой»"), L("Нажми «Изменить», потом «Добавить виджет»"), L("Найди Daleko и выбери размер")].enumerated()), id: \.offset) { i, t in
                HStack(alignment: .top, spacing: 8) { Text("\(i + 1)").font(.caption.weight(.bold)).foregroundStyle(DS.accent).frame(width: 12); Text(t).font(.caption).foregroundStyle(DS.ink).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func sample(_ g: Glance?) -> TripActivity.ContentState? {
        guard let g, let i = g.stops.firstIndex(where: { $0.start > store.now }) else { return nil }
        let n = g.stops.indices.contains(i + 1) ? g.stops[i + 1] : nil
        return .init(stop: g.stops[i], then: n.map { "\(g.time($0.start)) \($0.name)" }, time: g.time(g.stops[i].start))
    }
}
