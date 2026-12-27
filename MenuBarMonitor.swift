import AppKit
import SwiftUI
import Foundation

/// Metadata-only presentation. Unknown metrics are deliberately not zero.
struct MenuBarSnapshot: Decodable {
    struct Runner: Decodable { let active: Bool; let available: Bool }
    struct Power: Decodable { let watts: Double? }
    struct Resources: Decodable {
        let cpu_percent: Double?
        let memory_used_bytes: Double?
        let memory_total_bytes: Double?
        let network_rx_bytes_s: Double?
        let network_tx_bytes_s: Double?
        let age: Double?
    }
    struct Request: Decodable {
        let status: String?
        let model_match: Bool?
        let fragments: Int?
        let live_packets: Int?
        let live_tokens: Int?
        let output: Int?
        let rate: Double?
        let prompt_rate: Double?
        let endpoint: String?
        let elapsed: Double?
        let first: Double?
        let progress_age: Double?
    }
    let version: String
    let instance_id: String
    let provider: String?
    let model: String?
    let model_ready: Bool
    let connected: Bool
    let active: [Request]
    let recent: [Request]
    let runner: Runner
    let total_input: Int?
    let total_output: Int?
    let input_reports: Int
    let output_reports: Int
    let finished: Int
    let counts_missing: Int
    let ai_power: Power?
    let resources: Resources?

    static func decode(_ data: Data, instanceID: String) -> Self? {
        guard data.count <= 1_048_576, !instanceID.isEmpty,
              let state = try? JSONDecoder().decode(Self.self, from: data),
              state.version == "gemma-native-1", state.instance_id == instanceID else { return nil }
        return state
    }
}

struct MenuBarPresentation {
    var summary: UsageSummary
    let title: String
    var download = "—"
    var upload = "—"
    var status: String { summary.activity.label }

    // The branded icon identifies the monitor; reserve text for compact usage.
    func statusItemTitle(hasIcon: Bool) -> String {
        guard hasIcon else { return title }
        if title == "Ollama" { return "" }
        let prefix = "Ollama "
        return title.hasPrefix(prefix) ? String(title.dropFirst(prefix.count)) : title
    }

    static let unavailable = Self(summary: UsageSummary(activity: .unavailable, model: "No fresh data"), title: "Ollama —")

    static func valid(_ x: Double?) -> Double? {
        guard let x, x.isFinite, x >= 0 else { return nil }
        return x
    }

    static func make(_ s: MenuBarSnapshot) -> Self {
        var result = selectedModel(s)
        // Device telemetry has its own freshness window, independent of Ollama.
        guard let r = s.resources, let age = valid(r.age), age <= 9 else { return result }
        if let cpu = valid(r.cpu_percent), cpu <= 100 {
            result.summary.cpu = String(format: "%.0f%%", cpu)
        }
        if let used = valid(r.memory_used_bytes), let total = valid(r.memory_total_bytes), total > 0, used <= total {
            result.summary.ram = String(format: "%.1f/%.0f GiB", used / 1073741824, total / 1073741824)
        }
        func net(_ n: Double?) -> String {
            guard let x = valid(n), x <= 1e11 else { return "—" }
            return x >= 1e6 ? String(format: "%.1f MB/s", x / 1e6) : String(format: "%.1f KB/s", x / 1e3)
        }
        result.download = net(r.network_rx_bytes_s)
        result.upload = net(r.network_tx_bytes_s)
        return result
    }

