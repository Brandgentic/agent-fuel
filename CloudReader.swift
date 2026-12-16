import Foundation

/// Read only the numeric snapshot produced by the Mac mini. Never execute synced code.
struct CloudReader {
    let base: URL

    init(base: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents")) {
        self.base = base
    }

    var defaultURL: URL {
        base.appendingPathComponent("iCloud~dk~simonbs~Scriptable/Documents").appendingPathComponent(PhoneSync.snapshot)
    }

    func read(at url: URL? = nil) throws -> Snapshot {
        let file = url ?? defaultURL
        let manager = FileManager.default
        if manager.isUbiquitousItem(at:file) {
            let state = try? file.resourceValues(forKeys:[.ubiquitousItemDownloadingStatusKey])
            if state?.ubiquitousItemDownloadingStatus != .current {
                try? manager.startDownloadingUbiquitousItem(at:file)
            }
        }
        let values = try file.resourceValues(forKeys:[.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let n = values.fileSize, n > 0, n <= 65536 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let data = try JSONDecoder().decode(Snapshot.self,from:Data(contentsOf:file)).forWidget
        guard data.version == 1, data.extra != nil, data.midnight < data.tomorrow,
              data.sources.allSatisfy({ _, q in
                q.windows.count <= 3 && q.windows.allSatisfy {
                    [300,1440,10080].contains($0.minutes) && (0...100).contains($0.left) && $0.reset > 0
                }
              }) else { throw CocoaError(.fileReadCorruptFile) }
        return data
    }
}
