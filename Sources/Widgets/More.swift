import SwiftUI
import WidgetKit

struct BriefEntry: TimelineEntry { var date: Date; var brief: Brief? }

struct BriefProvider: TimelineProvider {
    func placeholder(in context: Context) -> BriefEntry { BriefEntry(date: .now, brief: nil) }
    func getSnapshot(in context: Context, completion: @escaping (BriefEntry) -> Void) { completion(BriefEntry(date: .now, brief: Brief.load())) }
    /// Числа меняются в полночь, поэтому кадр на каждый день вперёд.
    func getTimeline(in context: Context, completion: @escaping (Timeline<BriefEntry>) -> Void) {
        let b = Brief.load(), c = Calendar.current, day = c.startOfDay(for: .now)
        let nights = (1...14).compactMap { c.date(byAdding: .day, value: $0, to: day) }
        completion(Timeline(entries: ([.now] + nights).map { BriefEntry(date: $0, brief: b) }, policy: .atEnd))
    }
}

struct SealsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "seals", provider: BriefProvider()) { SealsScreen(entry: $0).environment(\.locale, Lang.locale) }
            .configurationDisplayName(L("Штампы")).description(L("Последние страны на странице паспорта")).supportedFamilies([.systemSmall, .systemMedium])
    }
}
private struct SealsScreen: View {
    var entry: BriefEntry
    @Environment(\.widgetFamily) private var family
    var body: some View { SealsBoard(brief: entry.brief, wide: family == .systemMedium).containerBackground(for: .widget) { SealsBoard.paper }.widgetURL(BoardView.link("passport")) }
}

struct LimitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "limits", provider: BriefProvider()) { LimitsScreen(entry: $0).environment(\.locale, Lang.locale) }
            .configurationDisplayName(L("Дни по странам")).description(L("Сколько ещё можно остаться")).supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
private struct LimitsScreen: View {
    var entry: BriefEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let x = entry.brief?.limits.first, n = x.flatMap { entry.brief?.left($0, entry.date) } ?? 0
        Group {
            switch family {
            case .accessoryCircular: Gauge(value: Double(n), in: 0...Double(max(1, x?.total ?? 90))) { Image(systemName: "hourglass") } currentValueLabel: { Text(x == nil ? "–" : "\(n)") }.gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) { Image(systemName: "hourglass").widgetAccentable(); Text(x?.title ?? L("Дни по странам")).lineLimit(1) }.font(.footnote.weight(.semibold))
                    Text(x == nil ? L("Добавь срок") : L("Осталось: \(Cue.days(n))")).font(.headline).lineLimit(1)
                    if let l = x?.last, x?.inside == true { Text(L("до \(l)")).font(.footnote) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default: LimitsBoard(brief: entry.brief, now: entry.date, wide: family == .systemMedium)
            }
        }
        .containerBackground(for: .widget) { Tone.card }.widgetURL(BoardView.link("limits"))
    }
}

struct WaitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "wait", provider: BriefProvider()) { WaitScreen(entry: $0).environment(\.locale, Lang.locale) }
            .configurationDisplayName(L("До поездки")).description(L("Сколько дней осталось ждать")).supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
private struct WaitScreen: View {
    var entry: BriefEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let x = entry.brief?.next, n = entry.brief?.wait(entry.date) ?? 0, line = x == nil ? L("Куда дальше?") : n == 0 ? L("Пора!") : Cue.days(n)
        Group {
            switch family {
            case .accessoryInline: Label(x.map { "\($0.title): \(line)" } ?? line, systemImage: "airplane.departure")
            case .accessoryCircular: ZStack { AccessoryWidgetBackground(); VStack(spacing: 0) { Image(systemName: "airplane.departure").font(.system(size: 12, weight: .semibold)).widgetAccentable(); Text(x == nil ? "–" : "\(n)").font(.face(21, .bold)).minimumScaleFactor(0.5) } }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) { Image(systemName: "airplane.departure").widgetAccentable(); Text(L("До поездки")) }.font(.footnote.weight(.semibold))
                    Text(line).font(.headline).lineLimit(1); if let x { Text(x.title).font(.footnote).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default: WaitBoard(brief: entry.brief, now: entry.date, wide: family == .systemMedium)
            }
        }
        .containerBackground(for: .widget) { Tone.card }.widgetURL(BoardView.link("trips"))
    }
}
