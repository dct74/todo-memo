import Foundation
import TodoMemoCore

/// Round-trips against a real file, the way the app uses the store.
@MainActor
func storeChecks() {
    let directory = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("TodoMemoChecks-\(UUID().uuidString)")
    let file = directory.appendingPathComponent("todo.md")
    defer { try? FileManager.default.removeItem(at: directory) }

    let store = TodoStore(fileURL: file, strings: Strings(language: .zh))
    check("store creates missing file", FileManager.default.fileExists(atPath: file.path))
    check("store parses template", store.items.count == 2)

    do {
        store.add("新增一条")
        check("add appends", store.items.count == 3)
        check("add parses text", store.items.last?.text == "新增一条")
        check("add writes to disk",
              (try? String(contentsOf: file, encoding: .utf8))?.contains("- [ ] 新增一条\n") == true)

        store.add("   ")
        check("add ignores blank", store.items.count == 3)

        let first = store.items[0]
        store.toggle(first)
        check("toggle flips state", store.items[0].checked)
        check("toggle writes to disk",
              (try? String(contentsOf: file, encoding: .utf8))?.contains("- [x] 点一下圆圈就能勾掉") == true)
        check("badge counts open items", store.badgeTitle == "2", store.badgeTitle)
        check("accessibility label", store.menuBarAccessibilityLabel.contains("2 项待办"))

        store.toggle(store.items[0])
        check("toggle back", !store.items[0].checked)

        store.toggle(store.items[1])
        check("store deleteCompleted drops rows", {
            store.deleteCompleted()
            return store.items.allSatisfy { !$0.checked }
        }())
        check("store deleteCompleted keeps the file readable", store.errorMessage == nil)

        // Someone deletes the file underneath us.
        try? FileManager.default.removeItem(at: file)
        store.reload()
        check("missing file reports error", store.errorMessage != nil)
    }
}
