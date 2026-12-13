import AppKit
import TodoMemoCore

/// Menu rows are plain AppKit views: a SwiftUI hosting view inside a menu item
/// lays out late, which showed up as an opaque white field on first appearance
/// and as rows whose height had not been measured yet (text overlapping).
enum MenuRowStyle {
    static let horizontalInset: CGFloat = 14
    static let verticalInset: CGFloat = 3
    static let checkboxWidth: CGFloat = 20
    static let font = NSFont.systemFont(ofSize: 13)
    /// Menus size themselves to their content; custom view rows cannot, so the
    /// width is measured from the text and clamped to a readable range.
    static let minimumWidth: CGFloat = 240
    static let maximumWidth: CGFloat = 460
}

func menuTextWidth(layoutWidth: CGFloat) -> CGFloat {
    layoutWidth - MenuRowStyle.horizontalInset * 2 - MenuRowStyle.checkboxWidth - 6
}

/// Natural width for a set of rows: the widest one on a single line, clamped.
func menuContentWidth(for rows: [NSAttributedString]) -> CGFloat {
    let widest = rows.map { row -> CGFloat in
        row.size().width + MenuRowStyle.horizontalInset * 2 + MenuRowStyle.checkboxWidth + 6
    }.max() ?? 0
    return min(max(widest.rounded(.up), MenuRowStyle.minimumWidth), MenuRowStyle.maximumWidth)
}

func menuAttributed(_ markdown: String, checked: Bool, secondary: Bool) -> NSAttributedString {
    var options = AttributedString.MarkdownParsingOptions()
    options.interpretedSyntax = .inlineOnlyPreservingWhitespace
    options.failurePolicy = .returnPartiallyParsedIfPossible
    let parsed = (try? AttributedString(markdown: markdown, options: options))
        ?? AttributedString(markdown)

    let result = NSMutableAttributedString(attributedString: NSAttributedString(parsed))
    let full = NSRange(location: 0, length: result.length)
    let color: NSColor = secondary ? .secondaryLabelColor : .labelColor
    result.addAttributes([
        .font: checked ? NSFont.systemFont(ofSize: MenuRowStyle.font.pointSize) : MenuRowStyle.font,
        .foregroundColor: color,
    ], range: full)
    if checked {
        result.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: full)
    }
    return result
}

/// Height a single-line-wrapping row needs at the menu width.
func menuRowHeight(for attributed: NSAttributedString, layoutWidth: CGFloat) -> CGFloat {
    let available = menuTextWidth(layoutWidth: layoutWidth)
    let bounds = attributed.boundingRect(
        with: NSSize(width: available, height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading]
    )
    return max(20, ceil(bounds.height) + MenuRowStyle.verticalInset * 2 + 2)
}

/// Menu rows are custom views, so AppKit does not give them the standard hover
/// highlight; without it they look inert. The click feedback is drawn behind the
/// row's own content.
class HighlightingRowView: NSView {
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef { removeTrackingArea(trackingAreaRef) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isHovered else { return }
        NSColor.selectedContentBackgroundColor.withAlphaComponent(0.16).setFill()
        NSBezierPath(
            roundedRect: bounds.insetBy(dx: 10, dy: 1),
            xRadius: 5,
            yRadius: 5
        ).fill()
    }
}

/// Checkbox + inline Markdown, as a menu item view.
final class TodoRowView: HighlightingRowView {
    private let onToggle: () -> Void
    private let checkbox = NSButton()

    init(item: TodoItem, strings: Strings, width: CGFloat, height: CGFloat, onToggle: @escaping () -> Void) {
        self.onToggle = onToggle
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let attributed = menuAttributed(item.text, checked: item.checked, secondary: item.checked)
        let textHeight = height - MenuRowStyle.verticalInset * 2

        // 20pt hit area around a 13pt glyph: a 13pt target is fiddly with a mouse.
        checkbox.frame = NSRect(
            x: MenuRowStyle.horizontalInset - 4,
            y: (height - 20) / 2,
            width: MenuRowStyle.checkboxWidth,
            height: 20
        )
        checkbox.setButtonType(.momentaryChange)
        checkbox.isBordered = false
        checkbox.imagePosition = .imageOnly
        checkbox.image = NSImage(
            systemSymbolName: item.checked ? "checkmark.circle.fill" : "circle",
            accessibilityDescription: item.checked ? strings.markNotDone : strings.markDone
        )
        checkbox.contentTintColor = item.checked ? .tertiaryLabelColor : .controlAccentColor
        checkbox.target = self
        checkbox.action = #selector(toggle)
        checkbox.toolTip = item.checked ? strings.markNotDone : strings.markDone
        addSubview(checkbox)

        let label = NSTextField(labelWithAttributedString: attributed)
        label.frame = NSRect(
            x: MenuRowStyle.horizontalInset + MenuRowStyle.checkboxWidth + 6,
            y: MenuRowStyle.verticalInset,
            width: width - MenuRowStyle.horizontalInset * 2 - MenuRowStyle.checkboxWidth - 6,
            height: textHeight
        )
        label.maximumNumberOfLines = 0
        label.lineBreakMode = .byWordWrapping
        label.cell?.wraps = true
        label.cell?.isScrollable = false
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func toggle() {
        onToggle()
    }
}

/// Quick add, also pure AppKit — a bordered SwiftUI field drew an opaque
/// rectangle until the menu had been interacted with.

/// The "Completed N" header. A custom view item so a click can toggle the
/// section without the menu dismissing, exactly like the desktop card.
final class CompletedHeaderView: HighlightingRowView {
    private let onToggle: () -> Void
    private let onDelete: () -> Void
    private let chevron = NSImageView()
    private var chevronExpanded = false
    private let counter = NSTextField(labelWithString: "")

