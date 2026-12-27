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
        UsageWidgetContent(entry: entry, medium: family == .systemMedium)
            .containerBackground(.fill.tertiary, for: .widget)
            .widgetURL(URL(string: "aibrainvisualiser://open"))
    }
}

/// WidgetKit supplies the background and deep link. The offline renderer
/// exercises this same content at both families' content bounds.
struct UsageWidgetContent: View {
    let entry: AIUsageEntry
    let medium: Bool

    private func header(_ captured: Date?) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "brain").foregroundStyle(Color.usageTeal).accessibilityHidden(true)
            Text("Ollama").fontWeight(.semibold)
            Spacer(minLength: 2)
            if let captured {
                HStack(spacing: 3) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    Text(captured, style: .time).monospacedDigit()
                }
                .foregroundStyle(Color.primary.opacity(0.68))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Snapshot taken at \(captured.formatted())")
            }
        }.font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.85)
    }

    private func metric(_ label: String, _ reading: String) -> some View {
        HStack(spacing: 3) {
            Text(label).foregroundStyle(Color.primary.opacity(0.68))
            Spacer(minLength: 0)
            Text(reading).fontWeight(.medium).monospacedDigit()
        }
        .font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
    }

    private func details(_ data: UsageSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(data.speed?.label ?? "Throughput").font(.system(size: 11)).foregroundStyle(Color.primary.opacity(0.68))
            Text(data.speed?.reading ?? "—")
                .font(.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 1)
            metric("Prompt · tok/s", data.promptRate.map { String(format: "%.1f", $0) } ?? "—")
            metric("Gen. · tok/s", data.generationRate.map { String(format: "%.1f", $0) } ?? "—")
            metric("Mac CPU", data.cpu)
            metric("RAM est.", data.ram)
            metric("Mac uplift est.", data.uplift).accessibilityHint("Estimated extra Mac power above idle")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let snapshot = entry.snapshot, snapshot.isFresh(at: entry.date) {
                let data = snapshot.summary
                header(snapshot.capturedAt)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(data.model).font(.system(size: 16, weight: .semibold))
                            .lineLimit(1).truncationMode(.middle)
                        UsageStatus(activity: data.activity, compact: true)
                        Spacer(minLength: 2)
                        TokenReadings(summary: data, size: 18)
                        Spacer(minLength: 2)
                        Text(data.compactCoverage)
                            .accessibilityLabel(data.coverage)
                            .font(.system(size: 11)).foregroundStyle(Color.primary.opacity(0.68))
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if medium {
                        Divider()
                        details(data).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                header(nil)
                Spacer(minLength: 0)
                Text("No current snapshot").font(.system(size: 16, weight: .semibold))
                Text("Open AI Brain Visualiser").font(.system(size: 12)).foregroundStyle(Color.primary.opacity(0.68))
                Spacer(minLength: 0)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .privacySensitive()
    }
}

#if !USAGE_PREVIEW
@main
struct AIUsageDesktopWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:"AIUsageDesktopWidget.v1",provider:AIUsageProvider()) { entry in
            AIUsageWidgetView(entry:entry)
        }
        .contentMarginsDisabled()
        .configurationDisplayName("Local AI usage")
        .description("A recent local usage snapshot. Open the app for live monitoring.")
        .supportedFamilies([.systemSmall,.systemMedium])
    }
}
#endif