    private static func selectedModel(_ s: MenuBarSnapshot) -> Self {
        guard s.provider == "ollama" else { return .unavailable }
        let name = String(String.UnicodeScalarView((s.model ?? "").unicodeScalars.filter {
            !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0)
        }.prefix(80)))
        let model = name.isEmpty ? "No model selected" : name
        guard s.connected, s.model_ready else {
            return Self(summary: UsageSummary(activity: s.connected ? .selectModel : .offline, model: model), title: "Ollama —")
        }
        let routed = s.active.filter { $0.model_match == true }
        // The newest observed progress wins across concurrent streams.
        let streaming = routed.filter { ($0.fragments ?? 0) > 0 || ($0.live_packets ?? 0) > 0 }
            .min { (valid($0.progress_age) ?? .infinity) < (valid($1.progress_age) ?? .infinity) }
        let fresh = (valid(streaming?.progress_age) ?? .infinity) <= 5
        let mismatch = s.active.contains { $0.model_match == false }
        let activity: UsageSummary.Activity
        if fresh { activity = .streaming }
        else if streaming != nil { activity = .stalled }
        else if !routed.isEmpty { activity = .waiting }
        else if mismatch { activity = .mismatch }
        else if s.runner.active { activity = .runner }
        else { activity = s.runner.available ? .idle : .unknown }

        var value = UsageSummary(activity: activity, model: model)
        if s.input_reports > 0, let n = s.total_input, n >= 0 { value.input = n }
        if s.output_reports > 0, let n = s.total_output, n >= 0 { value.output = n }
        value.finished = max(0, s.finished)
        value.complete = max(0, value.finished - max(0, s.counts_missing))

        // Last native phases remain separate from live events and wall throughput.
        if let r = s.recent.first(where: { $0.status == "complete" && $0.model_match == true && ["/api/chat","/api/generate"].contains($0.endpoint ?? "") }) {
            value.promptRate = valid(r.prompt_rate)
            value.generationRate = valid(r.rate)
        }
        var title = !routed.isEmpty || activity == .runner ? "Ollama •" : "Ollama"
        if !routed.isEmpty {
            if fresh, let r = streaming, let tokens = r.live_tokens, tokens >= 0, (r.live_packets ?? 0) > 1,
               let elapsed = valid(r.elapsed), let first = valid(r.first), elapsed - first > 0.25 {
                let speed = UsageSummary.Speed(kind: .events, value: Double(tokens) / (elapsed - first))
                value.speed = speed
                title = "Ollama " + speed.reading
            }
        } else if let r = s.recent.first(where: { $0.status == "complete" && $0.model_match == true }),
                  let output = r.output, output >= 0 {
            if let native = valid(r.rate) {
                value.speed = .init(kind: .native, value: native)
            } else if let elapsed = valid(r.elapsed), elapsed > 0, let rate = valid(Double(output) / elapsed) {
                value.speed = .init(kind: .wall, value: rate)
            }
        }
        if fresh, let watts = valid(s.ai_power?.watts), watts > 0 {
            value.uplift = String(format: "%.1f W", watts)
        }
        return Self(summary: value, title: title)
    }
}

/// A single non-interactive menu item. The commands below remain native NSMenuItems.
struct MonitorPanel: View {
    let value: MenuBarPresentation
    static let size = CGSize(width: 352, height: 314)

