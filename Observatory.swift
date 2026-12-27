import AppKit
import WebKit
import Foundation
import CoreFoundation
import UniformTypeIdentifiers

// Shared policy for Finder and terminal-launched developer builds. Keep
// version/architecture requirements aligned with Open Observatory.command.
enum ObservatoryPythonResolver {
    static let probeArguments = ["-I","-B","-c",
        "import sys,platform; raise SystemExit(0 if sys.version_info >= (3,9) and platform.machine() == 'arm64' else 1)"]

    static func candidates(path:String) -> [String] {
        path.split(separator:":").filter{$0.hasPrefix("/")}.map{String($0)+"/python3"} +
        ["/opt/homebrew/bin/python3","/usr/local/bin/python3",
         "/Library/Frameworks/Python.framework/Versions/Current/bin/python3","/usr/bin/python3"]
    }

    static func select(candidates:[String],isExecutable:(String)->Bool,
                       developerToolsAvailable:()->Bool,probe:(URL)->Bool) -> URL? {
        var tried=Set<String>()
        for candidate in candidates where tried.insert(candidate).inserted && isExecutable(candidate) {
            // Avoid opening Apple's developer tools installer via the system stub.
            if candidate == "/usr/bin/python3" && !developerToolsAvailable() {continue}
            let url=URL(fileURLWithPath:candidate)
            if probe(url) {return url}
        }
        return nil
    }
}
// End Python resolver policy.

// Begin session summary export policy. Only a fixed aggregate schema crosses
// the native save boundary. No raw monitor or browser objects are serialized.
enum SessionSummaryExport {
    private static let maxInteger:UInt64 = 9_007_199_254_740_991
    private static func count(_ value:Any?) -> UInt64? {
        guard let value=value as? NSNumber,CFGetTypeID(value) != CFBooleanGetTypeID() else {return nil}
        let n=value.doubleValue
        guard n.isFinite,n >= 0,n <= Double(maxInteger),n.rounded(.towardZero)==n else {return nil}
        return UInt64(n)
    }
    private static func boolean(_ value:Any?) -> Bool? {
        guard let value=value as? NSNumber,CFGetTypeID(value)==CFBooleanGetTypeID() else {return nil}
        return value.boolValue
    }
    private static func token(_ value:Any?,reports:UInt64) -> Any? {
        if reports==0 {return value is NSNull ? NSNull():nil}
        guard let n=count(value) else {return nil}
        return NSNumber(value:n)
    }
    private static func ollama(_ value:Any?) -> Any? {
        if value is NSNull {return NSNull()}
        let keys:Set<String>=["scope","coverage","provider_connected","requests_started","requests_completed","requests_failed","requests_active","completed_missing_counts","input_reports","output_reports","cached_input_reports","input_tokens_reported","output_tokens_reported","cached_input_tokens_reported"]
        guard let obj=value as? [String:Any],Set(obj.keys)==keys,
              obj["scope"] as? String=="selected_ollama_session",
              obj["coverage"] as? String=="successful_routed_final_reports_only",
              let connected=boolean(obj["provider_connected"]),
              let started=count(obj["requests_started"]),let complete=count(obj["requests_completed"]),
              let failed=count(obj["requests_failed"]),let active=count(obj["requests_active"]),
              let missing=count(obj["completed_missing_counts"]),
              let inputReports=count(obj["input_reports"]),let outputReports=count(obj["output_reports"]),let cachedReports=count(obj["cached_input_reports"]),
              complete+failed+active==started,missing<=complete,
              inputReports<=complete,outputReports<=complete,cachedReports<=complete,
              missing>=max(complete-inputReports,complete-outputReports),
              missing<=min(complete,complete-inputReports+complete-outputReports),
              let input=token(obj["input_tokens_reported"],reports:inputReports),
              let output=token(obj["output_tokens_reported"],reports:outputReports),
              let cached=token(obj["cached_input_tokens_reported"],reports:cachedReports) else {return nil}
        return ["scope":"selected_ollama_session","coverage":"successful_routed_final_reports_only","provider_connected":connected,
                "requests_started":started,"requests_completed":complete,"requests_failed":failed,"requests_active":active,"completed_missing_counts":missing,
                "input_reports":inputReports,"output_reports":outputReports,"cached_input_reports":cachedReports,
                "input_tokens_reported":input,"output_tokens_reported":output,"cached_input_tokens_reported":cached] as [String:Any]
    }
    private static func llama(_ value:Any?) -> Any? {
        if value is NSNull {return NSNull()}
        let keys:Set<String>=["scope","processed_input_excluding_cached","processed_output","active_requests","queued_requests"]
        guard let obj=value as? [String:Any],Set(obj.keys)==keys,
              obj["scope"] as? String=="server_aggregate_since_fresh_baseline",
              let active=count(obj["active_requests"]),let queued=count(obj["queued_requests"]) else {return nil}
        let input:Any,output:Any
        if obj["processed_input_excluding_cached"] is NSNull && obj["processed_output"] is NSNull {input=NSNull();output=NSNull()}
        else if let i=count(obj["processed_input_excluding_cached"]),let o=count(obj["processed_output"]) {input=NSNumber(value:i);output=NSNumber(value:o)}
        else {return nil}
        return ["scope":"server_aggregate_since_fresh_baseline","processed_input_excluding_cached":input,"processed_output":output,
                "active_requests":active,"queued_requests":queued] as [String:Any]
    }
    static func sanitized(_ text:String) -> Data? {
        guard text.utf8.count<=4096,let bytes=text.data(using:.utf8),
              let obj=(try? JSONSerialization.jsonObject(with:bytes)) as? [String:Any],
              Set(obj.keys)==["schema_version","ollama","llama_cpp"],count(obj["schema_version"])==1,
              let ollama=ollama(obj["ollama"]),let llama=llama(obj["llama_cpp"]),
              !(ollama is NSNull && llama is NSNull) else {return nil}
        let result:[String:Any]=["schema_version":1,"ollama":ollama,"llama_cpp":llama]
        return try? JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys])
    }
    // Native NSSavePanel is the only caller; cancellation never writes bytes.
    static func writeIfConfirmed(_ data:Data,to url:URL?,confirmed:Bool) throws -> Bool {
        guard confirmed,let url,url.isFileURL,url.pathExtension.lowercased()=="json",
              let text=String(data:data,encoding:.utf8),let sanitized=sanitized(text)
        else {return false}
        try sanitized.write(to:url,options:.atomic)
        return true
    }
}
// End session summary export policy.

