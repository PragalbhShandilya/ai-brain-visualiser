import AppKit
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
        // Construct the actual menu offscreen. Do not enable a status item or start polling.
        let monitor = MenuBarMonitor(origin: URL(string: "http://127.0.0.1:54321")!, instanceID: "x",
                                     openApp: {}, onDisable: {})!
        let menu = monitor.makeMenu()
        let panel = menu.items[0].view as! NSHostingView<MonitorPanel>
        precondition(!monitor.isEnabled && panel.frame.size == MonitorPanel.size)
        let commands = menu.items.filter { $0.action != nil }
        precondition(commands.count == 4 && commands.allSatisfy { $0.target === monitor && $0.isEnabled })
        monitor.present(current)
        precondition(panel.rootView.value.summary.activity == .unavailable)
        monitor.menuWillOpen(menu)
        precondition(panel.rootView.value.summary.activity == .streaming)
        monitor.present(.unavailable)
        precondition(panel.rootView.value.summary.input == nil && panel.rootView.value.summary.speed == nil)
        monitor.menuDidClose(menu)
        monitor.present(idle)
        precondition(panel.rootView.value.summary.activity == .unavailable)
        monitor.menuWillOpen(menu)
        precondition(panel.rootView.value.summary.activity == .idle && panel.frame.size == MonitorPanel.size)
        monitor.updateWindowless(keep: true, hasWindows: false)
        precondition(commands[1].state == .on && commands[2].title == "Hide Monitor and Quit")
        monitor.menuDidClose(menu)
        monitor.disable()
        print("PASS native menu host, visibility, refresh, four commands and windowless labels")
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
