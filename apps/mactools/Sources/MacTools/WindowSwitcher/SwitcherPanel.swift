import AppKit

final class SwitcherPanel {
    private let panel: NSPanel
    private let stack = NSStackView()
    private var pendingHide: DispatchWorkItem?

    init() {
        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 18
        background.layer?.masksToBounds = true

        stack.orientation = .horizontal
        stack.alignment = .top
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        background.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            stack.topAnchor.constraint(equalTo: background.topAnchor),
            stack.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        panel.contentView = background
    }

    func show(items: [SwitcherItem], selectedIndex: Int) {
        pendingHide?.cancel()
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let visibleRange: Range<Int>
        if items.count <= 9 {
            visibleRange = 0..<items.count
        } else {
            let start = min(max(0, selectedIndex - 4), items.count - 9)
            visibleRange = start..<(start + 9)
        }
        let visibleItems = visibleRange.map { items[$0] }
        for (offset, item) in visibleItems.enumerated() {
            let originalIndex = visibleRange.lowerBound + offset
            stack.addArrangedSubview(itemView(item, selected: originalIndex == selectedIndex))
        }

        let width = CGFloat(visibleItems.count * 112 + max(0, visibleItems.count - 1) * 8 + 24)
        let size = NSSize(width: width, height: 116)
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        pendingHide?.cancel()
        panel.orderOut(nil)
    }

    func showFailure(_ message: String) {
        pendingHide?.cancel()
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let label = NSTextField(wrappingLabelWithString: message + " Select it directly, then try again.")
        label.alignment = .center
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.maximumNumberOfLines = 2
        label.translatesAutoresizingMaskIntoConstraints = false
        label.widthAnchor.constraint(equalToConstant: 300).isActive = true
        stack.addArrangedSubview(label)

        let size = NSSize(width: 340, height: 84)
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()

        let hide = DispatchWorkItem { [weak self] in self?.hide() }
        pendingHide = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: hide)
    }

    private func itemView(_ item: SwitcherItem, selected: Bool) -> NSView {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 12
        container.layer?.backgroundColor = selected
            ? NSColor.controlAccentColor.withAlphaComponent(0.8).cgColor
            : NSColor.clear.cgColor
        container.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: 112),
            container.heightAnchor.constraint(equalToConstant: 92),
        ])

        let image = NSImageView(image: item.icon)
        image.imageScaling = .scaleProportionallyUpOrDown
        image.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: item.title)
        title.alignment = .center
        title.font = .systemFont(ofSize: 12, weight: .medium)
        title.textColor = selected ? .white : .labelColor
        title.lineBreakMode = .byTruncatingTail
        title.maximumNumberOfLines = 1
        title.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(image)
        container.addSubview(title)
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            image.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            image.widthAnchor.constraint(equalToConstant: 52),
            image.heightAnchor.constraint(equalToConstant: 52),
            title.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 7),
            title.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -7),
            title.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -9),
        ])
        return container
    }
}