final class Observatory: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSWindowDelegate, NSMenuDelegate {
    private struct MonitorWindow {
        let window:NSWindow
        let view:WKWebView
        let primary:Bool
    }
    private var windows:[ObjectIdentifier:MonitorWindow] = [:]
    private var lastActiveWindow:ObjectIdentifier?
    private var windowSerial = 0
    private var monitorReady = false
    private var newWindowItem:NSMenuItem?
    private var pauseVisualItem:NSMenuItem?
    private var pausedWindows=Set<ObjectIdentifier>()
    private var exportItem:NSMenuItem?
    private var exportBusy=false
    private var smokeStarted = false
    private var multiWindowSmokeCompleted = false
    private let multiWindowSmoke:Bool
    private let windowlessSmoke:Bool
    private var windowlessSmokeCompleted=false
    // Smoke-only simulated enabled item: never instantiate NSStatusItem or
    // touch preferences to test the real window/child lifecycle.
    private var smokeWindowlessEnabled=false
    private var primaryView:WKWebView? { windows.values.first(where:{$0.primary})?.view }
    private var server: Process?
    private let probeNoRedirects = NoWidgetRedirects()
    private lazy var probeSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest=1
        configuration.timeoutIntervalForResource=2
        configuration.urlCache=nil;configuration.httpCookieStorage=nil;configuration.httpShouldSetCookies=false
        configuration.connectionProxyDictionary=[:]
        return URLSession(configuration:configuration,delegate:probeNoRedirects,delegateQueue:nil)
    }()
    private var stopping = false
    private var menuBarMonitor: MenuBarMonitor?
    private var menuBarToggle: NSMenuItem?
    private var windowlessPolicy=WindowlessMenuBarPolicy()
    private let port:Int
    private let upstreamPort:Int
    private let smokeMode:Bool
    private let instanceID=UUID().uuidString
    private var origin:URL { URL(string:"http://127.0.0.1:\(port)")! }
    private let displayName = Bundle.main.object(forInfoDictionaryKey:"CFBundleDisplayName") as? String ?? "AI Brain Visualiser"
    private var releaseRuntime:Bool { Bundle.main.object(forInfoDictionaryKey:"ObservatoryBundledRuntime") as? Bool ?? false }

    init(port:Int=11435, upstream:Int=11434, smoke:Bool=false, multiWindowSmoke:Bool=false, windowlessSmoke:Bool=false) {
        self.port=port;self.upstreamPort=upstream;self.smokeMode=smoke;self.multiWindowSmoke=multiWindowSmoke;self.windowlessSmoke=windowlessSmoke;super.init()
    }

    func installApplicationMenu() {
        let menu = NSMenu()
        let root = NSMenuItem()
        menu.addItem(root)
        let sub = NSMenu()
        sub.autoenablesItems = false
        let newWindow = NSMenuItem(title:"New Window",action:#selector(createAdditionalWindow),keyEquivalent:"n")
        newWindow.target=self;newWindow.isEnabled=false
        sub.addItem(newWindow);newWindowItem=newWindow
        let toggle = NSMenuItem(title:"Show Menu Bar Monitor", action:#selector(toggleMenuBarMonitor), keyEquivalent:"")
        toggle.target = self
        toggle.isEnabled = false
        sub.addItem(toggle)
        menuBarToggle = toggle
        sub.addItem(.separator())
        let quit = NSMenuItem(title:"Quit \(displayName)", action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q")
        quit.target = NSApp
        quit.isEnabled = true
        sub.addItem(quit)
        root.submenu = sub

        let fileRoot=NSMenuItem(title:"File",action:nil,keyEquivalent:"")
        let file=NSMenu(title:"File")
        file.autoenablesItems=false;file.delegate=self
        let export=NSMenuItem(title:"Export Session Summary…",action:#selector(exportSessionSummary),keyEquivalent:"")
        export.target=self;export.isEnabled=false;file.addItem(export);exportItem=export
        fileRoot.submenu=file;menu.addItem(fileRoot)

        // Use AppKit's responder chain for normal text-editing operations in
        // the key WKWebView. No clipboard contents are read by the app itself.
        let editRoot = NSMenuItem(title:"Edit",action:nil,keyEquivalent:"")
        let edit = NSMenu(title:"Edit")
        for (title, selector, key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            let item = NSMenuItem(title:title,action:NSSelectorFromString(selector),keyEquivalent:key)
            item.target = nil
            item.keyEquivalentModifierMask = .command
            edit.addItem(item)
        }
        editRoot.submenu=edit
        menu.addItem(editRoot)

        let viewRoot = NSMenuItem(title:"View",action:nil,keyEquivalent:"")
        let viewMenu = NSMenu(title:"View")
        viewMenu.autoenablesItems=false;viewMenu.delegate=self
        let pause = NSMenuItem(title:"Pause Visualisation",action:#selector(toggleVisualPause),keyEquivalent:"")
        pause.target=self;pause.isEnabled=false
        viewMenu.addItem(pause);pauseVisualItem=pause
        viewRoot.submenu=viewMenu;menu.addItem(viewRoot)

        let windowRoot = NSMenuItem(title:"Window",action:nil,keyEquivalent:"")
        let windowMenu = NSMenu(title:"Window")
        let close = NSMenuItem(title:"Close Window",action:#selector(closeActiveMonitorWindow),keyEquivalent:"w")
        close.target=self
        close.keyEquivalentModifierMask = .command
        windowMenu.addItem(close)
        windowRoot.submenu=windowMenu
        menu.addItem(windowRoot)
        NSApp.mainMenu = menu
        NSApp.windowsMenu = windowMenu
    }

    private func exportRecord(requireKey:Bool=true) -> MonitorWindow? {
        guard monitorReady,!smokeMode,!stopping,let proc=server,proc.isRunning,
              let record=windows.values.first(where:{$0.primary}),
              record.view.url==origin.appendingPathComponent("observatory"),
              (!requireKey || NSApp.keyWindow === record.window),
              record.window.isVisible,!record.window.isMiniaturized else {return nil}
        return record
    }
    func menuWillOpen(_ menu:NSMenu) {
        if menu.title=="File" {updateExportItem()}
        if menu.title=="View" {updatePauseItem()}
    }
    private func updateExportItem() {
        if let record=exportRecord() {exportItem?.isEnabled = !exportBusy && record.window.attachedSheet==nil}
        else {exportItem?.isEnabled=false}
    }
    private func exportNotice(_ record:MonitorWindow,_ message:String) {
        guard !stopping,windows[ObjectIdentifier(record.window)]?.view === record.view,record.window.attachedSheet==nil else{return}
        let alert=NSAlert();alert.messageText="Session summary unavailable";alert.informativeText=message
        alert.addButton(withTitle:"OK");alert.beginSheetModal(for:record.window)
    }
    @objc private func exportSessionSummary() {
        guard !exportBusy,let record=exportRecord(),record.window.attachedSheet==nil else{return}
        exportBusy=true;updateExportItem()
        // UUID is app-generated. No page-driven native handler or automatic
        // destination exists. Capture a fresh numeric snapshot at the click.
        record.view.evaluateJavaScript("typeof exportSessionSummary==='function' ? exportSessionSummary('\(instanceID)') : null") { [weak self] result,error in
            guard let self else{return}
            guard let current=self.exportRecord(),current.view===record.view,record.window.attachedSheet==nil else {
                self.exportBusy=false;self.updateExportItem();return
            }
            guard error==nil,let text=result as? String,let data=SessionSummaryExport.sanitized(text) else {
                self.exportBusy=false;self.updateExportItem();self.exportNotice(record,"Wait for a fresh local session or explicit server metrics, then try again.");return
            }
            let save=NSSavePanel()
            save.allowedContentTypes=[.json];save.canCreateDirectories=true
            save.nameFieldStringValue="AI Brain Visualiser Session Summary.json"
            save.message="Save only aggregate usage and reporting coverage. No model names, request history or conversation text."
            save.beginSheetModal(for:record.window) { [weak self] response in
                guard let self else{return}
                defer {self.exportBusy=false;self.updateExportItem()}
                guard response == .OK,let still=self.exportRecord(requireKey:false),still.view===record.view else{return}
                do {
                    if try !SessionSummaryExport.writeIfConfirmed(data,to:save.url,confirmed:true) {
                        self.exportNotice(record,"Choose a local JSON file and try again.")
                    }
                } catch {self.exportNotice(record,"The chosen file could not be saved. Try a writable folder.")}
            }
        }
    }

    private func pauseRecord() -> MonitorWindow? {
        guard monitorReady,!stopping,!smokeMode,let child=server,child.isRunning,let window=NSApp.keyWindow,
              let record=windows[ObjectIdentifier(window)],window.isVisible,!window.isMiniaturized,window.attachedSheet==nil
        else{return nil}
        var expected=URLComponents(url:origin.appendingPathComponent("observatory"),resolvingAgainstBaseURL:false)!
        if !record.primary {expected.queryItems=[URLQueryItem(name:"view",value:"secondary")]}
        guard record.view.url==expected.url else{return nil}
        return record
    }
    private func updatePauseItem(){
        let record=pauseRecord()
        let paused=record.map{pausedWindows.contains(ObjectIdentifier($0.window))} ?? false
        pauseVisualItem?.title=paused ? "Resume Visualisation":"Pause Visualisation"
        pauseVisualItem?.isEnabled=record != nil
    }
    @objc private func toggleVisualPause(){
        guard let record=pauseRecord() else{return}
        let key=ObjectIdentifier(record.window),paused = !pausedWindows.contains(key)
        if paused {pausedWindows.insert(key)} else {pausedWindows.remove(key)}
        record.view.evaluateJavaScript("if(typeof setRenderPaused==='function')setRenderPaused(\(paused ? "true" : "false"))",completionHandler:nil)
        updatePauseItem()
    }

    // Never close an arbitrary key window, alert, hidden window, or another
    // application's window. The existing delegate handles last-window shutdown.
    @objc private func closeActiveMonitorWindow() {
        _ = closeOwnedMonitorWindow(NSApp.keyWindow)
    }

    @discardableResult private func closeOwnedMonitorWindow(_ window:NSWindow?) -> Bool {
        guard !stopping,let window,windows[ObjectIdentifier(window)] != nil else {return false}
        window.performClose(nil)
        return true
    }

    private func prepareMenuBarMonitor() {
        guard !smokeMode, menuBarMonitor == nil else { return }
        menuBarMonitor = MenuBarMonitor(origin:origin, instanceID:instanceID, openApp:{ [weak self] in
            guard let self, !self.stopping else { return }
            self.focusExistingWindow()
        }, onDisable:{ [weak self] in
            self?.menuBarDisabled()
        }, onToggleWindowless:{ [weak self] in
            self?.toggleWindowlessMonitoring()
        }, onQuit:{ [weak self] in
            guard let self,!self.stopping else{return}
            NSApp.terminate(nil)
        })
        menuBarToggle?.isEnabled = menuBarMonitor != nil
        if UserDefaults.standard.bool(forKey:MenuBarMonitor.preferenceKey) { menuBarMonitor?.enable() }
        syncMenuBarToggle()
    }

    private func syncMenuBarToggle() {
        let enabled = menuBarMonitor?.isEnabled == true
        menuBarToggle?.state = enabled ? .on : .off
        menuBarToggle?.title = enabled ? (windows.isEmpty ? "Hide Monitor and Quit":"Hide Menu Bar Monitor") : "Show Menu Bar Monitor"
        menuBarMonitor?.updateWindowless(keep:windowlessPolicy.optedIn,hasWindows:!windows.isEmpty)
    }

    private func shouldKeepMonitorWithoutWindows() -> Bool {
        guard !stopping else{return false}
        if smokeMode {
            guard windowlessSmoke else{return false}
            return windowlessPolicy.shouldKeepAlive(monitorEnabled:smokeWindowlessEnabled,
                                                    monitorReady:monitorReady,childRunning:server?.isRunning == true)
        }
        return windowlessPolicy.shouldKeepAlive(monitorEnabled:menuBarMonitor?.isEnabled == true,
                                                monitorReady:monitorReady,childRunning:server?.isRunning == true)
    }
    private func terminateIfWindowless() {
        guard windows.isEmpty,!stopping,!shouldKeepMonitorWithoutWindows() else{return}
        DispatchQueue.main.async { [weak self] in
            guard let self,self.windows.isEmpty,!self.stopping,!self.shouldKeepMonitorWithoutWindows() else{return}
            NSApp.terminate(nil)
        }
    }
    private func menuBarDisabled() {
        windowlessPolicy.monitorDisabled()
        UserDefaults.standard.set(false,forKey:MenuBarMonitor.preferenceKey)
        syncMenuBarToggle()
        terminateIfWindowless()
    }
    private func toggleWindowlessMonitoring() {
        guard !stopping,!smokeMode,menuBarMonitor?.isEnabled == true else{return}
        windowlessPolicy.toggle(monitorEnabled:true)
        syncMenuBarToggle()
        terminateIfWindowless()
    }

    @objc private func toggleMenuBarMonitor() {
        guard !stopping, !smokeMode, let monitor = menuBarMonitor else { return }
        if monitor.isEnabled {
            monitor.disable();menuBarDisabled()
        } else {
            monitor.enable()
            UserDefaults.standard.set(true,forKey:MenuBarMonitor.preferenceKey)
            syncMenuBarToggle()
        }
    }

    private func stopMenuBarMonitor() {
        menuBarMonitor?.shutdown()
        windowlessPolicy.monitorDisabled()
        menuBarMonitor = nil
        menuBarToggle?.isEnabled = false
        syncMenuBarToggle()
    }

    private func isolatedEnvironment() -> [String:String] {
        var env=ProcessInfo.processInfo.environment
        for key in Array(env.keys) where key.hasPrefix("PYTHON") || key.hasPrefix("DYLD_") || ["VIRTUAL_ENV","CONDA_PREFIX","__PYVENV_LAUNCHER__"].contains(key) { env.removeValue(forKey:key) }
        // Never import historical metadata from an ambient environment variable.
        env.removeValue(forKey:"OBSERVATORY_RESTORE_STATE")
        if releaseRuntime {env["PATH"]="/usr/bin:/bin:/usr/sbin:/sbin"}
        return env
    }

    // Finder does not reliably inherit a shell PATH. Resolve the installed
    // interpreter at runtime, without shipping a build machine's absolute path.
    private func resolvePython() -> URL? {
        let fm=FileManager.default
        func compatible(_ url:URL)->Bool {
            let probe=Process()
            probe.executableURL=url
            probe.arguments=ObservatoryPythonResolver.probeArguments
            probe.environment=isolatedEnvironment()
            probe.standardOutput=FileHandle.nullDevice
            probe.standardError=FileHandle.nullDevice
            do {try probe.run();probe.waitUntilExit();return probe.terminationStatus==0}
            catch {return false}
        }
        if let bundled=Bundle.main.resourceURL?.appendingPathComponent("runtime/python/bin/python3"),
           fm.isExecutableFile(atPath:bundled.path),compatible(bundled) {
            return bundled
        }
        // A recipient build must never fall back to a host toolchain.
        if releaseRuntime {return nil}
        func developerToolsAvailable()->Bool {
            let check=Process()
            check.executableURL=URL(fileURLWithPath:"/usr/bin/xcode-select")
            check.arguments=["-p"]
            check.standardOutput=FileHandle.nullDevice;check.standardError=FileHandle.nullDevice
            do {try check.run();check.waitUntilExit();return check.terminationStatus==0}
            catch {return false}
        }
        return ObservatoryPythonResolver.select(
            candidates:ObservatoryPythonResolver.candidates(path:ProcessInfo.processInfo.environment["PATH"] ?? ""),
            isExecutable:fm.isExecutableFile(atPath:),developerToolsAvailable:developerToolsAvailable,probe:compatible)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(smokeMode ? .prohibited : .regular)
        let file = Bundle.main.resourceURL!
        if let icon = NSImage(contentsOf: file.appendingPathComponent("AppIcon.png")) { NSApp.applicationIconImage = icon }
        _ = makeMonitorWindow(primary:true,show:!smokeMode)
        do {
            guard let python = resolvePython() else {
                fail(releaseRuntime ? "The bundled native Python runtime is missing or incompatible. Obtain a complete, verified AI Brain Visualiser app." : "Install a native Apple Silicon (universal2) Python 3.9 or newer from python.org/downloads/macos, then reopen the app. Finder may not see custom Terminal environments.")
                return
            }
            let process = Process()
            process.executableURL = python
            process.arguments = ["-I","-B",file.appendingPathComponent("gemma-monitor.py").path,
                                 "--port",String(port),"--upstream-port",String(upstreamPort),
                                 "--instance-id",instanceID,"--display-name",displayName]
            process.environment=isolatedEnvironment()
            process.currentDirectoryURL = file
            // The UI never consumes stdout/stderr. Discard both to avoid
            // deadlock on a full pipe and retaining request-related error text.
            process.standardOutput=FileHandle.nullDevice
            process.standardError=FileHandle.nullDevice
            process.terminationHandler = { [weak self] proc in
                DispatchQueue.main.async {
                    guard let self = self, !self.stopping else {return}
                    self.fail("Local monitor stopped (exit code \(proc.terminationStatus)). If the local monitor port is in use, close the earlier monitor and reopen this app.")
                }
            }
            try process.run()
            server = process
            probe(attempts:35)
        } catch {
            fail("Could not start Python: \(error.localizedDescription)")
        }
    }

    @discardableResult private func makeMonitorWindow(primary:Bool,show:Bool) -> MonitorWindow {
        windowSerial += 1
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:1200,height:850),
                              styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title = primary ? displayName : "\(displayName) — View \(windowSerial)"
        window.delegate=self
        window.isReleasedWhenClosed=false
        window.minSize=NSSize(width:480,height:560)
        window.center()
        if !primary,let previous=windows.values.first?.window {
            let offset:CGFloat=24*CGFloat((windowSerial-1)%5)
            window.setFrameTopLeftPoint(NSPoint(x:previous.frame.minX+offset,y:previous.frame.maxY-offset))
        }
        let config=WKWebViewConfiguration()
        // Only the primary view persists user preferences. Additional views
        // have independent camera/theme/fullscreen state and no saved model selection.
        if smokeMode || !primary {config.websiteDataStore = .nonPersistent()}
        let view=WKWebView(frame:window.contentView!.bounds,configuration:config)
        view.navigationDelegate=self;view.autoresizingMask=[.width,.height];window.contentView=view
        let record=MonitorWindow(window:window,view:view,primary:primary)
        let key=ObjectIdentifier(window)
        windows[key]=record
        lastActiveWindow=key
        syncMenuBarToggle()
        if monitorReady {loadMonitor(record)}
        else {view.loadHTMLString("<html><body style='background:#06101c;color:#aeefff;font:18px system-ui;padding:30px'>Starting local AI monitor…</body></html>",baseURL:nil)}
        if show {window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)}
        return record
    }

    private func loadMonitor(_ record:MonitorWindow) {
        var parts=URLComponents(url:origin.appendingPathComponent("observatory"),resolvingAgainstBaseURL:false)!
        if !record.primary {parts.queryItems=[URLQueryItem(name:"view",value:"secondary")]}
        record.view.load(URLRequest(url:parts.url!))
    }

    @objc private func createAdditionalWindow() {
        guard monitorReady,!stopping,!smokeMode else {return}
        _ = makeMonitorWindow(primary:!windows.values.contains(where:{$0.primary}),show:true)
    }

    private func focusExistingWindow() {
        NSApp.unhide(nil)
        let key=NSApp.keyWindow.map(ObjectIdentifier.init)
        let target=key.flatMap{windows[$0]} ?? lastActiveWindow.flatMap{windows[$0]} ?? windows.values.first
        guard let target else {
            if shouldKeepMonitorWithoutWindows() {_ = makeMonitorWindow(primary:true,show:!smokeMode)}
            return
        }
        if target.window.isMiniaturized {target.window.deminiaturize(nil)}
        target.window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }

    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool)->Bool {
        if !hasVisibleWindows && monitorReady && !stopping {focusExistingWindow()}
        return true
    }

    func windowDidBecomeKey(_ notification:Notification) {
        guard let window=notification.object as? NSWindow,windows[ObjectIdentifier(window)] != nil else{return}
        lastActiveWindow=ObjectIdentifier(window)
        syncVisibility()
    }
    func windowDidResignKey(_ notification:Notification) {syncVisibility()}
    func applicationDidBecomeActive(_ notification:Notification) {syncVisibility()}
    func applicationDidResignActive(_ notification:Notification) {syncVisibility()}

    func windowWillClose(_ notification:Notification) {
        guard let window=notification.object as? NSWindow else{return}
        let key=ObjectIdentifier(window)
        pausedWindows.remove(key)
        if let record=windows.removeValue(forKey:key) {
            record.view.evaluateJavaScript("if(typeof setRenderVisibility==='function')setRenderVisibility(false)",completionHandler:nil)
            record.view.stopLoading()
            record.view.navigationDelegate=nil
            // Explicitly detach the content even if AppKit retains a closed
            // NSWindow; the windowless monitor must own no idle WKWebView.
            window.contentView=nil
        }
        if lastActiveWindow==key {lastActiveWindow=windows.keys.first}
        updateExportItem();updatePauseItem();syncMenuBarToggle()
        // Default close-to-quit is unchanged. Only a deliberate session
        // opt-in with a visible status item keeps the same child alive.
        // Every closed WKWebView is destroyed, even in windowless mode.
        terminateIfWindowless()
    }

    private func probe(attempts:Int) {
        guard !stopping, let process = server, process.isRunning else { return }
        var req = URLRequest(url:origin.appendingPathComponent("monitor/state"))
        req.timeoutInterval=1
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let expectedURL=req.url
        probeSession.dataTask(with:req) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self=self, !self.stopping, let proc=self.server, proc.isRunning else {return}
                if error==nil,let http=response as? HTTPURLResponse,http.statusCode==200,http.url==expectedURL,
                   let data=data,
                   let obj=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
                   obj["version"] as? String == "gemma-native-1",
                   obj["instance_id"] as? String == self.instanceID {
                    if self.smokeMode, MenuBarSnapshot.decode(data, instanceID:self.instanceID) == nil { self.fail("Owned monitor menu-bar metadata schema mismatch"); return }
                    self.monitorReady=true
                    self.newWindowItem?.isEnabled = !self.smokeMode
                    self.prepareMenuBarMonitor()
                    for record in self.windows.values {self.loadMonitor(record)}
                } else if attempts>0 {
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.2) {self.probe(attempts:attempts-1)}
                } else {
                    self.fail("This app’s own local monitor did not respond on port \(self.port). Close any previous monitor instance and try again.")
                }
            }
        }.resume()
    }

    private func fail(_ message:String) {
        guard !stopping else {return}
        stopping=true
        newWindowItem?.isEnabled=false
        probeSession.invalidateAndCancel()
        stopMenuBarMonitor()
        if let child=server, child.isRunning {child.terminate();child.waitUntilExit()}
        if smokeMode {fputs("SMOKE FAIL: \(message)\n",stderr);exit(1)}
        let alert=NSAlert()
        alert.messageText=displayName
        alert.informativeText=message
        alert.alertStyle = .warning
        alert.addButton(withTitle:"Quit")
        alert.runModal()
        NSApp.terminate(nil)
    }

    private func syncVisibility(_ notification:Notification?=nil) {
        guard !stopping else {return}
        updateExportItem();updatePauseItem()
        let targets:[MonitorWindow]
        if let window=notification?.object as? NSWindow {
            targets=windows[ObjectIdentifier(window)].map{[$0]} ?? []
        } else {targets=Array(windows.values)}
        for record in targets {
            let window=record.window
            let visible=window.isVisible && !window.isMiniaturized && !NSApp.isHidden && window.occlusionState.contains(.visible)
            let foreground=window.isKeyWindow && NSApp.isActive
            let paused=pausedWindows.contains(ObjectIdentifier(window))
            record.view.evaluateJavaScript("if(typeof setRenderPaused==='function')setRenderPaused(\(paused ? "true" : "false")); if (typeof setRenderForeground === 'function') setRenderForeground(\(foreground ? "true" : "false")); if (typeof setRenderVisibility === 'function') setRenderVisibility(\(visible ? "true" : "false"));",completionHandler:nil)
        }
    }
    func windowDidChangeOcclusionState(_ notification:Notification) {syncVisibility(notification)}
    func windowDidMiniaturize(_ notification:Notification) {syncVisibility(notification)}
    func windowDidDeminiaturize(_ notification:Notification) {syncVisibility(notification)}
    func applicationDidHide(_ notification:Notification) {syncVisibility()}
    func applicationDidUnhide(_ notification:Notification) {syncVisibility()}
    /// One native, read-only Launch Services hint per primary page load.
    /// No paths, process lists, command execution, server start or port probe.
    /// Registration is a hint about GUI presence, not execution or API readiness.
    private func runtimePresenceHints() -> [String:[String:Bool]] {
        let identifiers=["ollama":"com.electron.ollama","lmstudio":"ai.elementlabs.lmstudio"]
        return identifiers.mapValues { identifier in
            let located=NSWorkspace.shared.urlForApplication(withBundleIdentifier:identifier)
            let registered=located.flatMap { Bundle(url:$0)?.bundleIdentifier } == identifier
            let running=NSRunningApplication.runningApplications(withBundleIdentifier:identifier).contains { !$0.isTerminated }
            return ["installed":registered,"running":running]
        }
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
        syncVisibility()
        if !smokeMode,webView === primaryView,webView.url==origin.appendingPathComponent("observatory"),
           let data=try? JSONSerialization.data(withJSONObject:runtimePresenceHints()),
           let json=String(data:data,encoding:.utf8) {
            // Fixed keys and booleans only. External webpages cannot receive
            // the hint; the app's own primary UI may choose to display it.
            webView.evaluateJavaScript("if(typeof setNativeRuntimePresence==='function')setNativeRuntimePresence(\(json));",completionHandler:nil)
        }
        if smokeMode,!smokeStarted,webView === primaryView,webView.url?.path=="/observatory" {
            smokeStarted=true
            DispatchQueue.main.asyncAfter(deadline:.now()+2.4){[weak self] in
                guard let self else{return}
                if self.windowlessSmoke {self.finishWindowlessSmoke()} else if self.multiWindowSmoke {self.finishMultiWindowSmoke()} else {self.finishSmoke()}
            }
        }
    }

    private func finishWindowlessSmoke() {
        guard smokeMode,windowlessSmoke,menuBarMonitor==nil,menuBarToggle?.isEnabled==false,
              windows.count==1,let primary=windows.values.first(where:{$0.primary}),let child=server,child.isRunning,
              applicationShouldTerminateAfterLastWindowClosed(NSApp) else {fail("Windowless default/ownership failed");return}
        let pid=child.processIdentifier
        smokeWindowlessEnabled=true;windowlessPolicy.toggle(monitorEnabled:true)
        guard !applicationShouldTerminateAfterLastWindowClosed(NSApp),closeOwnedMonitorWindow(primary.window),
              windows.isEmpty,primary.window.contentView !== primary.view,primary.view.navigationDelegate==nil,
              child.isRunning else {fail("Windowless close failed or WKWebView not detached");return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.6){[weak self] in
            guard let self,self.windows.isEmpty,self.server?.processIdentifier==pid,child.isRunning,
                  self.menuBarMonitor==nil else {self?.fail("Windowless child terminated or status item appeared");return}
            self.focusExistingWindow()
            guard self.windows.count==1,let replacement=self.windows.values.first(where:{$0.primary}),
                  replacement.view !== primary.view,self.server?.processIdentifier==pid,
                  !replacement.window.isVisible else {self.fail("Windowless reopen failed or shown");return}
            DispatchQueue.main.asyncAfter(deadline:.now()+1.5){[weak self] in
                guard let self else{return}
                replacement.view.evaluateJavaScript("typeof render==='function' && secondaryWindow===false"){[weak self] result,error in
                    guard let self,error==nil,result as? Bool==true,self.closeOwnedMonitorWindow(replacement.window),
                          self.windows.isEmpty,replacement.window.contentView !== replacement.view,
                          replacement.view.navigationDelegate==nil,child.isRunning else {self?.fail("Replacement primary/last detach failed");return}
                    // The test simulates opting out rather than calling the
                    // preference-writing menu action; normal termination path.
                    self.windowlessPolicy.toggle(monitorEnabled:true);self.smokeWindowlessEnabled=false
                    guard self.applicationShouldTerminateAfterLastWindowClosed(NSApp),self.menuBarMonitor==nil else {self.fail("Opt-out did not restore quit");return}
                    self.windowlessSmokeCompleted=true
                    self.terminateIfWindowless()
                }
            }
        }
    }

    private func finishMultiWindowSmoke() {
        guard let primary=windows.values.first(where:{$0.primary}),let child=server,child.isRunning,
              windows.count==1 else {fail("Missing owned primary monitor");return}
        // Verify real menu action wiring without touching the system clipboard.
        guard let view=NSApp.mainMenu?.item(withTitle:"View")?.submenu,
              let pauseItem=view.item(withTitle:"Pause Visualisation"),pauseItem.action==#selector(toggleVisualPause),
              pauseItem.target===self,!pauseItem.isEnabled else {fail("Visual pause menu scope failed");return}
        guard let file=NSApp.mainMenu?.item(withTitle:"File")?.submenu,
              let export=file.item(withTitle:"Export Session Summary…"),export.action==#selector(exportSessionSummary),
              export.target===self,!export.isEnabled else {fail("Session export menu scope failed");return}

        guard let edit=NSApp.mainMenu?.item(withTitle:"Edit")?.submenu,
              let close=NSApp.windowsMenu?.item(withTitle:"Close Window"),
              close.action == #selector(closeActiveMonitorWindow),
              close.keyEquivalent == "w",close.keyEquivalentModifierMask == .command,
              close.target === self,!closeOwnedMonitorWindow(nil) else {fail("Keyboard menu wiring or scope failed");return}
        for (title,selector,key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            guard let item=edit.item(withTitle:title),item.target==nil,
                  item.action==NSSelectorFromString(selector),item.keyEquivalent==key,
                  item.keyEquivalentModifierMask == .command else {fail("Edit responder wiring failed: \(title)");return}
        }
        let pid=child.processIdentifier
        let secondary=makeMonitorWindow(primary:false,show:false)
        DispatchQueue.main.asyncAfter(deadline:.now()+2.0){[weak self] in
            guard let self else{return}
            guard self.windows.count==2,self.server?.processIdentifier==pid,self.server?.isRunning==true else {self.fail("New window started a different monitor");return}
            primary.view.evaluateJavaScript("setMode('ultron');setFullScreen(true);setZoom(1.5);JSON.stringify([visualMode,fullScreen,zoomTarget,secondaryWindow,el('windowFocusSection').hidden,el('modelSelect').disabled])"){result,error in
                guard error==nil,result as? String=="[\"ultron\",true,1.5,false,true,false]" else {self.fail("Primary camera state not available");return}
                secondary.view.evaluateJavaScript("JSON.stringify([visualMode,fullScreen,zoomTarget,location.search,secondaryWindow,el('windowFocusSection').hidden,el('modelSelect').disabled,el('connectDetails').hidden,el('otherDiscovery').hidden])"){result,error in
                    guard error==nil,result as? String=="[\"jarvis\",false,1,\"?view=secondary\",true,false,true,true,true]" else {self.fail("Additional window state not independent: \(String(describing:result))");return}
                    guard self.closeOwnedMonitorWindow(primary.window) else {self.fail("Could not close primary owned window");return}
                    guard self.windows.count==1,self.server?.processIdentifier==pid,self.server?.isRunning==true,
                          self.applicationShouldTerminateAfterLastWindowClosed(NSApp) else {self.fail("Closing primary terminated shared monitor");return}
                    secondary.view.evaluateJavaScript("typeof render==='function'"){result,error in
                        guard error==nil,result as? Bool==true else {self.fail("Remaining window no longer functional");return}
                        // Restore primary configuration access through a new
                        // window after the original primary is closed.
                        let replacement=self.makeMonitorWindow(primary:true,show:false)
                        guard self.windows.count==2,self.server?.processIdentifier==pid else {self.fail("Replacement primary started another monitor");return}
                        guard self.closeOwnedMonitorWindow(replacement.window) else {self.fail("Could not close replacement owned window");return}
                        guard self.windows.count==1,child.isRunning else {self.fail("Closing replacement ended active monitor");return}
                        self.multiWindowSmokeCompleted=true
                        guard self.closeOwnedMonitorWindow(secondary.window) else {self.fail("Could not close last owned window");return}
                    }
                }
            }
        }
    }

    private func finishSmoke() {
        // Real signed bundle starts its own monitor and WebKit page invisibly.
        // The test never submits an inference or changes an Ollama setting.
        let js="""
        JSON.stringify({title:document.title, note:document.getElementById('modelSetupNote').textContent,
        model:document.getElementById('modelSelect').value,
        choices:Array.from(document.getElementById('modelSelect').options).map(x=>x.value).filter(Boolean),
        route:document.getElementById('routeCoverage').textContent,guidedSetupAvailable:typeof setNativeRuntimePresence==='function'&&!!document.getElementById('guidedSetup'),deviceResources:['deviceCPU','deviceRAM','deviceRX','deviceTX'].map(id=>document.getElementById(id)?.textContent??null),visualisers:[document.getElementById('jarvisMode').textContent,document.getElementById('ultronMode').textContent]})
        """
        guard let view=primaryView else {fail("Primary window unavailable");return}
        view.evaluateJavaScript(js){[weak self] data,error in
            guard let self=self else{return}
            if let error=error {self.fail(error.localizedDescription);return}
            guard let value=data as? String,value.contains("title") else {self.fail("WebKit setup UI was not available");return}
            guard self.menuBarMonitor == nil, self.menuBarToggle?.isEnabled == false else {self.fail("Smoke must not create a menu bar monitor");return}
            print("SMOKE PASS "+value)
            self.stopping=true
            if let child=self.server,child.isRunning {child.terminate();child.waitUntilExit()}
            exit(0)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy)->Void) {
        guard let url=navigationAction.request.url else {decisionHandler(.cancel);return}
        if url.scheme=="about" || (url.scheme=="http" && url.host=="127.0.0.1" && url.port==port) {
            if url.path=="/observatory",let record=windows.values.first(where:{$0.view === webView}) {
                let secondary=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.contains(where:{$0.name=="view"&&$0.value=="secondary"}) == true
                guard secondary != record.primary else {decisionHandler(.cancel);return}
            }
            decisionHandler(.allow);return
        }
        // Only these fixed destinations are supported, and only on a user's
        // deliberate link click. No website or local app is opened automatically.
        if !smokeMode && navigationAction.navigationType == .linkActivated && windows.values.contains(where:{$0.view === webView && $0.primary}) {
            if url.absoluteString=="https://ollama.com/download/mac" {
                NSWorkspace.shared.open(url)
            } else if url.absoluteString=="observatory-action://open-ollama" {
                let candidates=[NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.electron.ollama"),
                                NSWorkspace.shared.urlForApplication(withBundleIdentifier:"ai.ollama.ollama"),
                                URL(fileURLWithPath:"/Applications/Ollama.app"),
                                FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Ollama.app")]
                if let target=candidates.compactMap({$0}).first(where:{FileManager.default.fileExists(atPath:$0.path)}) {
                    NSWorkspace.shared.open(target)
                } else {
                    webView.evaluateJavaScript("document.getElementById('modelSetupNote').textContent='Ollama app not found. Use Get Ollama for Mac.'",completionHandler:nil)
                }
            }
        }
        decisionHandler(.cancel)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { !shouldKeepMonitorWithoutWindows() }
    func applicationWillTerminate(_ notification:Notification) {
        stopping=true
        newWindowItem?.isEnabled=false
        probeSession.invalidateAndCancel()
        stopMenuBarMonitor()
        if let child=server,child.isRunning {child.terminate();child.waitUntilExit()}
        if windowlessSmoke {
            guard windowlessSmokeCompleted,windows.isEmpty,server?.isRunning==false,menuBarMonitor==nil else {fputs("SMOKE FAIL: premature windowless termination\n",stderr);exit(1)}
            print("WINDOWLESS PASS: opt-in detach all views, same owned monitor across reopen, opt-out shuts child; no menu UI/preferences")
        }
        if multiWindowSmoke {
            guard multiWindowSmokeCompleted,windows.isEmpty,server?.isRunning==false else {fputs("SMOKE FAIL: premature multi-window termination\n",stderr);exit(1)}
            print("MULTI WINDOW PASS: one owned monitor, independent views, replacement primary, final closed window shut down child")
        }
    }
}
let app = NSApplication.shared
let args=CommandLine.arguments
let controller:Observatory
if args.count>1,["--smoke-test","--multi-window-smoke-test","--windowless-monitor-smoke-test"].contains(args[1]) {
    guard args.count==4,let port=Int(args[2]),let upstream=Int(args[3]),(1024...65535).contains(port),(1024...65535).contains(upstream),port != upstream else {
        fputs("Invalid smoke-test arguments.\n",stderr);exit(2)
    }
    controller=Observatory(port:port,upstream:upstream,smoke:true,multiWindowSmoke:args[1]=="--multi-window-smoke-test",windowlessSmoke:args[1]=="--windowless-monitor-smoke-test")
} else {controller=Observatory()}
app.delegate = controller
controller.installApplicationMenu()
app.run()
