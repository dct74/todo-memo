import AppKit
import Combine
import SwiftUI
import TodoMemoCore
import TodoMemoUI

/// A real `NSStatusItem` with a real `NSMenu`, the same structure Capit uses:
/// the window, material, rounding and highlight all come from AppKit, so there
/// is nothing to imitate. SwiftUI's `MenuBarExtra` draws its own window, which
/// never matched the system look.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    private let card = DesktopPanelController()
    private var statusItem: NSStatusItem?
    private var menuBuilder: MenuBuilder?
    private var badgeObserver: AnyCancellable?

    @Published private(set) var isCardVisible = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        DisclosureImage.warm()
        UserDefaults.standard.register(defaults: ["showDesktopPanel": true])

        let menu = NSMenu()
        menu.autoenablesItems = false
        let builder = MenuBuilder(actions: self)
        menu.delegate = builder
        menuBuilder = builder

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = menu
        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "checklist",
                accessibilityDescription: TodoStore.shared.strings.menuBarLabel(0)
            )
            button.image?.isTemplate = true
            button.imagePosition = .imageLeading
        }
        statusItem = item
        refreshStatusItem()

        card.onVisibilityChanged = { [weak self] visible in
            guard let self else { return }
            self.isCardVisible = visible
            UserDefaults.standard.set(visible, forKey: "showDesktopPanel")
        }
        if UserDefaults.standard.bool(forKey: "showDesktopPanel") {
            card.show(store: TodoStore.shared)
        }

        badgeObserver = TodoStore.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.refreshStatusItem() }
            }
    }

    /// Icon only: HIG asks menu bar extras not to spend menu bar width on text.
    /// The count lives in the accessibility label and the tooltip.
    private func refreshStatusItem() {
        let store = TodoStore.shared
        statusItem?.button?.image?.accessibilityDescription = store.menuBarAccessibilityLabel
        statusItem?.button?.toolTip = store.menuBarAccessibilityLabel
    }

    // MARK: - Menu actions

    @objc func toggleDesktopPanel() {
        card.toggle(store: TodoStore.shared)
    }

    @objc func openTodoFile() {
        TodoStore.shared.reload()
        NSWorkspace.shared.open(TodoStore.shared.fileURL)
    }

    @objc func revealTodoFile() {
        NSWorkspace.shared.activateFileViewerSelecting([TodoStore.shared.fileURL])
    }

    var isCardPinned: Bool { card.isPinned }

    @objc func toggleKeepOnTop() {
        card.isPinned.toggle()
    }

    @objc func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }
}

/// Rebuilds the menu every time it opens, so the list and the language are
/// always current.
@MainActor
final class MenuBuilder: NSObject, NSMenuDelegate {
    private unowned let actions: AppDelegate
    private let store = TodoStore.shared
    private var showsCompleted: Bool
    private weak var activeMenu: NSMenu?
    private static let width: CGFloat = 300

    init(actions: AppDelegate) {
        self.actions = actions
        self.showsCompleted = UserDefaults.standard.bool(forKey: "showCompletedInMenu")
        super.init()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        store.reload()
        rebuild(menu)
    }

