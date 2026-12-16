import Foundation
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("codex-fuel-tests-"+UUID().uuidString)
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
let source = dir.appendingPathComponent("a.jsonl")
let reader = Reader(root:dir)
let day = Calendar.current.startOfDay(for:Date())
let now = day.addingTimeInterval(12*3600)
let t = Int(now.timeIntervalSince1970)
let iso = ISO8601DateFormatter()
iso.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
func row(_ ts:Int, _ total:Int, _ n:Int, _ windows:String, cached:Int? = nil) -> String {
    let cacheField = cached.map { ",\"cached_input_tokens\":\($0)" } ?? ""
    let date = iso.string(from: Date(timeIntervalSince1970:Double(ts)))
    return """
    {"timestamp":"\(date)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":\(total)},"last_token_usage":{"total_tokens":\(n)\(cacheField)}},"rate_limits":\(windows)}}
    """
}
let dual = """
{"limit_id":"codex","primary":{"window_minutes":300,"used_percent":73.5,"resets_at":\(t+999)},"secondary":{"window_minutes":10080,"used_percent":0,"resets_at":\(t+19999)}}
"""
let single = """
{"limit_id":"codex","primary":{"window_minutes":10080,"used_percent":105,"resets_at":\(t+9999)}}
"""
let lines = ["invalid",#"{"type":"message","text":"private example"}"#,row(t-49000,100,100,dual),row(t-90,140,40,dual,cached:35),row(t-89,140,40,dual,cached:35),row(t-10,190,50,"null",cached:42)]
let fragment = row(t,200,10,single,cached:0)
let base = lines.joined(separator:"\n")+"\n"
try Data((base+fragment.prefix(51)).utf8).write(to:source)
try Data(base.utf8).write(to:dir.appendingPathComponent("copy.jsonl"))
let first = reader.snapshot(at:now)
precondition(first.tokens == 90 && first.cachedTokens == 77 && !first.incomplete)
precondition(first.windows.map(\.left) == [26.5,100] && first.observed == t-89)
precondition(first == reader.snapshot(at:now))
let out = try FileHandle(forWritingTo:source)
try out.seekToEnd()
try out.write(contentsOf:Data((String(fragment.dropFirst(51))+"\n").utf8))
try out.close()
let second = reader.snapshot(at:now)
precondition(second.windows.count==1 && second.windows[0].left==0 && second.windows[0].minutes==10080)
precondition(second.tokens==100 && second.cachedTokens==77 && second.observed==t)
let next = reader.snapshot(at:day.addingTimeInterval(90000))
precondition(next.tokens==0 && next.cachedTokens==0)
let legacyPath = dir.appendingPathComponent("legacy.jsonl")
try Data((row(t,25,25,"null")+"\n").utf8).write(to:legacyPath)
let legacy = reader.snapshot(at:now)
precondition(legacy.tokens==125 && legacy.cachedTokens==nil)
try Data((row(t,25,25,"null",cached:26)+"\n").utf8).write(to:legacyPath,options:.atomic)
let malformed = Reader(root:dir).snapshot(at:now)
precondition(malformed.tokens==125 && malformed.cachedTokens==nil)
let bytes = try JSONEncoder().encode(second)
let keys = try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
precondition(Set(keys.keys)==Set(["version","observed","windows","tokens","cachedTokens","midnight","tomorrow","incomplete"]))
let cloud = dir.appendingPathComponent("iCloud~dk~simonbs~Scriptable")
precondition(PhoneSync.folder(in:dir)==nil)
try FileManager.default.createDirectory(at:cloud,withIntermediateDirectories:true)
let target = PhoneSync.folder(in:dir)!
let script = Data(PhoneSync.marker.utf8)
try PhoneSync.update(bytes,script:script,folder:target)
try PhoneSync.update(bytes,script:script,folder:target)
let synced = try Data(contentsOf:target.appendingPathComponent(PhoneSync.snapshot))
precondition(synced == bytes)
try Data("existing user script".utf8).write(to:target.appendingPathComponent(PhoneSync.file))
do {
    try PhoneSync.update(bytes,script:script,folder:target)
    fatalError("overwrote unrelated script")
} catch CocoaError.fileWriteFileExists {}
print("Swift reader, rollover, privacy and sync tests passed")

let general = Quota(observed:t, windows:first.windows)
let separate = Quota(observed:t, windows:second.windows)
var result = External(claude:general, fable:separate, gemini:general, partner:separate, claudeTokens:10, claudeCachedTokens:8)
result.merge(External())
precondition(result.claude == general && result.gemini == general && result.partner == separate)
precondition(result.claudeCachedTokens == 8)
result.merge(External(claude:separate,claudeTokens:20))
precondition(result.claudeCachedTokens == nil)
result.merge(External(claudeTokens:20,claudeCachedTokens:17))
precondition(result.fable == nil && result.claude == separate && result.claudeTokens == 20)
var combined = first
combined.extra = result
let encoded = try JSONEncoder().encode(combined)
let decoded = try JSONDecoder().decode(Snapshot.self,from:encoded)
precondition(decoded == combined && decoded.sources.map { $0.0 } == ["Codex", "Claude", "Antigravity · Gemini"])
precondition(decoded.forWidget.extra?.partner == nil && decoded.forWidget.extra?.gemini == general)
precondition(!String(decoding:try! JSONEncoder().encode(decoded.forWidget),as:UTF8.self).contains("partner"))
try PhoneSync.update(encoded,script:script,folder:dir.appendingPathComponent("new-device"))
print("Multi-provider snapshot and partial refresh tests passed")

let cloudView = CloudReader(base:dir)
let viewerFile = dir.appendingPathComponent("new-device").appendingPathComponent(PhoneSync.snapshot)
let mirrored = try cloudView.read(at:viewerFile)
precondition(mirrored == combined.forWidget && mirrored.extra?.partner == nil)
precondition(mirrored.cachedTokens == 77 && mirrored.extra?.claudeCachedTokens == 17)
let afterViewing = try Data(contentsOf:viewerFile)
precondition(afterViewing == encoded)
let invalid = dir.appendingPathComponent("incomplete.json")
try Data("{}".utf8).write(to:invalid)
precondition((try? cloudView.read(at:invalid)) == nil)
precondition((try? cloudView.read(at:dir.appendingPathComponent("missing.json"))) == nil)
print("Read-only Mac viewer tests passed")
