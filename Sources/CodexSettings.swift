import AppKit
import SwiftUI

struct CodexSettings {
    var executable: String
    var model: String

    init(defaults: UserDefaults = .standard) {
        executable = defaults.string(forKey: "codexExecutable") ?? ""
        model = defaults.string(forKey: "codexModel") ?? ""
    }

    mutating func save(defaults: UserDefaults = .standard) throws {
        let path = (executable.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        if !path.isEmpty {
            var isDirectory: ObjCBool = false
            guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
                  !isDirectory.boolValue, FileManager.default.isExecutableFile(atPath: path) else {
                throw NSError(domain: "FinderLLM", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "请选择可执行的 Codex CLI 文件，或留空自动查找。"
                ])
            }
        }
        executable = path
        model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(executable, forKey: "codexExecutable")
        defaults.set(model, forKey: "codexModel")
    }

    var workerArguments: [String] { [executable, model] }
}

private struct CatalogModel: Decodable, Identifiable {
    let id: String
    let name: String
}

private func queryCodex(_ command: String, executable: String) async throws -> Data {
    try await Task.detached(priority: .utility) {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = ["-B", Bundle.main.url(forResource: "model_catalog", withExtension: "py")!.path,
                             command, executable]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "FinderLLM", code: 2, userInfo: [
                NSLocalizedDescriptionKey: text.isEmpty ? "无法查询本机 Codex" : text
            ])
        }
        return data
    }.value
}

private struct CodexSettingsView: View {
    @State var settings: CodexSettings
    @State private var errorMessage: String?
    @State private var detectedPath = ""
    @State private var models: [CatalogModel] = []
    @State private var revision = 0
    @State private var catalogStatus = ""
    @State private var customModel = false
    let close: () -> Void

    private func reload() async {
        let executable = (settings.executable.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        detectedPath = ""
        models = []
        catalogStatus = "正在获取模型…"
        do {
            try await Task.sleep(nanoseconds: 250_000_000)
            let data = try await queryCodex("path", executable: executable)
            try Task.checkCancellation()
            let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
            detectedPath = path
            let response = try await queryCodex("models", executable: path)
            try Task.checkCancellation()
            models = try JSONDecoder().decode([CatalogModel].self, from: response)
            catalogStatus = models.isEmpty ? "Codex 未列出模型，可使用默认模型或自定义。" : ""
        } catch {
            if !Task.isCancelled { catalogStatus = error.localizedDescription }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("CLI 路径")
                HStack {
                    if settings.executable.isEmpty {
                        Text(detectedPath.isEmpty ? "自动查找 codex" : detectedPath)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField("CLI 路径", text: $settings.executable)
                    }
                    Button("选择…") {
                        let picker = NSOpenPanel()
                        picker.canChooseDirectories = false
                        picker.prompt = "选择"
                        if picker.runModal() == .OK, let url = picker.url { settings.executable = url.path }
                    }
                }
            }
            HStack {
                Text(settings.executable.isEmpty ? "自动检测路径" : "手动指定路径")
                    .foregroundColor(.secondary)
                Spacer()
                Button("重新自动获取") {
                    settings.executable = ""
                    revision += 1
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("模型")
                HStack {
                    Picker("模型", selection: Binding<String?>(
                        get: { customModel ? nil : settings.model },
                        set: { value in
                            customModel = value == nil
                            if let value { settings.model = value }
                        })) {
                        Text("使用 Codex 默认模型").tag(Optional(""))
                        ForEach(models) { model in
                            Text(model.name).tag(Optional(model.id))
                        }
                        if !settings.model.isEmpty && !models.contains(where: { $0.id == settings.model }) {
                            Text(settings.model).tag(Optional(settings.model))
                        }
                        Divider()
                        Text("自定义…").tag(nil as String?)
                    }.labelsHidden()
                    Button("刷新列表") { revision += 1 }
                }
                if customModel { TextField("模型名称", text: $settings.model) }
                if !catalogStatus.isEmpty {
                    Text(catalogStatus).font(.callout).foregroundColor(.secondary)
                }
            }
            if let errorMessage { Text(errorMessage).foregroundColor(.red).font(.callout) }
            HStack {
                Spacer()
                Button("取消", action: close).keyboardShortcut(.cancelAction)
                Button("保存") {
                    do {
                        try settings.save()
                        close()
                    } catch { errorMessage = error.localizedDescription }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .task(id: "\(revision):\(settings.executable)") { await reload() }
    }
}

private struct ApplicationSettingsView: View {
    let panel: NSPanel
    let close: () -> Void
    @State private var theme = Theme.saved

    var body: some View {
        TabView {
            CodexSettingsView(settings: CodexSettings(), close: close)
                .tabItem { Label("Codex", systemImage: "terminal") }
            VStack(alignment: .leading, spacing: 18) {
                Picker("摘要卡片外观", selection: $theme) {
                    ForEach(Theme.allCases, id: \.self) { theme in Text(theme.title).tag(theme) }
                }
                .pickerStyle(.radioGroup)
                .onChange(of: theme) { _, value in value.apply(to: panel) }
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .tabItem { Label("外观", systemImage: "circle.lefthalf.filled") }
        }
        .padding(12)
        .frame(width: 500, height: 340)
    }
}

final class SettingsController: NSWindowController {
    private let panel: NSPanel

    init(panel: NSPanel) {
        self.panel = panel
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "访达智能设置"
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("配置窗口通过代码创建") }

    func present() {
        guard let window else { return }
        if !window.isVisible {
            let view = NSHostingView(rootView: ApplicationSettingsView(panel: panel) { [weak self] in
                self?.close()
            })
            window.contentView = view
            window.setContentSize(view.fittingSize)
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
