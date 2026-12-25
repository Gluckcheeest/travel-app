import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TravelWidgets: WidgetBundle { var body: some Widget { NowWidget(); TripLive() } }

struct Entry: TimelineEntry { var date: Date; var glance: Glance? }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, glance: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now, glance: Glance.load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let g = Glance.load()
        completion(Timeline(entries: (g?.moments(from: .now) ?? [.now]).prefix(60).map { Entry(date: $0, glance: g) }, policy: .after(.now.addingTimeInterval(6 * 3600))))
    }
}

private let deep = LinearGradient(colors: [Color(red: 0.09, green: 0.41, blue: 0.75), Color(red: 0.09, green: 0.44, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "now", provider: Provider()) { WidgetScreen(entry: $0).environment(\.locale, Lang.locale) }
            .configurationDisplayName(L("Сейчас в поездке")).description(L("Куда дальше и когда выходить"))
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct WidgetScreen: View {
    var entry: Entry
    @Environment(\.widgetFamily) private var family

    private struct Line { var icon: String; var top: String; var name: String; var until: Date?; var place: String }
    private var line: Line {
        guard let g = entry.glance else { return Line(icon: "suitcase.rolling.fill", top: L("Поездка"), name: L("Открой приложение"), until: nil, place: "") }
        switch g.state(at: entry.date) {
        case .before(let d): return Line(icon: "suitcase.rolling.fill", top: L("До поездки"), name: g.trip, until: d, place: g.trip)
        case .go(let s): return Line(icon: s.icon, top: L("Пора выходить"), name: s.name, until: s.start, place: g.time(s.start))
        case .wait(let s): return Line(icon: s.icon, top: L("Выходи через"), name: s.name, until: s.leave, place: g.time(s.start))
        case .stay(let c, let n):
            if let n { return Line(icon: n.icon, top: L("Выходи через"), name: n.name, until: n.leave, place: g.time(n.start)) }
            return Line(icon: c.icon, top: L("Ты здесь до \(g.time(c.end))"), name: c.name, until: nil, place: "")
        case .done: return Line(icon: "moon.stars.fill", top: g.trip, name: L("На сегодня всё"), until: nil, place: "")
        }
    }

    var body: some View {
        let l = line
        Group {
            switch family {
            case .accessoryInline: Label(l.place.isEmpty ? l.name : "\(l.place) \(l.name)", systemImage: l.icon)
            case .accessoryCircular:
                ZStack { AccessoryWidgetBackground(); VStack(spacing: 1) { Image(systemName: l.icon).font(.caption); if let u = l.until { Text(u, style: .relative).font(.system(size: 11, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.6) } } }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) { HStack(spacing: 4) { Image(systemName: l.icon); Text(l.top) }.font(.caption2); Text(l.name).font(.headline).lineLimit(1); if let u = l.until { Text(u, style: .relative).font(.caption.weight(.semibold)).monospacedDigit() } }.frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                HStack(spacing: 16) {
                    big(l)
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach((entry.glance?.stops ?? []).filter { $0.end > entry.date }.prefix(4)) { s in HStack(spacing: 7) { Text(entry.glance!.time(s.start)).font(.caption.weight(.bold)).monospacedDigit(); Text(s.name).font(.caption).lineLimit(1) } }
                        Spacer(minLength: 0)
                        if let m = entry.glance?.money { Label(m, systemImage: "creditcard.fill").font(.caption.weight(.semibold)).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(.white)
            default: big(l).foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) { if family == .systemSmall || family == .systemMedium { deep } }
    }

    private func big(_ l: Line) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: l.icon).font(.headline).frame(width: 34, height: 34).background(.white.opacity(0.2), in: .circle)
            Spacer(minLength: 0)
            Text(l.top).font(.caption)
            if let u = l.until { Text(u, style: .relative).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6) }
            Text(l.name).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TripLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivity.self) { c in
            let s = c.state.stop
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: s.icon).font(.title3.weight(.semibold)).frame(width: 46, height: 46).background(.white.opacity(0.2), in: .circle)
                    VStack(alignment: .leading, spacing: 1) { Text(s.name).font(.headline).lineLimit(1); Text("\(c.state.time), \(s.leg)").font(.subheadline).opacity(0.9).lineLimit(1) }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) { Text(c.isStale ? L("Открой") : L("Выходи")).font(.caption); if !c.isStale { Text(timerInterval: Date()...max(Date().addingTimeInterval(1), s.leave), countsDown: true).font(.title2.bold()).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 84) } else { Text("план").font(.headline) } }
                }
                ProgressView(timerInterval: s.leave.addingTimeInterval(-3600)...s.leave, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.tint(.white)
                if let t = c.state.then { Text(L("Потом: \(t)")).font(.caption).opacity(0.9).lineLimit(1) }
            }
            .foregroundStyle(.white).padding(16).activityBackgroundTint(Color(red: 0.09, green: 0.36, blue: 0.62)).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { c in
            let s = c.state.stop
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: s.icon).font(.title2).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { Text(timerInterval: Date()...max(Date().addingTimeInterval(1), s.leave), countsDown: true).font(.title3.bold()).monospacedDigit().frame(width: 76) }
                DynamicIslandExpandedRegion(.center) { Text(s.name).font(.headline).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) { Text("\(c.state.time), \(s.leg)").font(.subheadline) }
            } compactLeading: { Image(systemName: s.icon) } compactTrailing: { Text(timerInterval: Date()...max(Date().addingTimeInterval(1), s.leave), countsDown: true).monospacedDigit().frame(width: 48) } minimal: { Image(systemName: s.icon) }
        }
    }
}