    private func metric(_ label: String, _ reading: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.primary.opacity(0.68))
            Text(reading).font(.system(size: 14, weight: .semibold).monospacedDigit()).minimumScaleFactor(0.8)
        }
        .lineLimit(1).accessibilityElement(children: .combine)
    }

    var body: some View {
        let data = value.summary
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "brain")
                    .font(.system(size: 24, weight: .medium)).foregroundStyle(Color.usageTeal)
                    .frame(width: 42, height: 42)
                    .background(Color.usageTeal.opacity(0.10), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.model).font(.system(size: 19, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    UsageStatus(activity: data.activity)
                }
            }
            Spacer()
            TokenReadings(summary: data, size: 24).frame(height: 57, alignment: .top)
            Text(data.compactCoverage).accessibilityLabel(data.coverage).lineLimit(1).minimumScaleFactor(0.85).font(.system(size: 12)).foregroundStyle(Color.primary.opacity(0.68))
                .padding(.top, data.inputShare == nil ? 0 : 6)
            Spacer()
            HStack {
                Text(data.speed?.label ?? "Throughput").foregroundStyle(Color.primary.opacity(0.68))
                Spacer()
                Text(data.speed?.reading ?? "—").fontWeight(.medium).monospacedDigit()
            }.font(.system(size: 13)).accessibilityElement(children: .combine)
            HStack(spacing: 14) {
                metric("Last prompt · tok/s", data.promptRate.map { String(format: "%.1f", $0) } ?? "—")
                    .help("Reported prompt count divided by prompt evaluation time; cache may affect this rate.")
                Spacer(minLength: 4)
                metric("Last generation · tok/s", data.generationRate.map { String(format: "%.1f", $0) } ?? "—")
                    .help("Last reported native generation rate.")
            }.padding(.top, 8)
            Divider().padding(.vertical, 8)
            HStack(spacing: 10) {
                metric("Mac CPU", data.cpu)
                Spacer()
                metric("Mac RAM est.", data.ram)
                Spacer()
                metric("Ollama uplift est.", data.uplift)
            }
            Spacer()
            HStack(spacing: 5) {
                Text("Mac network")
                Spacer()
                Image(systemName: "arrow.down").accessibilityLabel("Download")
                Text(value.download)
                Image(systemName: "arrow.up").padding(.leading, 6).accessibilityLabel("Upload")
                Text(value.upload)
            }.font(.system(size: 12).monospacedDigit()).accessibilityElement(children: .combine)
            Text("Uplift: estimated draw above idle.")
                .font(.system(size: 11)).foregroundStyle(Color.primary.opacity(0.68)).padding(.top, 7)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
    }
}

final class NoWidgetRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Session-only opt-in; showing a status item alone never changes close-to-quit.
struct WindowlessMenuBarPolicy {
    private(set) var optedIn = false
    mutating func toggle(monitorEnabled:Bool) {
        guard monitorEnabled else {optedIn=false;return}
        optedIn.toggle()
    }
    mutating func monitorDisabled() {optedIn=false}
    func shouldKeepAlive(monitorEnabled:Bool,monitorReady:Bool,childRunning:Bool) -> Bool {
        optedIn && monitorEnabled && monitorReady && childRunning
    }
}