    init(expanded: Bool, count: Int, strings: Strings, width: CGFloat, height: CGFloat = 22,
         onToggle: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.onToggle = onToggle
        self.onDelete = onDelete
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        chevron.frame = NSRect(x: MenuRowStyle.horizontalInset, y: (height - 12) / 2, width: 10, height: 12)
        chevron.imageScaling = .scaleProportionallyDown
        addSubview(chevron)

        counter.frame = NSRect(
            x: MenuRowStyle.horizontalInset + 16,
            y: (height - 14) / 2,
            width: width - MenuRowStyle.horizontalInset * 2 - 16 - 26,
            height: 14
        )
        counter.font = NSFont.systemFont(ofSize: 11)
        counter.textColor = .secondaryLabelColor
        addSubview(counter)

        let trash = NSButton()
        trash.frame = NSRect(
            x: width - MenuRowStyle.horizontalInset - 20,
            y: (height - 20) / 2,
            width: 20,
            height: 20
        )
        trash.setButtonType(.momentaryChange)
        trash.isBordered = false
        trash.imagePosition = .imageOnly
        trash.image = NSImage(systemSymbolName: "trash", accessibilityDescription: strings.menuDeleteCompleted)
        trash.contentTintColor = .secondaryLabelColor
        trash.target = self
        trash.action = #selector(deleteTapped)
        trash.toolTip = strings.menuDeleteCompleted
        addSubview(trash)


        update(expanded: expanded, count: count, strings: strings)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func update(expanded: Bool, count: Int, strings: Strings) {
        chevron.image = DisclosureImage.expanded(expanded)
        counter.stringValue = "\(strings.completedSection) \(count)"
    }

    @objc private func deleteTapped() {
        onDelete()
    }

    /// Clicking anywhere on the row except the trash button toggles the section.
    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        let trashRect = NSRect(
            x: bounds.width - MenuRowStyle.horizontalInset - 24,
            y: 0,
            width: 28,
            height: bounds.height
        )
        guard !trashRect.contains(local) else { return }
        onToggle()
    }
}

/// A text field whose field editor is kept transparent: AppKit installs an
/// `NSTextView` with an opaque white background when a menu's text field takes
/// focus, which is the white rectangle that used to flash up on open.
final class TransparentTextField: NSTextField {
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { clearEditorBackground() }
        return accepted
    }

    func clearEditorBackground() {
        guard let editor = currentEditor() as? NSTextView else { return }
        editor.drawsBackground = false
        editor.backgroundColor = .clear
    }
}

/// Inline quick add inside the menu, matching the desktop card. AppKit focuses
/// the first text field of a menu on open, which is what drew the white box, so
/// this view stays out of the key loop and grabs focus when clicked instead.
final class QuickAddView: HighlightingRowView, NSTextFieldDelegate {
    private let field = TransparentTextField()
    private let onSubmit: (String) -> Void

    override var acceptsFirstResponder: Bool { false }

    init(strings: Strings, width: CGFloat, onSubmit: @escaping (String) -> Void) {
        self.onSubmit = onSubmit
        let height: CGFloat = 26
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let buttonWidth: CGFloat = 18
        let fieldWidth = width - MenuRowStyle.horizontalInset * 2 - buttonWidth - 6

        field.frame = NSRect(x: MenuRowStyle.horizontalInset, y: 4, width: fieldWidth, height: 18)
        field.placeholderString = strings.addPlaceholder
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.backgroundColor = .clear
        (field.cell as? NSTextFieldCell)?.drawsBackground = false
        field.focusRingType = .none
        field.font = MenuRowStyle.font
        field.delegate = self
        field.target = self
        field.action = #selector(submit)
        addSubview(field)

        let button = NSButton()
        button.frame = NSRect(
            x: width - MenuRowStyle.horizontalInset - buttonWidth,
            y: (height - 16) / 2,
            width: buttonWidth,
            height: 16
        )
        button.setButtonType(.momentaryChange)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.image = NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: strings.addButton)
        button.contentTintColor = .controlAccentColor
        button.target = self
        button.action = #selector(submit)
        addSubview(button)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func mouseDown(with event: NSEvent) {
        focus()
    }

    /// Used by ⌘N.
    func focus() {
        window?.makeFirstResponder(field)
        field.clearEditorBackground()
    }

    @objc private func submit() {
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        field.stringValue = ""
        onSubmit(text)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        submit()
        return true
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        field.clearEditorBackground()
    }
}

/// The desktop card's disclosure indicator is `chevron.right` / `chevron.down`
/// at 9pt semibold, so the menu uses the same symbols. They are rendered to
/// bitmaps once at launch: asking AppKit for a symbol image while a menu is
/// being rebuilt stalls that rebuild.
enum DisclosureImage {
    private static var cache: [Bool: NSImage] = [:]

    static func warm() {
        _ = expanded(true)
        _ = expanded(false)
    }

    /// Drops the rendered images so the next request picks up the new appearance
    /// colour.
    static func invalidate() {
        cache.removeAll()
    }

    static func expanded(_ isExpanded: Bool) -> NSImage {
        if let cached = cache[isExpanded] { return cached }
        let name = isExpanded ? "chevron.down" : "chevron.right"
        // Colour baked into the symbol: template tinting inside a menu item view
        // is unreliable.
        let size = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.secondaryLabelColor]))
        let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(size)

        let image = symbol ?? NSImage(size: NSSize(width: 10, height: 12))
        image.isTemplate = false
        cache[isExpanded] = image
        return image
    }
}
