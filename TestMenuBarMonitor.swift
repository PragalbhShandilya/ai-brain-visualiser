import AppKit
import SwiftUI
import SwiftUI

@main
struct TestMenuBarMonitor {
    @MainActor static func main() throws {
        let base: [String:Any] = [
            "version":"gemma-native-1","instance_id":"owned-app","provider":"ollama","model":"qwen:7b",
            "model_ready":true,"connected":true,"active":[],"recent":[],
            "runner":["active":false,"available":true],"total_input":0,"total_output":0,
            "input_reports":0,"output_reports":0,"finished":0,"counts_missing":0,"ai_power":["watts":NSNull()]
        ]
        func snapshot(_ extras: [String:Any] = [:], identity: String = "owned-app") throws -> MenuBarSnapshot? {
            try MenuBarSnapshot.decode(JSONSerialization.data(withJSONObject:base.merging(extras){_,b in b}),instanceID:identity)
        }
        func show(_ extras:[String:Any] = [:]) throws -> MenuBarPresentation { .make(try snapshot(extras)!) }
        let idle = try show()
        precondition(idle.status == "No observed activity" && idle.summary.input == nil && idle.summary.output == nil && idle.title == "Ollama")
        precondition(idle.summary.uplift == "—" && idle.summary.inputShare == nil)
        precondition(idle.statusItemTitle(hasIcon: true).isEmpty && idle.statusItemTitle(hasIcon: false) == "Ollama")
        precondition(MenuBarPresentation.unavailable.statusItemTitle(hasIcon: true) == "—")
        let zero = try show(["finished":1,"input_reports":1,"output_reports":1])
        precondition(zero.summary.input == 0 && zero.summary.output == 0 && zero.summary.inputShare == nil)
        let offline = try show(["connected":false, "finished":1,"input_reports":1,"total_input":20])
        precondition(offline.status == "Ollama offline" && offline.summary.input == nil && offline.summary.output == nil && offline.summary.coverage.contains("unavailable"))
        let awaiting = try show(["active":[["model_match":true,"fragments":0,"live_packets":0]]])
        precondition(awaiting.status == "Awaiting model output")
        let runner = try show(["runner":["active":true,"available":true]])
        precondition(runner.status.contains("activity only") && runner.summary.speed == nil)
        let stream: [String:Any]  = ["model_match":true,"fragments":5,"live_packets":4,"live_tokens":10,"elapsed":3.0,"first":1.0,"progress_age":0.1]
        let current = try show(["active":[stream],"ai_power":["watts":4.2]])
        precondition(current.status == "Observed routed stream" && current.summary.speed?.reading == "5.0 events/s" && current.summary.uplift == "4.2 W" && current.title.hasPrefix("Ollama "))
        precondition(current.statusItemTitle(hasIcon: true) == "5.0 events/s" && current.statusItemTitle(hasIcon: false).hasPrefix("Ollama "))
        let stalled = try show(["active":[stream.merging(["progress_age":20.0]){_,b in b}]])
        precondition(stalled.summary.speed == nil && stalled.summary.uplift == "—" && stalled.status == "Awaiting further stream progress")
        let concurrent = try show(["active":[stream.merging(["progress_age":20.0]){_,b in b},stream],"ai_power":["watts":4.2]])
        precondition(concurrent.status == current.status && concurrent.summary.speed?.reading == current.summary.speed?.reading && concurrent.title == current.title)
        let externalOnly = try show(["llama_metrics":["active_requests":3,"queued_requests":2,"processed_output":500]])
        precondition(externalOnly.title == idle.title && externalOnly.summary.input == nil && externalOnly.summary.output == nil && externalOnly.status == idle.status && externalOnly.summary.uplift == idle.summary.uplift)
        let rejected = try show(["active":[stream.merging(["model_match":false]){_,b in b}],"ai_power":["watts":99.0]])
        precondition(rejected.status == "Model mismatch • counts excluded" && rejected.summary.uplift == idle.summary.uplift)
        let historic = try show(["input_reports":1,"total_input":22,"finished":2,"counts_missing":1,
                                 "recent":[["status":"complete","model_match":true,"output":10,"elapsed":2.0]]])
        precondition(historic.summary.input == 22 && historic.summary.output == nil && historic.summary.coverage.contains("1/2") && historic.summary.speed?.reading == "5.0 tokens/s" && historic.summary.speed?.kind == .wall)
        let unavailable = try show(["runner":["active":false,"available":false]])
        precondition(unavailable.status == "Activity attribution unavailable")
        let unknownMatch = try show(["active":[["fragments":5,"live_packets":4]]])
        precondition(unknownMatch.status == idle.status)
        let device:[String:Any] = ["cpu_percent":12.4,"memory_used_bytes":8*1073741824.0,"memory_total_bytes":16*1073741824.0,"network_rx_bytes_s":2500.0,"network_tx_bytes_s":1500000.0,"age":0.3]
        let res=try show(["resources":device])
        precondition(res.summary.cpu == "12%" && res.summary.ram == "8.0/16 GiB" && res.download == "2.5 KB/s" && res.upload == "1.5 MB/s")
        let offlineRes=try show(["connected":false,"resources":device])
        precondition(offlineRes.summary.cpu == res.summary.cpu && offlineRes.summary.ram == res.summary.ram && offlineRes.download == res.download && offlineRes.upload == res.upload)
        let stale=try show(["resources":device.merging(["age":10.0]){_,b in b}])
        precondition(stale.summary.cpu == "—" && stale.summary.ram == "—" && stale.download == "—" && stale.upload == "—")
        let absurd=try show(["resources":device.merging(["cpu_percent":101.0,"memory_used_bytes":99e9,"network_tx_bytes_s":-1.0]){_,b in b}])
        precondition(absurd.summary.cpu == "—" && absurd.summary.ram == "—" && absurd.upload == "—")
        let complete = try show(["input_reports":2,"output_reports":2,"total_input":30,"total_output":10,"finished":2,
                                 "recent":[["status":"complete","model_match":true,"output":10,"rate":8.0,"elapsed":2.0]]])
        precondition(complete.summary.inputShare == 0.75 && complete.summary.speed?.kind == .native)
        precondition(complete.summary.speed?.reading == "8.0 tokens/s")
        let phases = try show(["active":[stream], "recent":[["status":"complete","model_match":true,"endpoint":"/api/chat","output":10,"rate":8.0,"prompt_rate":150.0,"elapsed":2.0]]])
        precondition(phases.summary.promptRate == 150 && phases.summary.generationRate == 8 && phases.summary.speed?.kind == .events)
        let compatible = try show(["recent":[["status":"complete","model_match":true,"endpoint":"/v1/chat/completions","output":10,"rate":8.0,"prompt_rate":150.0,"elapsed":2.0]]])
        precondition(compatible.summary.promptRate == nil && compatible.summary.generationRate == nil)
        let icon = MenuBarMonitor.statusBrainIcon()
        precondition(icon.isTemplate && icon.size == NSSize(width:22,height:22))
        let partial = try show(["input_reports":2,"output_reports":1,"total_input":30,"total_output":10,"finished":2,"counts_missing":1])
        precondition(partial.summary.inputShare == nil && partial.summary.compactCoverage.contains("1/2"))
        let foreign = try show(["provider":"lmstudio","active":[stream],"input_reports":1,"total_input":42])
        precondition(foreign.summary.activity == .unavailable && foreign.summary.input == nil && foreign.summary.speed == nil)
        let long = try show(["model":"example\n" + String(repeating:"a",count:100)])
        precondition(long.summary.model.count == 80 && !long.summary.model.contains("\n"))
        let wrongID = try snapshot(identity:"other")
        precondition(wrongID == nil)
        let wrongVersion = try snapshot(["version":"different"])
        precondition(wrongVersion == nil)
        let malformed = try snapshot(["input_reports":true])
        precondition(malformed == nil)
        precondition(MenuBarMonitor(origin:URL(string:"https://example.com")!,instanceID:"x",openApp:{},onDisable:{}) == nil)
        precondition(MenuBarMonitor(origin:URL(string:"http://127.0.0.1:54321")!,instanceID:"x",openApp:{},onDisable:{}) != nil)
        // Construct the production transient popover offscreen. Do not add
        // a status item, register real event monitors or start polling.
        var opened = 0, hidden = 0, toggled = 0, quit = 0
        let monitor = MenuBarMonitor(origin: URL(string: "http://127.0.0.1:54321")!, instanceID: "x",
                                     openApp: { opened += 1 }, onDisable: { hidden += 1 },
                                     onToggleWindowless: { toggled += 1 }, onQuit: { quit += 1 })!
        let popup = monitor.makePopover()
        let panel = popup.contentViewController as! NSHostingController<MonitorPopoverContent>
        precondition(!monitor.isEnabled && !popup.isShown && popup.behavior == .transient && popup.contentSize == MonitorPopoverContent.size)
        precondition(panel.rootView.keepTitle == "Keep Monitoring After Last Window Closes" && panel.rootView.hideTitle == "Hide Menu Bar Monitor")
        let willShow = Notification(name: NSPopover.willShowNotification, object: popup)
        let didShow = Notification(name: NSPopover.didShowNotification, object: popup)
        let willClose = Notification(name: NSPopover.willCloseNotification, object: popup)
        let didClose = Notification(name: NSPopover.didCloseNotification, object: popup)
        monitor.present(current)
        precondition(panel.rootView.value.summary.activity == .unavailable)
        monitor.popoverWillShow(willShow); monitor.popoverDidShow(didShow)
        precondition(monitor.popoverOpen && panel.rootView.value.summary.activity == .streaming)
        monitor.present(.unavailable)
        precondition(panel.rootView.value.summary.input == nil && panel.rootView.value.summary.speed == nil)
        monitor.popoverWillClose(willClose); monitor.popoverDidClose(didClose)
        precondition(!monitor.popoverOpen)
        monitor.present(idle)
        precondition(panel.rootView.value.summary.activity == .unavailable)
        monitor.popoverWillShow(willShow)
        precondition(monitor.popoverOpen && panel.rootView.value.summary.activity == .idle)
        monitor.updateWindowless(keep: true, hasWindows: false)
        precondition(panel.rootView.keepMonitoring && panel.rootView.hideTitle == "Hide Monitor and Quit")
        panel.rootView.onDismiss() // Escape command, dismiss without changing monitoring
        precondition(!monitor.popoverOpen && opened == 0 && hidden == 0 && toggled == 0 && quit == 0)
        monitor.popoverWillShow(willShow)
        panel.rootView.onOpen()
        precondition(opened == 1 && !monitor.popoverOpen)
        monitor.popoverWillShow(willShow); panel.rootView.onKeep()
        precondition(toggled == 1 && !monitor.popoverOpen)
        monitor.popoverWillShow(willShow); panel.rootView.onQuit()
        precondition(quit == 1 && !monitor.popoverOpen)
        monitor.popoverWillShow(willShow); panel.rootView.onHide()
        precondition(hidden == 1 && !monitor.popoverOpen)
        // Real screen-coordinate policy: inside popover stays open, the icon
        // toggles, and every other screen point dismisses without interception.
        let menuRect = NSRect(x: 100, y: 200, width: 352, height: 450)
        let iconRect = NSRect(x: 400, y: 650, width: 24, height: 26)
        precondition(MonitorPopoverDismissal.classify(NSPoint(x: 150, y: 220), popover: menuRect, anchor: iconRect) == .inside)
        precondition(MonitorPopoverDismissal.classify(NSPoint(x: 412, y: 660), popover: menuRect, anchor: iconRect) == .anchor)
        precondition(MonitorPopoverDismissal.classify(NSPoint(x: 70, y: 220), popover: menuRect, anchor: iconRect) == .outside)
        precondition(MonitorPopoverDismissal.classify(NSPoint(x: -300, y: 90), popover: menuRect, anchor: iconRect) == .outside)
        precondition(MonitorPopoverDismissal.classify(NSPoint(x: 100, y: 200), popover: nil, anchor: nil) == .outside)
        // Native NSEvent objects enter the actual production local handler.
        // No synthetic events are posted to the system or another app.
        func mouse(_ point: NSPoint, _ type: NSEvent.EventType = .leftMouseDown) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 12, windowNumber: 0,
                               context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        func key(_ code: UInt16, _ characters: String) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 13, windowNumber: 0,
                             context: nil, characters: characters, charactersIgnoringModifiers: characters,
                             isARepeat: false, keyCode: code)!
        }
        var dismissals: [Bool] = []
        let inside = mouse(NSPoint(x: 150, y: 220))
        precondition(MonitorPopoverDismissal.handleLocal(inside, popover: menuRect, anchor: iconRect) { anchor, _ in dismissals.append(anchor) } === inside)
        precondition(dismissals.isEmpty)
        let outside = mouse(NSPoint(x: 70, y: 220), .rightMouseDown)
        precondition(MonitorPopoverDismissal.handleLocal(outside, popover: menuRect, anchor: iconRect) { anchor, _ in dismissals.append(anchor) } === outside)
        precondition(dismissals == [false])
        let anchorEvent = mouse(NSPoint(x: 412, y: 660))
        precondition(MonitorPopoverDismissal.handleLocal(anchorEvent, popover: menuRect, anchor: iconRect) { anchor, timestamp in dismissals.append(anchor); precondition(timestamp == 12) } == nil)
        precondition(dismissals == [false, true])
        let unrelatedKey = key(0, "a")
        precondition(MonitorPopoverDismissal.handleLocal(unrelatedKey, popover: menuRect, anchor: iconRect) { anchor, _ in dismissals.append(anchor) } === unrelatedKey)
        precondition(dismissals == [false, true])
        let escape = key(53, "\u{1B}")
        precondition(MonitorPopoverDismissal.handleLocal(escape, popover: menuRect, anchor: iconRect) { anchor, timestamp in dismissals.append(anchor); precondition(timestamp == 13) } == nil)
        precondition(dismissals == [false, true, false])
        print("PASS native transient popover configuration, lifecycle, reopen, Escape action, four commands and actual NSEvent dispatch policy; inside passes, outside preserves click/focus, anchor and Escape close, unrelated keys pass; no system event posting")
        var policy=WindowlessMenuBarPolicy()
        precondition(!policy.shouldKeepAlive(monitorEnabled:true,monitorReady:true,childRunning:true))
        policy.toggle(monitorEnabled:false);precondition(!policy.optedIn)
        policy.toggle(monitorEnabled:true);precondition(policy.optedIn)
        precondition(policy.shouldKeepAlive(monitorEnabled:true,monitorReady:true,childRunning:true))
        for flags in [(false,true,true),(true,false,true),(true,true,false)] {
            precondition(!policy.shouldKeepAlive(monitorEnabled:flags.0,monitorReady:flags.1,childRunning:flags.2))
        }
        policy.monitorDisabled();precondition(!policy.optedIn)
        policy.toggle(monitorEnabled:true);policy.toggle(monitorEnabled:true);precondition(!policy.optedIn)
        print("PASS windowless policy: default quit, explicit session opt-in, alive owned monitor only, disable/opt-out terminates.")
        print("PASS: menu’s Ollama-only labels, concurrent fresh-stream selection, external aggregate isolation, metadata and safety cases; no UI shown or polling started")
    }
}
