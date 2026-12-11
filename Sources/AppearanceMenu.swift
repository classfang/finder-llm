import AppKit

enum Theme: String, CaseIterable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    static var saved: Theme {
        Theme(rawValue: UserDefaults.standard.string(forKey: "summaryAppearance") ?? "") ?? .system
    }

    func apply(to panel: NSPanel) {
        UserDefaults.standard.set(rawValue, forKey: "summaryAppearance")
        panel.appearance = appearance
    }
}