/// App-owned status item. Initializer does not show UI or start any polling.
/// Invoke all public methods on the main thread.
final class MenuBarMonitor: NSObject, NSMenuDelegate {
    static let preferenceKey = "ShowUsageMenuBarMonitor.v1"
    private let stateURL: URL
    private let instanceID: String
    private let openApp: () -> Void
    private let onDisable: () -> Void
    private let onToggleWindowless: () -> Void
    private let onQuit: () -> Void
    private let noRedirects = NoWidgetRedirects()
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 1.5
        configuration.timeoutIntervalForResource = 2
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.connectionProxyDictionary = [:]
        return URLSession(configuration:configuration, delegate:noRedirects, delegateQueue:nil)
    }()
    private var item: NSStatusItem?
    private var windowlessItem: NSMenuItem?
    private var hideItem: NSMenuItem?
    private var timer: Timer?
    private var inFlight: URLSessionDataTask?
    private var pollEpoch = 0
    private var panel: NSHostingView<MonitorPanel>?
    private var latest = MenuBarPresentation.unavailable
    private var menuOpen = false

    init?(origin: URL, instanceID: String, openApp: @escaping () -> Void, onDisable: @escaping () -> Void,
          onToggleWindowless: @escaping () -> Void = {}, onQuit: @escaping () -> Void = {}) {
        guard origin.scheme == "http", origin.host == "127.0.0.1", origin.port != nil,
              origin.user == nil, origin.password == nil, origin.query == nil, origin.fragment == nil,
              origin.path.isEmpty || origin.path == "/", !instanceID.isEmpty else { return nil }
        self.stateURL = origin.appendingPathComponent("monitor/state")
        self.instanceID = instanceID
        self.openApp = openApp
        self.onDisable = onDisable
        self.onToggleWindowless = onToggleWindowless
        self.onQuit = onQuit
        super.init()
    }
    var isEnabled: Bool { item != nil }

    /// Same original mirrored brain geometry as MakeIcon.swift; use only its
    /// transparent mark, enlarged and system tinted for the status bar.
    static func statusBrainIcon() -> NSImage {
        func pt(_ x: CGFloat, _ y: CGFloat, _ mirrored: Bool = false) -> NSPoint {
            NSPoint(x: mirrored ? 1024-x : x, y: y)
        }
        func curve(_ path: NSBezierPath,_ mirrored: Bool,_ x: CGFloat,_ y: CGFloat,_ c1x: CGFloat,_ c1y: CGFloat,_ c2x: CGFloat,_ c2y: CGFloat) {
            path.curve(to:pt(x,y,mirrored),controlPoint1:pt(c1x,c1y,mirrored),controlPoint2:pt(c2x,c2y,mirrored))
        }
        func stroke(_ path: NSBezierPath, _ width: CGFloat, _ color: NSColor) {
            path.lineWidth=width
            path.lineCapStyle = .round; path.lineJoinStyle = .round
            color.setStroke();path.stroke()
        }
        func node(_ x:CGFloat,_ y:CGFloat,_ mirrored: Bool,_ radius: CGFloat=20){
            let c=pt(x,y,mirrored)
            NSColor.black.setFill()
            NSBezierPath(ovalIn:NSRect(x:c.x-radius,y:c.y-radius,width:radius*2,height:radius*2)).fill()
        }
        func drawBrain(_ mirrored: Bool) {
            // Outline, central fissure, and deliberate lobe turns. Identical widths
            // preserve visual balance and keep the mark legible at menu-icon scales.
            let p=NSBezierPath()
            p.move(to:pt(480,676,mirrored))
            curve(p,mirrored,378,746,480,729,431,766)
            curve(p,mirrored,315,682,339,733,317,704)
            curve(p,mirrored,260,592,271,673,250,632)
            curve(p,mirrored,232,492,232,567,214,532)
            curve(p,mirrored,294,416,241,453,266,423)
            curve(p,mirrored,356,306,285,358,309,322)
            curve(p,mirrored,420,278,374,287,397,272)
            curve(p,mirrored,480,335,454,286,480,304)
            p.line(to:pt(480,676,mirrored))
            stroke(p,35,.black)

            // Long, connected circuit traces framed by the lobes; only a few strong nodes.
            let circuit=NSBezierPath()
            circuit.move(to:pt(480,617,mirrored))
            curve(circuit,mirrored,398,587,447,617,420,607)
            curve(circuit,mirrored,345,524,377,566,366,545)
            circuit.move(to:pt(260,592,mirrored))
            curve(circuit,mirrored,323,565,285,592,312,585)
            circuit.line(to:pt(345,524,mirrored))
            curve(circuit,mirrored,391,470,359,509,370,484)
            circuit.line(to:pt(480,470,mirrored))
            circuit.move(to:pt(391,470,mirrored))
            curve(circuit,mirrored,374,394,391,440,374,419)
            circuit.move(to:pt(294,416,mirrored))
            curve(circuit,mirrored,341,394,317,416,329,406)
            circuit.line(to:pt(374,394,mirrored))
            stroke(circuit,30,.black)
            node(345,524,mirrored,23)
            node(391,470,mirrored,21)
            node(374,394,mirrored,21)
        }
        let image = NSImage(size: NSSize(width: 22,height: 22), flipped: false) { rect in
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let transform=NSAffineTransform()
            transform.translateX(by: rect.midX,yBy: rect.midY)
            transform.scale(by: 20.5 / 590.0)
            transform.translateX(by: -512,yBy: -512)
            transform.concat()
            drawBrain(false); drawBrain(true)
            return true
        }
        image.isTemplate = true
        return image
    }

    func enable() {
        guard item == nil else { return }
        pollEpoch += 1
        let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        self.item = status
        status.button?.image = Self.statusBrainIcon()
        status.button?.imagePosition = .imageLeft
        status.menu = makeMenu()
        present(.unavailable)
        let timer = Timer(timeInterval: 3, repeats:true) { [weak self] _ in self?.poll() }
        timer.tolerance = 0.5
        self.timer = timer
        RunLoop.main.add(timer, forMode:.common)
        poll()
    }

    /// Kept separate from the status item and timer for offscreen verification.
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        let details = NSMenuItem()
        let host = NSHostingView(rootView: MonitorPanel(value: .unavailable))
        host.sizingOptions = []
        host.setFrameSize(MonitorPanel.size)
        details.view = host
        details.isEnabled = false
        details.setAccessibilityLabel("Ollama usage details")
        panel = host
        menu.addItem(details)
        menu.addItem(.separator())
        let open = NSMenuItem(title:"Open AI Brain Visualiser", action:#selector(openWindow), keyEquivalent:"")
        open.target = self; open.isEnabled = true
        menu.addItem(open)
        let keep = NSMenuItem(title:"Keep Monitoring After Last Window Closes", action:#selector(toggleWindowless), keyEquivalent:"")
        keep.target=self;keep.isEnabled=true;keep.state = .off
        menu.addItem(keep);windowlessItem=keep
        let hide = NSMenuItem(title:"Hide Menu Bar Monitor", action:#selector(hideSelf), keyEquivalent:"")
        hide.target = self; hide.isEnabled = true
        menu.addItem(hide);hideItem=hide
        menu.addItem(.separator())
        let quit=NSMenuItem(title:"Quit AI Brain Visualiser", action:#selector(quitApp), keyEquivalent:"")
        quit.target=self;quit.isEnabled=true;menu.addItem(quit)
        return menu
    }

    func disable() {
        pollEpoch += 1
        timer?.invalidate(); timer = nil
        inFlight?.cancel(); inFlight = nil
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil;windowlessItem=nil;hideItem=nil
        panel = nil; menuOpen = false; latest = .unavailable
    }

    func shutdown() { disable(); session.invalidateAndCancel() }

    func updateWindowless(keep:Bool,hasWindows:Bool) {
        windowlessItem?.state=keep ? .on:.off
        // Remove the final way back to a closed app only with an accurate label.
        hideItem?.title=hasWindows ? "Hide Menu Bar Monitor":"Hide Monitor and Quit"
        windowlessItem?.title=hasWindows ? "Keep Monitoring After Last Window Closes":"Keep Monitoring Without Windows (Off Quits)"
    }

    private func poll() {
        guard item != nil, inFlight == nil else { return }
        let epoch = pollEpoch
        var request = URLRequest(url:stateURL, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:1.5)
        request.httpMethod = "GET"
        inFlight = session.dataTask(with:request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self, self.item != nil, self.pollEpoch == epoch else { return }
                self.inFlight = nil
                guard error == nil, let http = response as? HTTPURLResponse,
                      http.statusCode == 200, http.url == self.stateURL, let data,
                      let state = MenuBarSnapshot.decode(data, instanceID:self.instanceID) else {
                    self.present(.unavailable)
                    return
                }
                self.present(.make(state))
            }
        }
        inFlight?.resume()
    }

    func menuWillOpen(_ menu: NSMenu) {
        menuOpen = true
        panel?.rootView = MonitorPanel(value: latest)
        panel?.layoutSubtreeIfNeeded()
    }

    func menuDidClose(_ menu: NSMenu) { menuOpen = false }

    func present(_ value: MenuBarPresentation) {
        latest = value
        if menuOpen { panel?.rootView = MonitorPanel(value: value) }
        item?.button?.title = value.statusItemTitle(hasIcon: item?.button?.image != nil)
        item?.button?.toolTip = "\(value.status) · \(value.summary.model)"
        item?.button?.setAccessibilityLabel("Ollama usage monitor")
        item?.button?.setAccessibilityValue("\(value.summary.model), \(value.status), \(value.summary.speed?.reading ?? "Speed unknown")")
    }
    @objc private func openWindow() { openApp() }
    @objc private func hideSelf() { disable(); onDisable() }
    @objc private func toggleWindowless() { onToggleWindowless() }
    @objc private func quitApp() { onQuit() }
}
