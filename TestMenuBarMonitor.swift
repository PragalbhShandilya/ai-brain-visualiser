import Foundation

@main
struct TestMenuBarMonitor {
    static func main() throws {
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
        precondition(idle.status == "No observed activity" && idle.tokens == "Input — · Output —" && idle.title == "Ollama")
        precondition(idle.power == "Est. Ollama uplift —")
        let zero = try show(["finished":1,"input_reports":1,"output_reports":1])
        precondition(zero.tokens == "Input 0 · Output 0")
        let offline = try show(["connected":false, "finished":1,"input_reports":1,"total_input":20])
        precondition(offline.status == "Ollama offline" && offline.tokens == idle.tokens)
        let awaiting = try show(["active":[["model_match":true,"fragments":0,"live_packets":0]]])
        precondition(awaiting.status == "Awaiting model output")
        let runner = try show(["runner":["active":true,"available":true]])
        precondition(runner.status.contains("activity only") && runner.throughput == "Speed —")
        let stream: [String:Any]  = ["model_match":true,"fragments":5,"live_packets":4,"live_tokens":10,"elapsed":3.0,"first":1.0,"progress_age":0.1]
        let current = try show(["active":[stream],"ai_power":["watts":4.2]])
        precondition(current.status == "Observed routed stream" && current.throughput.contains("5.0") && current.power.contains("4.2") && current.title.hasPrefix("Ollama "))
        let stalled = try show(["active":[stream.merging(["progress_age":20.0]){_,b in b}]])
        precondition(stalled.throughput == "Speed —" && stalled.status == "Awaiting further stream progress")
        let concurrent = try show(["active":[stream.merging(["progress_age":20.0]){_,b in b},stream],"ai_power":["watts":4.2]])
        precondition(concurrent.status == current.status && concurrent.throughput == current.throughput && concurrent.title == current.title)
        let externalOnly = try show(["llama_metrics":["active_requests":3,"queued_requests":2,"processed_output":500]])
        precondition(externalOnly.title == idle.title && externalOnly.tokens == idle.tokens && externalOnly.status == idle.status && externalOnly.power == idle.power)
        let rejected = try show(["active":[stream.merging(["model_match":false]){_,b in b}],"ai_power":["watts":99.0]])
        precondition(rejected.status == "Model mismatch • counts excluded" && rejected.power == idle.power)
        let historic = try show(["input_reports":1,"total_input":22,"finished":2,"counts_missing":1,
                                 "recent":[["status":"complete","model_match":true,"output":10,"elapsed":2.0]]])
        precondition(historic.tokens == "Input 22 · Output —" && historic.coverage.contains("1/2") && historic.throughput.contains("5.0") && historic.throughput.contains("wall"))
        let unavailable = try show(["runner":["active":false,"available":false]])
        precondition(unavailable.status == "Activity attribution unavailable")
        let unknownMatch = try show(["active":[["fragments":5,"live_packets":4]]])
        precondition(unknownMatch.status == idle.status)
        let device:[String:Any] = ["cpu_percent":12.4,"memory_used_bytes":8*1073741824.0,"memory_total_bytes":16*1073741824.0,"network_rx_bytes_s":2500.0,"network_tx_bytes_s":1500000.0,"age":0.3]
        let res=try show(["resources":device])
        precondition(res.resources.contains("12%") && res.resources.contains("8.0/16 GiB") && res.resources.contains("2.5 KB/s") && res.resources.contains("1.5 MB/s"))
        let offlineRes=try show(["connected":false,"resources":device])
        precondition(offlineRes.resources==res.resources)
        let stale=try show(["resources":device.merging(["age":10.0]){_,b in b}])
        precondition(stale.resources==MenuBarPresentation.unavailable.resources)
        let absurd=try show(["resources":device.merging(["cpu_percent":101.0,"memory_used_bytes":99e9,"network_tx_bytes_s":-1.0]){_,b in b}])
        precondition(absurd.resources.contains("CPU —")&&absurd.resources.contains("RAM est. —")&&absurd.resources.hasSuffix("↑—"))
        let wrongID = try snapshot(identity:"other")
        precondition(wrongID == nil)
        let wrongVersion = try snapshot(["version":"different"])
        precondition(wrongVersion == nil)
        let malformed = try snapshot(["input_reports":true])
        precondition(malformed == nil)
        precondition(MenuBarMonitor(origin:URL(string:"https://example.com")!,instanceID:"x",openApp:{},onDisable:{}) == nil)
        precondition(MenuBarMonitor(origin:URL(string:"http://127.0.0.1:54321")!,instanceID:"x",openApp:{},onDisable:{}) != nil)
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
