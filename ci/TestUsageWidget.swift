import Foundation

@main
struct TestUsageWidget {
    @MainActor static func main() throws {
        let capture = Date(timeIntervalSince1970: 1234)
        let data = UsageSummary(activity: .runner, model: "sample", input: 0, output: nil, complete: 0, finished: 1)
        let snapshot = DesktopUsageSnapshot(capturedAt: capture, summary: data, monitorRunning: true)
        precondition(!snapshot.isFresh(at: capture.addingTimeInterval(-1)))
        precondition(snapshot.isFresh(at: capture))
        precondition(snapshot.isFresh(at: capture.addingTimeInterval(299)))
        precondition(!snapshot.isFresh(at: snapshot.expires))
        let stopped = DesktopUsageSnapshot(capturedAt: capture, summary: data, monitorRunning: false)
        precondition(!stopped.isFresh(at: capture))
        precondition(DesktopUsageSnapshot.load(groupID: "") == nil)
        let encoded = try JSONEncoder().encode(snapshot)
        let obj = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        precondition(Set(obj.keys) == ["capturedAt", "summary", "monitorRunning"])
        let summary = obj["summary"] as! [String: Any]
        precondition(Set(summary.keys) == ["model","activity","input","finished","complete","cpu","ram","uplift"])
        let roundtrip = try JSONDecoder().decode(DesktopUsageSnapshot.self, from: encoded)
        precondition(roundtrip.summary.input == 0 && roundtrip.summary.output == nil && roundtrip.summary.inputShare == nil)
        precondition(roundtrip.summary.activity.shortLabel == "Activity only")
        precondition(TokenReadings.abbreviated(9_007_199_254_740_991) == "9.0P")
        precondition(TokenReadings.abbreviated(999_990) == "1.0M")
        print("PASS: widget expiration, opt-out, metadata, activity, compact counts and zero vs unknown")
    }
}
