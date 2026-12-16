import Foundation

struct Window: Codable, Equatable {
    let minutes: Int
    let left: Double
    let reset: Int
}

struct Snapshot: Codable, Equatable {
    var version = 1
    var observed: Int
    var windows: [Window]
    var midnight: Int
    var tomorrow: Int
    var tokens: Int
    var incomplete: Bool
    var extra: External? = nil
    var cachedTokens: Int? = nil
}

#if !VIEWER
private struct Record: Decodable {
    struct Payload: Decodable {
        struct Stats: Decodable {
            struct Count: Decodable {
                let total_tokens: Int
                let cached_input_tokens: Int?
            }
            let total_token_usage: Count?
            let last_token_usage: Count?
        }
        struct Limits: Decodable {
            struct Raw: Decodable {
                let window_minutes: Int?
                let used_percent: Double?
                let resets_at: Int?
                var window: Window? {
                    guard let duration = window_minutes, [300,1440,10080].contains(duration),
                          let used = used_percent, used >= 0, let reset = resets_at, reset > 0 else { return nil }
                    return Window(minutes: duration, left: max(0, 100-used), reset: reset)
                }
            }
            let limit_id: String?
            let primary: Raw?
            let secondary: Raw?
        }
        let type: String
        let info: Stats?
        let rate_limits: Limits?
    }
    let timestamp: String
    let payload: Payload
    let type: String
}

private struct Charge: Hashable {
    let timestamp: String
    let total: Int
    let amount: Int
}

private struct State {
    var offset = 0
    var modified = Date.distantPast
    var size = 0
    var previous: Int?
    var latest = Date.distantPast
    var windows = [Window]()
    var charges = [Charge: Int?]()
    var incomplete = false
}

/// Tracks only numeric usage events. Session text is never cached or exported.
final class Reader {
    let root: URL
    private var cache = [URL: State]()
    private let decoder = JSONDecoder()
    private let fraction = ISO8601DateFormatter()
    private let seconds = ISO8601DateFormatter()
    private let needle = Data("\"token_count\"".utf8)
    private var day = Date.distantPast

    init(root: URL) {
        self.root = root
        fraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    private func scan(_ url: URL, modified: Date, size: Int) throws -> State {
        var state = cache[url] ?? State()
        if state.modified == modified && state.size == size { return state }
        if size <= state.size { state = State() }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        try file.seek(toOffset: UInt64(state.offset))
        var pending = Data()
        while let chunk = try file.read(upToCount: 512*1024), !chunk.isEmpty {
            pending.append(chunk)
            var start = pending.startIndex
            while let end = pending[start...].firstIndex(of: 10) {
                let line = pending[start..<end]
                start = end + 1
                guard line.range(of: needle) != nil else { continue }
                guard let event = try? decoder.decode(Record.self, from: line),
                      event.type == "event_msg", event.payload.type == "token_count",
                      let date = fraction.date(from: event.timestamp) ?? seconds.date(from: event.timestamp) else { continue }
                if let limits = event.payload.rate_limits, (limits.limit_id ?? "codex") == "codex", date >= state.latest {
                    let windows = [limits.primary?.window,limits.secondary?.window].compactMap { $0 }
                    if !windows.isEmpty {
                        state.latest = date
                        state.windows = windows.sorted { $0.minutes < $1.minutes }
                    }
                }
                guard let info = event.payload.info, let total = info.total_token_usage?.total_tokens else { continue }
                let duplicate = total == state.previous
                state.previous = total
                guard !duplicate, date >= day else { continue }
                guard let n = info.last_token_usage?.total_tokens, n >= 0 else {
                    state.incomplete = true
                    continue
                }
                // Match the original deduplication key, even across copies with different cache metadata.
                let charge = Charge(timestamp: event.timestamp, total: total, amount: n)
                let cached = info.last_token_usage?.cached_input_tokens.flatMap { (0...n).contains($0) ? $0 : nil }
                state.charges.updateValue(cached, forKey: charge)
            }
            state.offset += start - pending.startIndex
            pending = Data(pending[start...])
        }
        state.modified = modified
        state.size = size
        return state
    }

    func snapshot(at now: Date = Date()) -> Snapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        if day != today { cache = [:]; day = today }
        var fresh = [URL:State]()
        var incomplete = false
        var latest = Date.distantPast
        var windows = [Window]()
        var charges = [Charge: Int?]()
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles], errorHandler: { _,_ in incomplete = true; return true })
        if items == nil { incomplete = true }
        while let url = items?.nextObject() as? URL {
            guard url.pathExtension == "jsonl" else { continue }
            do {
                let info = try url.resourceValues(forKeys: keys)
                guard info.isRegularFile == true, let modified = info.contentModificationDate,
                      modified > now.addingTimeInterval(-8*86400), let size = info.fileSize else { continue }
                let state = try scan(url, modified: modified, size: size)
                fresh[url] = state
                if state.latest > latest { latest = state.latest; windows = state.windows }
                charges.merge(state.charges) { existing, incoming in existing ?? incoming }
                incomplete = incomplete || state.incomplete
            } catch { incomplete = true }
        }
        cache = fresh
        // An old log without a cache breakdown still has a valid overall total.
        let cached = charges.values.reduce(Optional(0)) { partial, amount -> Int? in
            guard let partial, let amount else { return nil }
            return partial + amount
        }
        return Snapshot(observed: max(0, Int(latest.timeIntervalSince1970)), windows: windows,
                        midnight: Int(today.timeIntervalSince1970), tomorrow: Int(tomorrow.timeIntervalSince1970),
                        tokens: charges.keys.reduce(0) { $0 + $1.amount }, incomplete: incomplete,
                        cachedTokens: incomplete ? nil : cached)
    }
}
#endif
