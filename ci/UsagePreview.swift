import AppKit
import SwiftUI

/// Offscreen only. No status item, app windows, App Group or server.
@main
struct UsagePreview {
    static let captured = Date(timeIntervalSince1970: 1_750_050_000)
    static func sample(_ stream: Bool) throws -> MenuBarPresentation {
        let request: [String: Any] = ["model_match": true, "live_packets": 8, "live_tokens": 60,
                                      "elapsed": 4, "first": 1, "progress_age": 0.1]
        let recent: [String: Any] = ["model_match": true, "status": "complete", "output": 152, "rate": 27.8, "prompt_rate": 167.2, "endpoint": "/api/chat"]
        let fixture: [String: Any] = [
            "version": "gemma-native-1", "instance_id": "preview", "provider": "ollama",
            "connected": true, "model_ready": true, "model": "qwen2.5:7b",
            "runner": ["active": false, "available": true], "active": stream ? [request] : [],
            "recent": [recent], "finished": 3, "counts_missing": 0, "input_reports": 3, "output_reports": 3,
            "total_input": 1248, "total_output": 486, "ai_power": ["watts": 7.4],
            "resources": ["age": 1, "cpu_percent": stream ? 32 : 9, "memory_used_bytes": 12_133_282_611,
                          "memory_total_bytes": 17_179_869_184, "network_rx_bytes_s": 1100, "network_tx_bytes_s": 600]
        ]
        let data = try JSONSerialization.data(withJSONObject: fixture)
        return .make(MenuBarSnapshot.decode(data, instanceID: "preview")!)
    }

    static func card(_ content: some View, dark: Bool) -> some View {
        content
            .background(dark ? Color(white: 0.15) : .white, in: RoundedRectangle(cornerRadius: 19))
            .overlay(RoundedRectangle(cornerRadius: 19).stroke(.primary.opacity(0.09), lineWidth: 1))
            .environment(\.colorScheme, dark ? .dark : .light)
    }

    static func widgets(_ entry: AIUsageEntry, dark: Bool, height: CGFloat = 158, width: CGFloat = 338) -> some View {
        HStack(spacing: 16) {
            card(UsageWidgetContent(entry: entry, medium: false).frame(width: height, height: height), dark: dark)
            card(UsageWidgetContent(entry: entry, medium: true).frame(width: width, height: height), dark: dark)
        }
    }

    static func sheet<Content: View>(_ title: String, @ViewBuilder _ contents: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("Sample data").font(.system(size: 12, weight: .medium))
            }.foregroundStyle(Color(white: 0.91))
            contents()
        }
        .fixedSize()
        .padding(20)
        .background(Color(red: 0.09, green: 0.11, blue: 0.14))
        .environment(\.locale, Locale(identifier: "en_US"))
        .environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)
    }

    @MainActor static func save(_ view: some View, at url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { fatalError("Cannot render \(url.lastPathComponent)") }
        try png.write(to: url)
        print(url.lastPathComponent, image.width, image.height)
    }

    @MainActor static func main() throws {
        precondition(CommandLine.arguments.count == 2, "Supply an output folder")
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let active = try sample(true), idle = try sample(false)
        func entry(_ value: MenuBarPresentation, age: TimeInterval = 30) -> AIUsageEntry {
            let snapshot = DesktopUsageSnapshot(capturedAt: captured, summary: value.summary, monitorRunning: true)
            return AIUsageEntry(date: captured.addingTimeInterval(age), snapshot: snapshot)
        }
        try save(sheet("Menu bar monitor") {
            HStack(spacing: 16) {
                ForEach([true,false], id: \.self) { dark in
                    HStack(spacing: 8) {
                        Image(nsImage: MenuBarMonitor.statusBrainIcon()).renderingMode(.template)
                            .foregroundStyle(dark ? Color.white : Color.black)
                        Text("12.0 events/s").font(.system(size: 13))
                    }.padding(.horizontal, 10).frame(height: 26)
                        .foregroundStyle(dark ? Color.white : Color.black)
                        .background(dark ? Color(white: 0.14) : Color(white: 0.95))
                }
            }
            HStack(spacing: 16) {
                card(MonitorPanel(value: active), dark: true)
                card(MonitorPanel(value: idle), dark: false)
            }
        }, at: folder.appendingPathComponent("menu-bar-preview.png"))
        try save(sheet("Desktop widgets  ·  Source prototype") {
            widgets(entry(active), dark: true)
            widgets(entry(idle), dark: false)
        }, at: folder.appendingPathComponent("desktop-widget-prototype.png"))
        var stress = active
        stress.summary = UsageSummary(activity: .mismatch, model: "very-long-synthetic-model-name:quantized",
                                      input: 9_007_199_254_740_991, output: 0, complete: 9, finished: 10,
                                      speed: .init(kind: .wall, value: 198.7), cpu: "100%", ram: "102.2/128 GiB")
        try save(sheet("Expired and partial coverage") {
            HStack(spacing: 16) {
                card(MonitorPanel(value: .unavailable), dark: false)
                card(MonitorPanel(value: stress), dark: true)
            }
            widgets(entry(active, age: 300), dark: false)
            widgets(entry(stress), dark: true, height: 150, width: 320)
        }, at: folder.appendingPathComponent("usage-edge-cases.png"))
    }
}