    func rebuild(_ menu: NSMenu) {
        activeMenu = menu
        menu.removeAllItems()
        let strings = store.strings

        // Rows are custom views, so the menu cannot size itself: measure the
        // widest row and use that for every item view.
        let measured = (store.openItems + (showsCompleted ? store.completedItems : []))
            .map { menuAttributed($0.text, checked: $0.checked, secondary: $0.checked) }
        let layoutWidth = menuContentWidth(for: measured)

        menu.addItem(quickAddItem(strings, menu: menu, width: layoutWidth))
        menu.addItem(.separator())

        if store.openItems.isEmpty {
            let empty = NSMenuItem(title: strings.nothingOpen, action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for item in store.openItems {
            menu.addItem(row(for: item, strings: strings, menu: menu, width: layoutWidth))
        }

        if !store.completedItems.isEmpty {
            menu.addItem(completedHeader(strings, menu: menu, width: layoutWidth))
            if showsCompleted {
                for item in store.completedItems {
                    menu.addItem(row(for: item, strings: strings, menu: menu, width: layoutWidth))
                }
            }
        }


        menu.addItem(.separator())
        let cardItem = action(strings.menuDesktopPanel, #selector(AppDelegate.toggleDesktopPanel), keyEquivalent: "")
        // A toggle, so it carries a checkmark instead of a changing title.
        cardItem.state = actions.isCardVisible ? .on : .off
        menu.addItem(cardItem)

        let pinItem = action(strings.menuKeepOnTop, #selector(AppDelegate.toggleKeepOnTop), keyEquivalent: "")
        pinItem.state = actions.isCardPinned ? .on : .off
        menu.addItem(pinItem)
        menu.addItem(action("\(strings.menuOpenFile) \(strings.menuOpenFileDetail)",
                            #selector(AppDelegate.openTodoFile), keyEquivalent: ""))
        menu.addItem(action(strings.menuReveal, #selector(AppDelegate.revealTodoFile), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(action(strings.menuAbout, #selector(AppDelegate.showAbout), keyEquivalent: ""))
        menu.addItem(action(strings.menuQuit, #selector(AppDelegate.quit), keyEquivalent: "q"))
    }

    // MARK: - Items

    private func row(for item: TodoItem, strings: Strings, menu: NSMenu, width: CGFloat) -> NSMenuItem {
        let attributed = menuAttributed(item.text, checked: item.checked, secondary: item.checked)
        let height = menuRowHeight(for: attributed, layoutWidth: width)
        let view = TodoRowView(item: item, strings: strings, width: width, height: height) { [weak self, weak menu] in
            guard let self else { return }
            self.store.toggle(item)
            menu?.cancelTracking()
        }
        return viewItem(view)
    }

    private func quickAddItem(_ strings: Strings, menu: NSMenu, width: CGFloat) -> NSMenuItem {
        let view = QuickAddView(strings: strings, width: width) { [weak self, weak menu] text in
            guard let self, let menu else { return }
            self.store.add(text)
            self.rebuild(menu)
            menu.update()
        }
        return viewItem(view)
    }

    private func completedHeader(_ strings: Strings, menu: NSMenu, width: CGFloat) -> NSMenuItem {
        let view = CompletedHeaderView(
            expanded: showsCompleted,
            count: store.completedItems.count,
            strings: strings,
            width: width
        ) { [weak self] in
            guard let self else { return }
            self.showsCompleted.toggle()
            UserDefaults.standard.set(self.showsCompleted, forKey: "showCompletedInMenu")
            // Hiding items inside an open menu misplaces everything after them,
            // so the section is rebuilt and the menu re-laid out instead.
            self.rebuild(menu)
            menu.update()
        } onDelete: { [weak self] in
            self?.deleteCompleted(menu: menu)
        }
        return viewItem(view)
    }

    private func deleteCompleted(menu: NSMenu) {
        let completed = store.completedItems.count
        guard completed > 0 else { return }
        let alert = NSAlert()
        alert.messageText = store.strings.deleteCompletedPrompt(completed)
        alert.icon = NSApp.applicationIconImage
        alert.addButton(withTitle: store.strings.deleteAction)
        alert.addButton(withTitle: store.strings.cancelAction)
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.deleteCompleted()
        // The menu is still on screen after the alert, so redraw it right away
        // instead of waiting for the next open.
        rebuild(menu)
        menu.update()
    }

    private func action(_ title: String, _ selector: Selector, keyEquivalent: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: keyEquivalent)
        item.target = actions
        return item
    }

    /// `NSMenu` sizes a view item from the view's frame, which is why the row
    /// views measure their text up front.
    private func viewItem(_ view: NSView) -> NSMenuItem {
        let item = NSMenuItem()
        item.view = view
        return item
    }
}

/// The menu's top row: type and press return to add an item.
private struct QuickAddRow: View {
    let strings: Strings
    let onSubmit: (String) -> Void
    @State private var draft = ""

    var body: some View {
        HStack(spacing: 6) {
            TextField(strings.addPlaceholder, text: $draft)
                .textFieldStyle(.plain)
                .onSubmit { submit() }
            Button(action: submit) {
                Image(systemName: "plus.circle.fill").imageScale(.medium)
            }
            .buttonStyle(.plain)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private func submit() {
        let text = draft
        draft = ""
        onSubmit(text)
    }
}
