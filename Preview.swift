import Cocoa

// A complete fixture for local verification and public bug reports.
func sampleSnapshot(at now: Date = Date()) -> Snapshot {
    let t = Int(now.timeIntervalSince1970)
    func quota(_ pairs: [(Int, Double)]) -> Quota {
        Quota(observed: t - 120, windows: pairs.map {
            Window(minutes: $0.0, left: $0.1, reset: t + $0.0 * 30)
        })
    }
    let codex = quota([(300, 64), (10080, 38)])
    let extra = External(claude: quota([(300, 76), (10080, 19)]),
                         fable: quota([(10080, 42)]),
                         gemini: quota([(300, 83), (10080, 58)]),
                         claudeTokens: 1_250_000, claudeCachedTokens: 990_000)
    return Snapshot(observed: codex.observed, windows: codex.windows,
                    midnight: t - 3600, tomorrow: t + 82800, tokens: 2_500_000,
                    incomplete: false, extra: extra, cachedTokens: 2_050_000)
}

func preview(to dir:URL, current: Snapshot) throws {
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    let t = Int(Date().timeIntervalSince1970)
    func quota(_ pairs:[(Int,Double)], _ age:Int=60) -> Quota {
        Quota(observed:t-age,windows:pairs.map { Window(minutes:$0.0,left:$0.1,reset:t+$0.0*45) })
    }
    var example = current
    example.windows = quota([(300,100),(10080,22)]).windows
    example.extra = External(claude:quota([(300,10),(10080,49)]), fable:quota([(10080,100)]),
        gemini:quota([(300,73),(10080,30)]),partner:quota([(10080,0)],80000),claudeTokens:102000000,claudeCachedTokens:98000000)
    var empty = current
    empty.observed = 0
    empty.windows = []
    empty.extra = External()
    empty.incomplete = true
    let live = Face(current,large:true)
    try render([(live,0,0)],350,368,dir.appendingPathComponent("Agent-Fuel.png"))
    try render([(live,20,20),(Face(current),20,408),(Face(current,small:true),20,592),
                (Face(example,small:true),206,592)],390,776,dir.appendingPathComponent("iPhone-layout.png"))
    try render([(live,175,20),(Face(example,large:true),545,20),(Face(empty,large:true),915,20)],
               1440,408,dir.appendingPathComponent("Mac-states.png"))
}
