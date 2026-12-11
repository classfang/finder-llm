import AppKit

final class SummaryPanel: NSPanel {
    private let filename = NSTextField(labelWithString: "")
    private let summary = NSTextField(wrappingLabelWithString: "")
    private let icon = NSImageView()
    private let surface = NSVisualEffectView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let root = NSView()
        contentView = root
        surface.material = .popover
        surface.blendingMode = .behindWindow
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 16
        surface.layer?.cornerCurve = .continuous
        surface.layer?.masksToBounds = true
        root.addSubview(surface)

        let outline = CardOutline()
        outline.autoresizingMask = [.width, .height]
        surface.addSubview(outline)
        icon.image = MenuBarIcon.starImage()
        icon.contentTintColor = .controlAccentColor
        filename.font = .systemFont(ofSize: 11, weight: .medium)
        filename.textColor = .secondaryLabelColor
        filename.lineBreakMode = .byTruncatingMiddle
        summary.font = .systemFont(ofSize: 14, weight: .regular)
        summary.textColor = .labelColor
        for field in [filename, summary] {
            field.drawsBackground = false
            surface.addSubview(field)
        }
        surface.addSubview(icon)
    }

    func display(path: String, message: String, bounds: NSRect) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        filename.stringValue = URL(fileURLWithPath: path).lastPathComponent
        summary.stringValue = message
        let singleLine = (message as NSString).size(withAttributes: [.font: summary.font!]).width
        let width = min(max(225, ceil(singleLine) + 38), 455, bounds.width - 32)
        guard width >= 150, bounds.height >= 150 else { orderOut(nil); return }
        let textWidth = width - 32
        let lines = summary.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: textWidth, height: 500)).height ?? 20
        let height = min(ceil(lines), 76) + 50
        let frame = NSRect(x: bounds.maxX - width - 16, y: top - bounds.maxY + 35, width: width, height: height)
        if frame != self.frame { setFrame(frame, display: true) }
        surface.frame = NSRect(origin: .zero, size: frame.size)
        icon.frame = NSRect(x: 16, y: height - 27, width: 14, height: 14)
        filename.frame = NSRect(x: 35, y: height - 28, width: width - 51, height: 16)
        summary.frame = NSRect(x: 16, y: 12, width: textWidth, height: height - 50)
        if !isVisible { orderFrontRegardless() }
    }
}

private final class CardOutline: NSView {
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 15.5, yRadius: 15.5)
        NSColor.separatorColor.setStroke()
        edge.lineWidth = 1
        edge.stroke()
    }
}
