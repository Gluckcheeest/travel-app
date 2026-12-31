import SwiftUI

struct SkyIcon: View {
    var sky: Sky
    var body: some View {
        Image(systemName: sky.icon).symbolVariant(.fill).symbolRenderingMode(.palette)
            .foregroundStyle(sun ? Color.tint(0xE08A00) : Color.tint(0x7E93AD), sky.icon.contains("sun") ? Color.tint(0xE08A00) : Color.tint(0x2F86DE), Color.tint(0x2F86DE))
            .accessibilityHidden(true)
    }
    private var sun: Bool { sky.icon.hasPrefix("sun") }
}

struct WeatherCard: View {
    var trip: Trip
    var day: Int
    /// Минута, с которой считать места: на «Сейчас» прошедшие уже не важны.
    var after = 0
    @Environment(Store.self) private var store
    @Environment(WeatherStore.self) private var weather

    var body: some View {
        if trip.undated { EmptyView() } else if let s = weather.sky(trip, day: day) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 12) {
                    SkyIcon(sky: s).font(.title3).frame(width: 36, height: 36).background(DS.fill, in: .rect(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) { Text(s.range).font(.subheadline.bold()).monospacedDigit(); if let r = s.drops { Label(r, systemImage: "drop.fill").labelStyle(.titleAndIcon).font(.caption.weight(.semibold)).foregroundStyle(Color.tint(0x1669C0)).monospacedDigit().accessibilityLabel(L("Осадки: \(r)")) } }
                        Text(trip.many ? "\(trip.town(day)): \(s.text.lowercased())" : s.text).font(.caption).foregroundStyle(DS.mut)
                    }
                    Spacer(minLength: 0)
                    source
                }
                if let t = s.tip(trip.items(day), after: after) { Label(t, systemImage: "umbrella.fill").font(.caption.weight(.semibold)).foregroundStyle(DS.ink) }
            }
            .padding(.horizontal, 12).padding(.vertical, 10).card()
        } else {
            switch SkyRange.of(trip.dateText(ofDay: day), today: DayText.text(store.now, tz: trip.timeZone)) {
            case .past: EmptyView()
            case .tooEarly(let n): note(L("Прогноз погоды появится через \(Fmt.plural(n, L("день"), L("дня"), L("дней")))"))
            case .ready:
                if weather.failed {
                    HStack {
                        note(L("Прогноз погоды не загрузился"))
                        Spacer()
                        Button(L("Повторить")) { Task { await weather.load(trip, now: store.now, force: true) } }.font(.caption.bold()).frame(minHeight: 44)
                    }
                }
            }
        }
    }
    /// Чей прогноз: так просят оба источника.
    @ViewBuilder private var source: some View {
        if weather.met(trip, day: day) {
            Link(destination: URL(string: "https://www.met.no/en/free-meteorological-data")!) {
                VStack(alignment: .trailing, spacing: 1) { Text("MET Norway"); Text("CC BY 4.0").underline() }.font(.caption2).foregroundStyle(DS.mut).contentShape(Rectangle().inset(by: -8))
            }
        } else {
            Link(destination: weather.legal) {
                VStack(alignment: .trailing, spacing: 1) {
                    if let m = weather.mark { AsyncImage(url: m) { $0.resizable().scaledToFit() } placeholder: { Text("Apple Weather") }.frame(height: 11) } else { Text("Apple Weather") }
                    Text(L("Источники данных")).underline()
                }
                .font(.caption2).foregroundStyle(DS.mut).contentShape(Rectangle().inset(by: -8))
            }
        }
    }
    private func note(_ s: String) -> some View { Label(s, systemImage: "cloud.sun").font(.caption).foregroundStyle(DS.mut) }
}
