import Foundation

/// Local persistence + JSON export. One file per session in Documents,
/// exported via ShareLink from the summary screen — no companion iPhone
/// app required.
final class SessionStore {

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sessions", isDirectory: true)
    }

    @discardableResult
    func save(_ log: SessionLog) -> URL? {
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            let url = fileURL(for: log)
            try encoder.encode(log).write(to: url, options: .atomic)
            return url
        } catch {
            // Losing thesis data silently would be the worst failure mode;
            // at minimum make it visible in the console during development.
            print("SessionStore save failed: \(error)")
            return nil
        }
    }

    func fileURL(for log: SessionLog) -> URL {
        let stamp = ISO8601DateFormatter().string(from: log.startedAt)
            .replacingOccurrences(of: ":", with: "-")
        return directory.appendingPathComponent("resonate-session-\(stamp).json")
    }

    func exportData(for log: SessionLog) -> Data {
        (try? encoder.encode(log)) ?? Data()
    }
}
