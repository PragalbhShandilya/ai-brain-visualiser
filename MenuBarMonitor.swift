import AppKit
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
    let status: String
    let title: String
    let model: String
    let coverage: String
    let tokens: String
    let throughput: String
    let power: String
    let resources: String

    static func count(_ value: Int?, reports: Int) -> String {
        guard reports > 0, let value, value >= 0 else { return "—" }
        return value.formatted(.number)
    }
    static func valid(_ x: Double?) -> Double? {
        guard let x, x.isFinite, x >= 0 else { return nil }
        return x
    }
    static func format(_ value: Double, suffix: String) -> String { String(format: "%.1f %@", value, suffix) }

    static func resourceLine(_ values: MenuBarSnapshot.Resources?) -> String {
        guard let r=values,let age=valid(r.age),age<=9 else {return "Mac CPU — · RAM — · Net ↓— ↑—"}
        let cpu = valid(r.cpu_percent).flatMap {$0<=100 ? String(format:"%.0f%%",$0):nil} ?? "—"
        let memory:String
        if let used=valid(r.memory_used_bytes),let total=valid(r.memory_total_bytes),total>0,used<=total {
            memory=String(format:"%.1f/%.0f GiB",used/1073741824,total/1073741824)
        }else {memory="—"}
        func net(_ n:Double?) -> String {
            guard let x=valid(n),x<=1e11 else{return "—"}
            return x>=1e6 ? String(format:"%.1f MB/s",x/1e6):String(format:"%.1f KB/s",x/1e3)
        }
        return "Mac CPU \(cpu) · RAM est. \(memory) · Net ↓\(net(r.network_rx_bytes_s)) ↑\(net(r.network_tx_bytes_s))"
    }

    static let unavailable = Self(status: "Monitor unavailable • data not current", title: "Ollama —", model: "No fresh data",
                                  coverage: "Coverage unknown", tokens: "Input — · Output —", throughput: "Speed —", power: "Est. Ollama uplift —", resources: resourceLine(nil))

    static func make(_ s: MenuBarSnapshot) -> Self {
        let safeModel = s.model.map { String(String.UnicodeScalarView($0.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(45))) } ?? "No model selected"
        guard s.connected, s.model_ready else {
            return Self(status: s.connected ? "Select a verified local model" : "Ollama offline",
                        title: "Ollama —", model: safeModel, coverage: "No current local source", tokens: "Input — · Output —",
                        throughput: "Speed —", power: "Est. Ollama uplift —", resources: resourceLine(s.resources))
        }
        let routed = s.active.filter { $0.model_match == true }
        // Prefer the newest reported routed progress across concurrent
        // requests; a stalled earlier row must not mask another live stream.
        let streaming = routed.filter { r in
            (r.fragments ?? 0) > 0 || (r.live_packets ?? 0) > 0
        }.min { (valid($0.progress_age) ?? .infinity) < (valid($1.progress_age) ?? .infinity) }
        let freshStreaming = streaming.flatMap { row in
            (valid(row.progress_age) ?? 999) <= 5 ? row : nil
        }
        let status = freshStreaming != nil ? "Observed routed stream" :
            streaming != nil ? "Awaiting further stream progress" :
            !routed.isEmpty ? "Awaiting model output" : s.active.contains(where:{$0.model_match==false}) ? "Model mismatch • counts excluded" : s.runner.active ? "Runner active • activity only" : s.runner.available ? "No observed activity" : "Activity attribution unavailable"
        let model = safeModel + " · " + (s.provider ?? "local")
        let coverage = s.finished > 0
            ? "Final counts: \(max(0, s.finished - s.counts_missing))/\(max(0, s.finished)) routed completions"
            : "No completed routed usage; direct calls may bypass counts"
        let tokens = "Input \(count(s.total_input, reports: s.input_reports)) · Output \(count(s.total_output, reports: s.output_reports))"
        var rate: Double?
        var speed = "Speed —"
        if !routed.isEmpty {
            if let r = streaming, let tokens = r.live_tokens, tokens >= 0, (r.live_packets ?? 0) > 1,
               let elapsed = valid(r.elapsed), let first = valid(r.first), elapsed-first > 0.25,
               let progressAge = valid(r.progress_age), progressAge <= 5 {
                rate = Double(tokens)/(elapsed-first)
                if let rate { speed = "Live " + format(rate, suffix:"token events/s") }
            }
        } else if let r = s.recent.first(where: { $0.status == "complete" && $0.model_match == true }), let output = r.output, output >= 0 {
            if let native = valid(r.rate) {
                speed = "Last " + format(native, suffix:"tokens/s (native)")
            } else if let elapsed = valid(r.elapsed), elapsed > 0 {
                speed = "Last " + format(Double(output)/elapsed, suffix:"tokens/s (wall avg.)")
            }
        }
        let power: String
        if freshStreaming != nil, let w = valid(s.ai_power?.watts), w > 0 {
            power = "Est. Ollama uplift " + format(w,suffix:"W")
        } else { power = "Est. Ollama uplift —" }
        let title: String
        if !routed.isEmpty {
            title = rate.map { "Ollama " + format($0, suffix:"events/s") } ?? "Ollama •"
        } else { title = s.runner.active && !s.active.contains(where:{$0.model_match==false}) ? "Ollama •" : "Ollama" }
        return Self(status:status,title:title,model:model,coverage:coverage,tokens:tokens,throughput:speed,power:power,resources:resourceLine(s.resources))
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
final class MenuBarMonitor: NSObject {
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
    private let details: [NSMenuItem] = (0..<8).map { _ in
        let item = NSMenuItem(title:"—", action:nil, keyEquivalent:"")
        item.isEnabled = false
        return item
    }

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

    func enable() {
        guard item == nil else { return }
        pollEpoch += 1
        let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        self.item = status
        let menu = NSMenu()
        menu.autoenablesItems = false
        details.forEach(menu.addItem)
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
        status.menu = menu
        present(.unavailable)
        let timer = Timer(timeInterval: 3, repeats:true) { [weak self] _ in self?.poll() }
        timer.tolerance = 0.5
        self.timer = timer
        RunLoop.main.add(timer, forMode:.common)
        poll()
    }

    func disable() {
        pollEpoch += 1
        timer?.invalidate(); timer = nil
        inFlight?.cancel(); inFlight = nil
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil;windowlessItem=nil;hideItem=nil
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

    private func present(_ value: MenuBarPresentation) {
        let fields = [value.status, value.model, value.coverage, value.tokens, value.throughput, value.power, value.resources,
                      "Ollama uplift is estimated Mac draw above idle, not measured model watts."]
        for (menu, text) in zip(details,fields) { menu.title = text }
        item?.button?.title = value.title
        item?.button?.toolTip = "\(value.status) · \(value.model)"
        item?.button?.setAccessibilityLabel("Ollama usage monitor: \(value.status)")
    }
    @objc private func openWindow() { openApp() }
    @objc private func hideSelf() { disable(); onDisable() }
    @objc private func toggleWindowless() { onToggleWindowless() }
    @objc private func quitApp() { onQuit() }
}
