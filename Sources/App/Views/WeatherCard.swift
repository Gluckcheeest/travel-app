import SwiftUI

struct SkyIcon: View {
    var sky: Sky
    var body: some View {
        Image(systemName: sky.icon).symbolVariant(.fill).symbolRenderingMode(.palette)
            .foregroundStyle(sun ? Color(hex: 0xE08A00) : Color(hex: 0x7E93AD), sky.icon.contains("sun") ? Color(hex: 0xE08A00) : Color(hex: 0x2F86DE), Color(hex: 0x2F86DE))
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
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    SkyIcon(sky: s).font(.title2).frame(width: 46, height: 46).background(Color(hex: 0xE9F3FD), in: .rect(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.range).font(.headline).monospacedDigit()
                        Text(s.text).font(.footnote).foregroundStyle(DS.mut)
                    }
                    Spacer(minLength: 0)
                    if s.rain >= 10 { Label("\(s.rain)%", systemImage: "drop.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color(hex: 0x1669C0)).monospacedDigit().accessibilityLabel(L("Вероятность осадков \(s.rain) процентов")) }
                }
                if let t = s.tip(trip.items(day), after: after) { Label(t, systemImage: "umbrella.fill").font(.footnote.weight(.semibold)).foregroundStyle(Color(hex: 0x155FB3)) }
                Link(destination: weather.legal) {
                    HStack(spacing: 5) {
                        if let m = weather.mark { AsyncImage(url: m) { $0.resizable().scaledToFit() } placeholder: { Text("Apple Weather") }.frame(height: 11) } else { Text("Apple Weather") }
                        Text(L("Источники данных")).underline()
                    }
                    .font(.caption2).foregroundStyle(DS.mut).frame(minHeight: 24).contentShape(.rect)
                }
            }
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 8).card()
        } else {
            switch SkyRange.of(trip.dateText(ofDay: day), today: DayText.text(store.now, tz: trip.timeZone)) {
            case .past: EmptyView()
            case .tooEarly(let n): note(L("Прогноз погоды появится через \(Fmt.plural(n, L("день"), L("дня"), L("дней")))"))
            case .ready:
                if weather.failed {
                    HStack {
                        note(L("Прогноз погоды не загрузился"))
                        Spacer()
                        Button(L("Повторить")) { Task { await weather.load(trip, now: store.now, force: true) } }.font(.footnote.bold()).frame(minHeight: 44)
                    }
                }
            }
        }
    }
    private func note(_ s: String) -> some View { Label(s, systemImage: "cloud.sun").font(.footnote).foregroundStyle(DS.mut) }
}
