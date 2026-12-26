import Foundation

/// Shared snapshot schema. Only display-ready counts and status, never a prompt,
/// request ID, model filesystem path, endpoint, digest, or raw monitor payload.
struct DesktopUsageSnapshot: Codable {
    let capturedAt: Date
    let modelLabel: String
    let status: String
    let tokenLabel: String
    let throughputLabel: String
    let estimateLabel: String
    let coverageLabel: String
    let deviceResourceLabel: String?
    let monitorRunning: Bool

    var expires: Date { capturedAt.addingTimeInterval(5 * 60) }
    func isFresh(at date: Date) -> Bool {
        monitorRunning && date.timeIntervalSince(capturedAt) >= 0 && date < expires
    }

    /// Pass a provisioned App Group ID from the host or extension Info.plist.
    static func load(groupID: String) -> Self? {
        guard !groupID.isEmpty,
              let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:groupID),
              let data = try? Data(contentsOf:folder.appendingPathComponent("usage-widget-v1.json")),
              data.count < 32_768
        else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }

    func write(groupID:String) throws {
        guard !groupID.isEmpty,
              let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:groupID)
        else { throw CocoaError(.fileNoSuchFile) }
        let data = try JSONEncoder().encode(self)
        try data.write(to:folder.appendingPathComponent("usage-widget-v1.json"),options:.atomic)
    }
}
