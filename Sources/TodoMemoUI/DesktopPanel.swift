import AppKit
import SwiftUI
import TodoMemoCore

/// A non-activating floating card. Sizes itself to its content (ten rows max),
/// remembers where you dragged it, and appears on every Space.
@MainActor
public final class DesktopPanelController: NSObject {
    private var panel: NSPanel?
    private var hosting: NSHostingView<PanelRootView>?
    /// Last height the content reported. Kept so the first report — which
    /// arrives while the panel is still being built — is not lost.
    private var reportedHeight: CGFloat = 0
    /// Set while we move the window ourselves, so the resulting
    /// `windowDidMove` does not overwrite the stored position.
    private var isAdjustingFrame = false
    /// Creation triggers `windowDidMove` before the saved position is applied;
    /// saving then would overwrite the stored origin with the default one.
    private var isPositioned = false

    public static let width: CGFloat = 300
    /// The card stores only its top-left corner: its height follows the
    /// content, and `NSWindow`'s own frame autosave stores the bottom-left
    /// corner, which made the card drift down on every launch.
    private static let originKey = "TodoMemoDesktopPanelOrigin"
    private static let pinnedKey = "TodoMemoDesktopPanelPinned"
    private static let minimumHeight: CGFloat = 96

    public override init() { super.init() }


    public var isVisible: Bool { panel?.isVisible == true }

    /// Called whenever the card is shown or hidden, so the menu can keep its
    /// checkmark honest.
    public var onVisibilityChanged: ((Bool) -> Void)?

    public var isPinned: Bool {
        get { UserDefaults.standard.bool(forKey: Self.pinnedKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.pinnedKey)
            panel?.isFloatingPanel = newValue
            panel?.level = newValue ? .floating : .normal
        }
    }

    public func toggle(store: TodoStore) {
        if isVisible {
            hide()
        } else {
            show(store: store)
        }
    }

    public func hide() {
        panel?.orderOut(nil)
        onVisibilityChanged?(false)
    }

    public func show(store: TodoStore) {
        if panel == nil { makePanel(store: store) }
        // Size first, place second: positioning needs the settled height, or
        // the card lands a few points off every launch.
        applyContentHeight(reportedHeight)
        positionIfNeeded()
        panel?.orderFrontRegardless()
        onVisibilityChanged?(true)
    }

    /// Called by the view with its measured height: the window is sized to the
    /// content, never the other way round.
    public func applyContentHeight(_ height: CGFloat) {
        guard height > 0 else { return }
        reportedHeight = height
        guard let panel else { return }
        let target = max(Self.minimumHeight, height.rounded())
        let frame = panel.frame
        guard abs(frame.height - target) > 0.5 else { return }

        let top = frame.maxY
        var updated = frame
        updated.size.height = target
        updated.origin.y = top - target
        isAdjustingFrame = true
        panel.setFrame(updated, display: true, animate: false)
        isAdjustingFrame = false
    }

    private func makePanel(store: TodoStore) {
        let panel = CardPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.minimumHeight),
            // Borderless: a titled panel keeps a ~30pt titlebar that swallows
            // clicks, which is exactly the strip we want to drag by.
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        // Background dragging does not fire with SwiftUI content; the drag
        // strip calls performDrag itself.
        panel.isMovableByWindowBackground = false
        // Normal level by default: an auxiliary window should not cover other
        // apps' windows. "Keep on Top" is an explicit opt-in.
        panel.isFloatingPanel = isPinned
        panel.level = isPinned ? .floating : .normal
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        // Assign the panel first: the hosting view reports a height while it is
        // still being attached, and that first report must not be dropped.
        self.panel = panel

        let root = PanelRootView(store: store) { [weak self] height in
            self?.applyContentHeight(height)
        }
        let hosting = NSHostingView(rootView: root)
        // Left at its default, the hosting view resizes the window to SwiftUI's
        // ideal size behind our back, which fought the content-driven sizing.
        hosting.sizingOptions = []
        self.hosting = hosting
        panel.contentView = hosting

        panel.onCancel = { [weak self] in self?.hide() }
        panel.delegate = self
    }

    /// Put the card back where it was dragged to, keeping the top-left corner
    /// fixed regardless of how tall the content is.
    private func positionIfNeeded() {
        guard let panel else { return }
        defer { isPositioned = true }
        guard let saved = UserDefaults.standard.dictionary(forKey: Self.originKey),
              let x = saved["x"] as? Double, let y = saved["y"] as? Double,
              let screen = panel.screen ?? NSScreen.main else {
            panel.center()
            return
        }
        let size = panel.frame.size
        let origin = NSPoint(x: x, y: screen.frame.maxY - y - size.height)
        isAdjustingFrame = true
        panel.setFrameOrigin(origin)
        isAdjustingFrame = false
    }

    private func saveOrigin() {
        guard let panel, let screen = panel.screen ?? NSScreen.main else { return }
        let frame = panel.frame
        UserDefaults.standard.set(
            ["x": frame.minX, "y": screen.frame.maxY - frame.maxY],
            forKey: Self.originKey
        )
    }
}

extension DesktopPanelController: NSWindowDelegate {
    public func windowDidMove(_ notification: Notification) {
        guard isPositioned, !isAdjustingFrame else { return }
        saveOrigin()
    }
}

/// Borderless panels are not key by default, and the card has a text field.
final class CardPanel: NSPanel {
    /// Esc hides the card. Every window needs a way out that is not the menu.
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    /// A non-activating panel can be key, but macOS only delivers keystrokes to
    /// the active app — so activate when the user clicks into the text field.
    override func becomeKey() {
        super.becomeKey()
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Card contents: a drag strip, then the self-sizing list.
public struct PanelRootView: View {
    @ObservedObject var store: TodoStore
    private let onHeight: (CGFloat) -> Void

    public init(store: TodoStore, onHeight: @escaping (CGFloat) -> Void) {
        self.store = store
        self.onHeight = onHeight
    }

    private var strings: Strings { store.strings }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            TodoListView(store: store)
        }
        .background(GlassBackground())
        .background(HeightReporter(onChange: onHeight))
        .clipShape(RoundedRectangle(cornerRadius: PanelStyle.cornerRadius, style: .continuous))
        .frame(width: DesktopPanelController.width)
        // Keep the natural height even while the window catches up, so the
        // spare space never gets distributed into the header.
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                    .font(.system(size: 10, weight: .semibold))
                Text(strings.openCount(store.openItems.count))
                    .font(.system(size: 11, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(0.5)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            // Sits on top of the labels so the whole strip drags the panel.
            WindowDragArea().help(strings.panelDragHint)
        }
    }
}

/// The card's drag strip. `performDrag` hands the press to the window server,
/// which runs the drag itself — so Spaces, snapping and the cursor are native.
///
/// The declarative alternatives do not work here: a titled panel keeps a ~30pt
/// titlebar that swallows clicks, and `mouseDownCanMoveWindow` is ignored when
/// the window hosts SwiftUI (verified on macOS 26, borderless, activating or not).
public struct WindowDragArea: NSViewRepresentable {
    public init() {}
    public func makeNSView(context: Context) -> NSView { DragView() }
    public func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}
