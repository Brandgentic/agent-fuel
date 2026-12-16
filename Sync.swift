import Foundation

enum PhoneSync {
    static let file = "Agent Fuel.js"
    static let snapshot = "Agent Fuel Data.json"
    static let marker = "// Agent Fuel · personal widget v1"
    static func folder(in base:URL) -> URL? {
        let path = base.appendingPathComponent("iCloud~dk~simonbs~Scriptable")
        guard FileManager.default.fileExists(atPath:path.path) else { return nil }
        return path.appendingPathComponent("Documents")
    }
    #if !VIEWER
    static func update(_ snapshotData: Data, script: Data, folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder,withIntermediateDirectories:true)
        let scriptURL = folder.appendingPathComponent(file)
        let dataURL = folder.appendingPathComponent(snapshot)
        if fm.fileExists(atPath:scriptURL.path) {
            let old = try Data(contentsOf:scriptURL)
            guard old == script || String(decoding:old,as:UTF8.self).contains(marker) else {
                throw CocoaError(.fileWriteFileExists)
            }
            if old != script { try script.write(to:scriptURL,options:.atomic) }
        } else {
            try script.write(to:scriptURL,options:.withoutOverwriting)
        }
        if fm.fileExists(atPath:dataURL.path) {
            let old = try Data(contentsOf:dataURL)
            guard old != snapshotData else { return }
            _ = try JSONDecoder().decode(Snapshot.self,from:old)
        }
        try snapshotData.write(to:dataURL,options:.atomic)
    }
    #endif
}
