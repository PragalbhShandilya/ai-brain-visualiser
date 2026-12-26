import SwiftUI
import WidgetKit

struct AIUsageEntry: TimelineEntry {
    let date: Date
    let snapshot: DesktopUsageSnapshot?
}

struct AIUsageProvider: TimelineProvider {
    private var groupID: String { Bundle.main.object(forInfoDictionaryKey:"UsageWidgetAppGroupID") as? String ?? "" }
    func placeholder(in context: Context) -> AIUsageEntry {
        AIUsageEntry(date:.now,snapshot:nil)
    }
    func getSnapshot(in context: Context, completion: @escaping (AIUsageEntry) -> Void) {
        completion(AIUsageEntry(date:.now,snapshot:DesktopUsageSnapshot.load(groupID:groupID)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AIUsageEntry>) -> Void) {
        let date = Date(), value = DesktopUsageSnapshot.load(groupID:groupID)
        var entries = [AIUsageEntry(date:date,snapshot:value)]
        // Schedule a non-live fallback even when a new timeline is delayed.
        if let value, value.isFresh(at:date) {
            entries.append(AIUsageEntry(date:value.expires,snapshot:value))
        }
        completion(Timeline(entries:entries,policy:.after(date.addingTimeInterval(15 * 60))))
    }
}

struct AIUsageWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: AIUsageEntry
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Image(systemName:"waveform.path.ecg")
                Text("LOCAL AI USAGE").font(.caption2.bold())
            }.foregroundStyle(.secondary)
            if let value = entry.snapshot, value.isFresh(at:entry.date) {
                Text(value.modelLabel).font(.headline).lineLimit(1)
                Text(value.tokenLabel).font(.subheadline.monospacedDigit()).lineLimit(2)
                Text(value.status).font(.caption).lineLimit(2)
                if family == .systemMedium {
                    Text(value.throughputLabel).font(.caption.monospacedDigit())
                    Text(value.estimateLabel).font(.caption.monospacedDigit())
                    Text(value.coverageLabel).font(.caption2).lineLimit(1)
                    if let device=value.deviceResourceLabel {Text(device).font(.caption2).lineLimit(2)}
                }
                HStack(spacing:4) {
                    Text("Snapshot:")
                    Text(value.capturedAt,style:.relative)
                }.font(.caption2).foregroundStyle(.secondary)
            } else {
                Text("Open AI Brain Visualiser").font(.headline)
                Text("No current usage snapshot").font(.caption).foregroundStyle(.secondary)
                if let value = entry.snapshot {
                    HStack(spacing:4) {
                        Text("Last updated:")
                        Text(value.capturedAt,style:.relative)
                    }.font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
        .containerBackground(.fill.tertiary,for:.widget)
        // Host must register this exact scheme and handle only its open action.
        .widgetURL(URL(string:"aibrainvisualiser://open"))
    }
}

@main
struct AIUsageDesktopWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"AIUsageDesktopWidget.v1",provider:AIUsageProvider()) { entry in
            AIUsageWidgetView(entry:entry)
        }
        .configurationDisplayName("Local AI usage")
        .description("A recent local usage snapshot. Open the app for live monitoring.")
        .supportedFamilies([.systemSmall,.systemMedium])
    }
}
