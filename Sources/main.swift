import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let panel = SummaryPanel()
    private lazy var settings = SettingsController(panel: panel)
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let detail: NSMenuItem = {
        if #available(macOS 14.0, *) { return .sectionHeader(title: "未选择文件") }
        return NSMenuItem(title: "未选择文件", action: nil, keyEquivalent: "")
    }()
    private let retryItem = NSMenuItem(title: "重新生成摘要", action: #selector(retry), keyEquivalent: "")
    private var timer: Timer?
    private var polling = false
    private var active: Selection?
    private var bounds = NSRect.zero
    private var message = ""
    private var generation = 0
    private var workers = [Selection: Process]()
    private var pending = [Selection]()
    private let store = SummaryStore()
    private let finderScript = Bundle.main.path(forResource: "selection", ofType: "applescript")!

    func applicationDidFinishLaunching(_ notification: Notification) {
        status.button?.image = MenuBarIcon.make()
        status.button?.toolTip = "访达智能"
        panel.appearance = Theme.saved.appearance
        let menu = NSMenu(title: "访达智能")
        if #available(macOS 14.0, *) { menu.addItem(.sectionHeader(title: "功能模块")) }
        let module = menu.addItem(withTitle: "文件摘要", action: nil, keyEquivalent: "")
        module.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        let summaryMenu = NSMenu(title: module.title)
        summaryMenu.autoenablesItems = false
        detail.isEnabled = false
        summaryMenu.addItem(detail)
        retryItem.target = self
        retryItem.isEnabled = false
        summaryMenu.addItem(retryItem)
        module.submenu = summaryMenu
        menu.addItem(.separator())
        menu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "退出访达智能", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        status.menu = menu
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    var finderActive: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" }

    @objc private func openSettings() { settings.present() }

    @objc func appChanged() {
        if !finderActive { clear() } else { poll() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pending.removeAll()
        for worker in workers.values where worker.isRunning { worker.terminate() }
    }

    private func clear() {
        generation += 1
        active = nil
        detail.title = "未选择文件"
        detail.toolTip = nil
        retryItem.isEnabled = false
        panel.orderOut(nil)
    }

    @objc private func retry() {
        guard let current = active else { return }
        select(current, refresh: true)
    }

    private func poll() {
        guard finderActive, !polling else { return }
        polling = true
        let script = finderScript
        let version = generation
        DispatchQueue.global(qos: .utility).async {
            let query = Process()
            let output = Pipe()
            query.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            query.arguments = [script]
            query.standardOutput = output
            query.standardError = FileHandle.nullDevice
            var file: Selection?
            var rect = NSRect.zero
            var failed = false
            do {
                try query.run()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                query.waitUntilExit()
                failed = query.terminationStatus != 0
                // osascript 在结果末尾追加一个换行，路径自身可以包含换行。
                var reply = String(decoding: data, as: UTF8.self)
                if reply.last == "\n" { reply.removeLast() }
                let fields = reply.split(separator: "\n", maxSplits: 4, omittingEmptySubsequences: false)
                let coords = fields.prefix(4).compactMap { Int($0) }
                if fields.count == 5, coords.count == 4 {
                    let path = String(fields[4])
                    if let selected = Selection(path: path) {
                        file = selected
                        rect = NSRect(x: coords[0], y: coords[1], width: coords[2]-coords[0], height: coords[3]-coords[1])
                    }
                }
            } catch { failed = true }
            let state = (file, rect, failed)
            DispatchQueue.main.async {
                self.polling = false
                guard version == self.generation, self.finderActive else { return }
                guard let selected = state.0 else {
                    self.clear()
                    if state.2 { self.detail.title = "无法读取访达，请检查自动化权限" }
                    return
                }
                self.bounds = state.1
                if selected != self.active { self.select(selected) }
                self.panel.display(path: selected.path, message: self.message, bounds: self.bounds)
            }
        }
    }

    private func select(_ file: Selection, refresh: Bool = false) {
        active = file
        let name = URL(fileURLWithPath: file.path).lastPathComponent
        detail.title = name.count > 32 ? String(name.prefix(19)) + "…" + String(name.suffix(12)) : name
        detail.toolTip = name
        retryItem.isEnabled = true
        if workers[file] == nil && !pending.contains(file) {
            if !refresh, let cached = store.summary(for: file) {
                message = cached
                return
            }
            pending.append(file)
        }
        message = "等待生成摘要…"
        schedule()
        if workers[file] != nil { message = "正在生成摘要…" }
    }

    private func schedule() {
        while workers.count < 2, !pending.isEmpty {
            let file = pending.removeFirst()
            guard Selection(path: file.path) == file else { continue }
            if active == file { message = "正在生成摘要…" }
            start(file)
        }
    }

    private func start(_ file: Selection) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [Bundle.main.path(forResource: "summarize", ofType: "py")!, file.path] + CodexSettings().workerArguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            workers[file] = process
        } catch {
            if active == file { message = "无法启动摘要进程，请检查 python3 是否可用" }
            return
        }
        DispatchQueue.global(qos: .utility).async {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let answer = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async {
                self.workers.removeValue(forKey: file)
                defer { self.schedule() }
                guard Selection(path: file.path) == file else { return }
                if process.terminationStatus == 0 && !answer.isEmpty {
                    do { try self.store.save(answer, for: file) }
                    catch {
                        if self.active == file { self.detail.toolTip = "摘要未能保存到本机" }
                    }
                }
                if self.active == file, self.finderActive {
                    self.message = answer.isEmpty ? "生成失败，可从菜单栏重试" : answer
                    self.panel.display(path: file.path, message: self.message, bounds: self.bounds)
                }
            }
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
