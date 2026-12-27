import SwiftUI

/// Shared by the native menu and the optional widget target. Only the selected
/// Ollama model and display metrics belong here. Never pass a monitor payload.
struct UsageSummary: Codable {
    enum Activity: String, Codable {
        case streaming, stalled, waiting, mismatch, runner, idle, unknown, offline, selectModel, unavailable

        var label: String {
            switch self {
            case .streaming: return "Observed routed stream"
            case .stalled: return "Awaiting further stream progress"
            case .waiting: return "Awaiting model output"
            case .mismatch: return "Model mismatch • counts excluded"
            case .runner: return "Runner active • activity only"
            case .idle: return "No observed activity"
            case .unknown: return "Activity attribution unavailable"
            case .offline: return "Ollama offline"
            case .selectModel: return "Select a verified local model"
            case .unavailable: return "Monitor unavailable • data not current"
            }
        }
        var shortLabel: String {
            switch self {
            case .streaming: return "Routed stream"
            case .stalled: return "Stream stalled"
            case .waiting: return "Waiting for output"
            case .mismatch: return "Model mismatch"
            case .runner: return "Activity only"
            case .idle: return "No activity seen"
            case .unknown: return "Activity unknown"
            case .offline: return "Offline"
            case .selectModel: return "Select model"
            case .unavailable: return "Unavailable"
            }
        }
        var symbol: String {
            switch self {
            case .streaming: return "waveform"
            case .waiting, .stalled: return "clock"
            case .runner: return "cpu"
            case .idle: return "circle.dotted"
            default: return "exclamationmark.circle"
            }
        }
    }

    struct Speed: Codable {
        enum Kind: String, Codable { case events, native, wall }
        let kind: Kind
        let value: Double
        var label: String {
            switch kind {
            case .events: return "Token stream"
            case .native: return "Last generation"
            case .wall: return "Last wall avg."
            }
        }
        var reading: String {
            String(format: "%.1f", value) + (kind == .events ? " events/s" : " tokens/s")
        }
    }

    let activity: Activity
    let model: String
    var input: Int?
    var output: Int?
    var complete = 0
    var finished = 0
    var speed: Speed?
    var promptRate: Double?
    var generationRate: Double?
    var uplift: String = "—"
    var cpu: String = "—"
    var ram: String = "—"

    private var hasSource: Bool {
        activity != .unavailable && activity != .offline && activity != .selectModel
    }

    var compactCoverage: String {
        guard hasSource else { return "Tokens unavailable" }
        return finished > 0 ? "\(complete)/\(finished) token reports" : "No routed totals"
    }

    var coverage: String {
        guard hasSource else { return "Routed coverage unavailable" }
        return finished > 0 ? "\(complete)/\(finished) routed completions with both counts" : "No completed routed requests"
    }

    // Never imply a proportional split from a missing side or partial coverage.
    var inputShare: Double? {
        guard hasSource, finished > 0, complete == finished, let input, let output, input > 0, output > 0 else { return nil }
        return Double(input) / (Double(input) + Double(output))
    }
}

struct UsageStatus: View {
    let activity: UsageSummary.Activity
    var compact = false
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: activity.symbol)
            Text(compact ? activity.shortLabel : activity.label)
        }
        .font(.system(size: compact ? 11 : 12, weight: .medium))
        .foregroundStyle(activity == .streaming ? Color.usageTeal : Color.primary.opacity(0.68))
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(activity.label)
        .accessibilityHint(activity == .waiting ? "Queue, loading or prompt evaluation may precede the first output." : "")
        .help(activity == .waiting ? "Queue, loading or prompt evaluation may precede the first output." : activity.label)
    }
}

extension Color {
    static let usageTeal = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.37, green: 0.89, blue: 0.80, alpha: 1)
            : NSColor(srgbRed: 0, green: 0.40, blue: 0.36, alpha: 1)
    })
    static let usageBlue = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.57, green: 0.74, blue: 1, alpha: 1)
            : NSColor(srgbRed: 0.14, green: 0.33, blue: 0.68, alpha: 1)
    })
}

struct TokenReadings: View {
    let summary: UsageSummary
    let size: CGFloat

    // Cap the visual width even in locales whose largest compact unit is
    // smaller than a trillion. VoiceOver always gets the unabridged count.
    static func abbreviated(_ count: Int) -> String {
        let units = ["", "K", "M", "B", "T", "P", "E"]
        var value = Double(count)
        var index = 0
        while value >= 999.5 && index < units.count - 1 {
            value /= 1000
            index += 1
        }
        return String(format: value < 9.95 ? "%.1f" : "%.0f", value) + units[index]
    }

    private func reading(_ label: String, _ count: Int?, _ tint: Color) -> some View {
        let exact = count?.formatted(.number) ?? "—"
        return VStack(alignment: .leading, spacing: 2) {
            Text(size > 20 ? label + " tokens" : label).font(.system(size: size > 20 ? 12 : 11, weight: .medium)).foregroundStyle(tint)
            ViewThatFits(in: .horizontal) {
                Text(exact).fixedSize()
                Text(count.map(Self.abbreviated) ?? "—").fixedSize()
            }
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) tokens")
        .accessibilityValue(count == nil ? "Unknown" : exact)
    }

    var body: some View {
        VStack(spacing: size > 20 ? 8 : 5) {
            HStack(spacing: 10) {
                reading("Input", summary.input, .usageBlue)
                reading("Output", summary.output, .usageTeal)
            }
            if let share = summary.inputShare {
                GeometryReader { geo in
                    let length = max(0, geo.size.width - 3)
                    HStack(spacing: 3) {
                        Capsule().fill(Color.usageBlue).frame(width: length * share)
                        Capsule().fill(Color.usageTeal).frame(width: length * (1 - share))
                    }
                }.frame(height: 4).accessibilityHidden(true)
            }
        }
    }
}
