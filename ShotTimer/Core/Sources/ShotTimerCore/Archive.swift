import Foundation

/// Reads and writes one Codable value as a JSON file.
public struct Archive<Value: Codable> {
    public let url: URL
    public init(url: URL) { self.url = url }

    /// Nil when nothing has been saved. An unreadable file is moved aside rather than
    /// overwritten by the next save.
    public func load() -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let value = try? JSONDecoder().decode(Value.self, from: data) { return value }
        let backup = url.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.moveItem(at: url, to: backup)
        return nil
    }

    public func save(_ value: Value) throws {
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
