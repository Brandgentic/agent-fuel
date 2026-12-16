import Foundation

struct Quota: Codable, Equatable {
    let observed: Int
    var windows: [Window]
}

struct External: Codable, Equatable {
    var claude: Quota?
    var fable: Quota?
    var opus: Quota?
    var sonnet: Quota?
    var gemini: Quota?
    var partner: Quota?
    var claudeTokens: Int?
    var claudeCachedTokens: Int?

    mutating func merge(_ fresh: External) {
        if let general = fresh.claude {
            claude = general
            fable = fresh.fable
            opus = fresh.opus
            sonnet = fresh.sonnet
        }
        if fresh.gemini != nil || fresh.partner != nil {
            gemini = fresh.gemini
            partner = fresh.partner
        }
        if let total = fresh.claudeTokens {
            claudeTokens = total
            claudeCachedTokens = fresh.claudeCachedTokens
        }
    }
}

extension Snapshot {
    var forWidget: Snapshot {
        var visible = self
        visible.extra?.partner = nil
        return visible
    }

    var sources: [(String, Quota)] {
        var list = [("Codex", Quota(observed:observed, windows:windows))]
        for (name, q) in [("Claude",extra?.claude), ("Fable",extra?.fable), ("Opus",extra?.opus),
                          ("Sonnet",extra?.sonnet), ("Antigravity · Gemini",extra?.gemini)] {
            if let q = q { list.append((name,q)) }
        }
        return list
    }
}

#if !VIEWER
final class Services {
    private var lastCheck = 0
    private var rollover = 0
    private var cache = External()
    private let cacheURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/io.brandgentic.codex-fuel/usage.json")

    init() {
        if let bytes = try? Data(contentsOf:cacheURL),
           let old = try? JSONDecoder().decode(Snapshot.self,from:bytes) {
            cache = old.extra ?? External()
            rollover = old.tomorrow
        }
    }

    static func query() -> External? {
        guard let url = Bundle.main.url(forResource:"providers",withExtension:"py") else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/python3")
        process.arguments = ["-B","-s",url.path]
        process.environment = ["HOME":FileManager.default.homeDirectoryForCurrentUser.path,
                               "PATH":"/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "LANG":"en_US.UTF-8"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline:.now()+50,execute:timeout)
        let bytes = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        return try? JSONDecoder().decode(External.self,from:bytes)
    }

    func combine(_ local:Snapshot, force:Bool) -> Snapshot {
        var data = local
        let now = Int(Date().timeIntervalSince1970)
        if data.tomorrow != rollover {
            cache.claudeTokens = nil
            cache.claudeCachedTokens = nil
            lastCheck = 0
            rollover = data.tomorrow
        }
        if force || now-lastCheck >= 600 || now < lastCheck {
            if let fresh = Self.query() { cache.merge(fresh) }
            lastCheck = now
        }
        data.extra = cache
        let fm = FileManager.default
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        if let bytes = try? encoder.encode(data), bytes != (try? Data(contentsOf:cacheURL)) {
            try? fm.createDirectory(at:cacheURL.deletingLastPathComponent(),withIntermediateDirectories:true,
                                    attributes:[.posixPermissions:0o700])
            try? bytes.write(to:cacheURL,options:.atomic)
        }
        return data
    }
}
#endif
