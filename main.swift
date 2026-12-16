import Cocoa
import UniformTypeIdentifiers

final class GaugeView: NSView {
    var face: Face? { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) { face?.draw() }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with:event) }
}

final class FuelApp: NSObject, NSApplicationDelegate {
    private let home = FileManager.default.homeDirectoryForCurrentUser
    #if VIEWER
    private let cloud = CloudReader()
    #else
    private lazy var reader = Reader(root:home.appendingPathComponent(".codex/sessions"))
    private let services = Services()
    #endif
    private let worker = DispatchQueue(label:"io.brandgentic.codex-fuel.reader",qos:.utility)
    private let gauge = GaugeView(frame:NSRect(x:0,y:0,width:350,height:368))
    private let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:350,height:368),
        styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
    private let status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    private let phone = NSMenuItem()
    private let activity = NSMenuItem()
    private let toggle = NSMenuItem()
    private var busy = false
    private var timer: Timer?
    private var last: Snapshot?
    private var lastMinute = -1

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if VIEWER
        panel.title = "Agent Fuel Viewer"
        #else
        panel.title = "Agent Fuel"
        #endif
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
        panel.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.contentView = gauge
        panel.setFrameAutosaveName("AgentFuelDesktop")
        if !panel.setFrameUsingName("AgentFuelDesktop") { reposition() }
        gauge.face = Face(nil)
        let menu = NSMenu()
        #if VIEWER
        activity.title = "Reading Agent Fuel from iCloud…"
        #else
        activity.title = "Reading local usage…"
        #endif
        menu.addItem(activity)
        phone.title = "Checking iCloud…"
        menu.addItem(phone)
        menu.addItem(.separator())
        for (label,action) in [("Refresh now",#selector(refresh)),("Show on desktop",#selector(togglePanel)),("Reset position",#selector(reposition))] {
            let item = action == #selector(togglePanel) ? toggle : NSMenuItem()
            item.title = label
            item.action = action
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        #if VIEWER
        let choose = NSMenuItem(title:"Choose Agent Fuel Data.json…",action:#selector(chooseData),keyEquivalent:"")
        choose.target = self
        menu.addItem(choose)
        menu.addItem(.separator())
        #endif
        menu.addItem(withTitle:"Quit "+panel.title, action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        status.menu = menu
        status.button?.image = NSImage(systemSymbolName:"gauge.with.dots.needle.67percent", accessibilityDescription:"Agent Fuel")
        status.button?.imagePosition = .imageLeading
        if !UserDefaults.standard.bool(forKey:"hiddenPanel") { panel.orderFrontRegardless() }
        toggle.state = panel.isVisible ? .on : .off
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval:60,repeats:true) { [weak self] _ in self?.poll(force:false) }
        timer?.tolerance = 4
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake(_:)),name:NSWorkspace.didWakeNotification,object:nil)
    }

    @objc func wake(_ note:Notification) { refresh() }
    @objc func reposition() {
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x:visible.minX+26,y:visible.maxY-24))
        panel.saveFrame(usingName:"AgentFuelDesktop")
    }
    @objc func togglePanel() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        toggle.state = panel.isVisible ? .on : .off
        UserDefaults.standard.set(!panel.isVisible,forKey:"hiddenPanel")
    }

    #if VIEWER
    @objc func chooseData() {
        let picker = NSOpenPanel()
        picker.message = "Choose Agent Fuel Data.json from iCloud Drive → Scriptable."
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.allowedContentTypes = [.json]
        NSApp.activate()
        guard picker.runModal() == .OK, let url = picker.url else { return }
        UserDefaults.standard.set(url,forKey:"usageFile")
        refresh()
    }
    #endif
    @objc func refresh() { poll(force:true) }
    func poll(force:Bool) {
        guard !busy else { return }
        busy = true
        worker.async {
            #if VIEWER
            let loaded = try? self.cloud.read(at:UserDefaults.standard.url(forKey:"usageFile"))
            let message = loaded == nil ? "Waiting for iCloud · Choose the data file below" : "iCloud · Read-only viewer"
            #else
            let data = self.services.combine(self.reader.snapshot(), force:force).forWidget
            let message = self.sync(data)
            #endif
            DispatchQueue.main.async {
                self.busy = false
                self.phone.title = message
                #if VIEWER
                guard let data = loaded ?? self.last else {
                    self.activity.title = "Open iCloud Drive → Scriptable"
                    self.status.button?.title = " Waiting"
                    return
                }
                #endif
                let now = Int(Date().timeIntervalSince1970)
                if self.last != data || self.lastMinute != now/60 {
                    self.last = data
                    self.lastMinute = now/60
                    self.gauge.face = Face(data, large:true)
                    let active = data.sources.flatMap { name, quota in
                        quota.windows.filter { $0.reset > now }.map { (name, $0) }
                    }
                    let summary = active.map { name, window in
                        let period = [300:"5h",1440:"day",10080:"week"][window.minutes] ?? ""
                        let time = Date(timeIntervalSince1970:Double(window.reset)).formatted(.dateTime.weekday().hour().minute())
                        return "\(name) · \(period) · \(Int(window.left))% left · \(time)"
                    }.joined(separator:"\n")
                    let primary = ["Codex","Claude","Antigravity · Gemini"].map { name in
                        active.filter { $0.0 == name }.map { $0.1.left }.min()
                    }
                    self.status.button?.title = " "+primary.map { $0.map { String(Int($0))+"%" } ?? "–" }.joined(separator:"  ")
                    let detail = "Codex  ·  Claude  ·  Antigravity (Gemini)"
                    self.activity.title = detail
                    for item in self.status.menu?.items.filter({ $0.tag == 91 }) ?? [] { self.status.menu?.removeItem(item) }
                    for line in summary.split(separator:"\n").reversed() {
                        let item = NSMenuItem(title:String(line), action:nil, keyEquivalent:"")
                        item.tag = 91
                        self.status.menu?.insertItem(item,at:1)
                    }
                    self.status.button?.toolTip = summary+"\n"+detail+"\n"+message
                    self.gauge.setAccessibilityElement(true)
                    self.gauge.setAccessibilityLabel("Agent Fuel. "+summary+". "+detail)
                }
            }
        }
    }
    #if !VIEWER
    private func sync(_ data:Snapshot) -> String {
        let base = home.appendingPathComponent("Library/Mobile Documents")
        guard let dir = PhoneSync.folder(in:base) else { return "iPhone · Waiting for Scriptable in iCloud" }
        do {
            let script = try Data(contentsOf:Bundle.main.url(forResource:"Agent Fuel",withExtension:"js")!)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            try PhoneSync.update(encoder.encode(data),script:script,folder:dir)
            return "iPhone · Saved to Scriptable in iCloud"
        } catch { return "iPhone · Couldn’t save in Scriptable" }
    }
    #endif
}

let app = NSApplication.shared
#if !VIEWER
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--sample-preview" {
    try preview(to:URL(fileURLWithPath:CommandLine.arguments[2]), current:sampleSnapshot())
    exit(0)
}
#endif
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--preview" {
    #if VIEWER
    let data = try CloudReader().read()
    let preview = Face(data,large:true)
    try render([(preview,0,0)],350,368,URL(fileURLWithPath:CommandLine.arguments[2]))
    #else
    let reader = Reader(root:FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions"))
    var data = reader.snapshot()
    if let bytes = try? Data(contentsOf:URL(fileURLWithPath:".build/live.json")) {
        data.extra = try JSONDecoder().decode(External.self,from:bytes)
    } else { data.extra = External() }
    try preview(to:URL(fileURLWithPath:CommandLine.arguments[2]),current:data)
    #endif
} else {
    let delegate = FuelApp()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
