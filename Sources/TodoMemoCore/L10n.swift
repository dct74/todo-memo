import Foundation

/// Picks Chinese or English from the app's resolved language, and carries every
/// user-visible string so no literal ends up baked into a view.
public enum AppLanguage: String, Sendable, Equatable, CaseIterable {
    case zh
    case en

    public static func resolve(preferredLanguages: [String]) -> AppLanguage {
        guard let first = preferredLanguages.first(where: { !$0.isEmpty }) else { return .en }
        return first.lowercased().hasPrefix("zh") ? .zh : .en
    }

    /// `AppleLanguages` already reflects a per-app language override in
    /// System Settings, so this follows the switch without a relaunch prompt.
    public static var current: AppLanguage {
        let preferred = UserDefaults.standard.array(forKey: "AppleLanguages") as? [String]
            ?? Locale.preferredLanguages
        return resolve(preferredLanguages: preferred)
    }

    public var strings: Strings { Strings(language: self) }
}

public struct Strings: Sendable, Equatable {
    public let language: AppLanguage

    public init(language: AppLanguage) {
        self.language = language
    }

    private func pick(_ zh: String, _ en: String) -> String {
        language == .zh ? zh : en
    }

    // MARK: List

    public var addPlaceholder: String { pick("添加待办…", "Add a todo…") }
    public var addButton: String { pick("添加", "Add") }
    public var nothingOpen: String { pick("没有未完成的事", "Nothing open") }
    public var allDone: String { pick("全部完成", "All done") }
    public var completedSection: String { pick("已完成", "Completed") }
    public var markDone: String { pick("标记为已完成", "Mark as done") }
    public var markNotDone: String { pick("标记为未完成", "Mark as not done") }

    /// "4 项待办" / "4 open"
    public func openCount(_ count: Int) -> String {
        guard count > 0 else { return allDone }
        return pick("\(count) 项待办", count == 1 ? "1 open" : "\(count) open")
    }

    /// Accessibility text on the menu bar item.
    public func menuBarLabel(_ count: Int) -> String {
        guard count > 0 else { return pick("TodoMemo，没有未完成待办", "TodoMemo, nothing open") }
        return pick("TodoMemo，\(count) 项待办", "TodoMemo, \(count) open")
    }

    // MARK: Menus

    public var menuDesktopPanel: String { pick("桌面悬浮面板", "Desktop Panel") }
    public var menuKeepOnTop: String { pick("置顶显示", "Keep on Top") }
    public var menuAbout: String { pick("关于 TodoMemo", "About TodoMemo") }
    public var menuOpenFile: String { pick("用默认程序打开", "Open in Default App") }
    public var menuOpenFileDetail: String { pick("todo.md", "todo.md") }
    public var menuDeleteCompleted: String { pick("清除已完成", "Delete Completed") }
    public func deleteCompletedPrompt(_ count: Int) -> String {
        pick("删除 \(count) 条已完成的待办？不可撤销。", count == 1
             ? "Delete 1 completed item? This can't be undone."
             : "Delete \(count) completed items? This can't be undone.")
    }
    public var deleteAction: String { pick("删除", "Delete") }
    public var cancelAction: String { pick("取消", "Cancel") }

    public var menuReveal: String { pick("在 Finder 中显示", "Show in Finder") }
    public var menuQuit: String { pick("退出 TodoMemo", "Quit TodoMemo") }
    public var panelDragHint: String { pick("拖动这里移动面板", "Drag here to move") }

    // MARK: Errors

    public func unreadable(_ path: String) -> String {
        pick("读不到 \(path)", "Can't read \(path)")
    }

    public func writeFailed(_ reason: String) -> String {
        pick("写入失败：\(reason)", "Write failed: \(reason)")
    }

    public var fileChanged: String { pick("文件已变动，已重新读取", "File changed — reloaded") }

    // MARK: New file template

    public var template: String {
        pick(
            """
            # 待办

            - [ ] 点一下圆圈就能勾掉，**粗体**、`代码`、[链接](https://example.com) 都会渲染
            - [ ] 用任何编辑器改这个文件都行，菜单栏会自动刷新

            """,
            """
            # Todos

            - [ ] Click the circle to tick something off; **bold**, `code` and [links](https://example.com) render
            - [ ] Edit this file in any editor — the menu bar picks it up automatically

            """
        )
    }
}
