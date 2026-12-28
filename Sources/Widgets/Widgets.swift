import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TravelWidgets: WidgetBundle { var body: some Widget { NowWidget(); WaitWidget(); LimitsWidget(); SealsWidget(); TripLive() } }

struct Entry: TimelineEntry { var date: Date; var glance: Glance? }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, glance: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now, glance: Glance.load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let g = Glance.load()
        completion(Timeline(entries: (g?.moments(from: .now) ?? [.now]).prefix(60).map { Entry(date: $0, glance: g) }, policy: .after(.now.addingTimeInterval(6 * 3600))))
    }
}

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "now", provider: Provider()) { WidgetScreen(entry: $0).environment(\.locale, Lang.locale) }
            .configurationDisplayName(L("Сейчас в поездке")).description(L("Куда дальше и когда выходить"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct WidgetScreen: View {
    var entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let cue = Cue(entry.glance, at: entry.date)
        Group {
            switch family {
            case .accessoryInline: Label("\(cue.big) \(cue.name)", systemImage: cue.icon)
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) { Image(systemName: cue.icon).font(.system(size: 13, weight: .semibold)).widgetAccentable(); Text(cue.big).font(.face(14, .bold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5) }.padding(5)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) { Image(systemName: cue.icon).widgetAccentable(); Text("\(cue.label) \(cue.big)").lineLimit(1).minimumScaleFactor(0.8) }.font(.footnote.weight(.semibold))
                    Text(cue.name).font(.headline).lineLimit(1)
                    Left(cue: cue, now: entry.date).font(.footnote)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium: BoardView(size: .medium, glance: entry.glance, now: entry.date)
            case .systemLarge: BoardView(size: .large, glance: entry.glance, now: entry.date)
            default: BoardView(size: .small, glance: entry.glance, now: entry.date)
            }
        }
        .containerBackground(for: .widget) { Tone.card }
        .widgetURL(BoardView.link(entry.glance == nil ? "now" : "plan"))
    }
}

struct TripLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivity.self) { c in
            LiveView(state: c.state, stale: c.isStale).padding(16).activityBackgroundTint(Tone.night).activitySystemActionForegroundColor(.white).widgetURL(BoardView.link("now"))
        } dynamicIsland: { c in
            let s = c.state.stop, now = Date(), to = now >= s.leave ? s.start : s.leave
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: s.icon).font(.title3.weight(.semibold)).foregroundStyle(Tone.glow).frame(width: 44, height: 44).background(.white.opacity(0.12), in: .circle).padding(.leading, 2) }
                DynamicIslandExpandedRegion(.trailing) { left(now, to).font(.face(22, .semibold)).frame(width: 84, height: 44, alignment: .trailing) }
                DynamicIslandExpandedRegion(.center) { VStack(alignment: .leading, spacing: 0) { Text(s.name).font(.headline).lineLimit(1); Text(c.state.time + (s.leg.isEmpty ? "" : ", " + s.leg)).font(.footnote).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }.frame(maxWidth: .infinity, alignment: .leading) }
                DynamicIslandExpandedRegion(.bottom) { if let t = c.state.then { Text(L("Потом: \(t)")).font(.footnote).foregroundStyle(.white.opacity(0.7)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6) } }
            } compactLeading: { Image(systemName: s.icon).foregroundStyle(Tone.glow) } compactTrailing: { left(now, to).font(.face(14, .semibold)).frame(width: 50) } minimal: { Image(systemName: s.icon).foregroundStyle(Tone.glow) }
            .keylineTint(Tone.glow).widgetURL(BoardView.link("now"))
        }
    }
    @ViewBuilder private func left(_ now: Date, _ to: Date) -> some View {
        if to > now { Text(timerInterval: now...to, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing) } else { Image(systemName: "checkmark") }
    }
}
