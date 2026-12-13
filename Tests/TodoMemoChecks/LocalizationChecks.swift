import Foundation
import TodoMemoCore

func localizationChecks() {
    check("resolve zh-Hans", AppLanguage.resolve(preferredLanguages: ["zh-Hans-CN"]) == .zh)
    check("resolve zh-Hant", AppLanguage.resolve(preferredLanguages: ["zh-Hant-TW"]) == .zh)
    check("resolve en", AppLanguage.resolve(preferredLanguages: ["en-US"]) == .en)
    check("resolve falls back to English", AppLanguage.resolve(preferredLanguages: []) == .en)
    check("resolve skips empty", AppLanguage.resolve(preferredLanguages: ["", "zh-Hans"]) == .zh)

    let zh = Strings(language: .zh)
    let en = Strings(language: .en)

    check("zh open count", zh.openCount(3) == "3 项待办", zh.openCount(3))
    check("en open count", en.openCount(3) == "3 open", en.openCount(3))
    check("en singular", en.openCount(1) == "1 open", en.openCount(1))
    check("zh all done", zh.openCount(0) == zh.allDone)
    check("en all done", en.openCount(0) == "All done")
    check("zh menu bar label", zh.menuBarLabel(2).contains("2"))
    check("en menu bar label", en.menuBarLabel(2) == "TodoMemo, 2 open", en.menuBarLabel(2))
    check("en empty menu bar label", en.menuBarLabel(0).contains("nothing open"))

    // Templates must produce the same two rows in both languages.
    check("zh template rows", TodoParser.items(in: zh.template).count == 2)
    check("en template rows", TodoParser.items(in: en.template).count == 2)
    check("en template is unchecked", TodoParser.items(in: en.template).allSatisfy { !$0.checked })

    // Nothing English-facing may still carry Chinese characters.
    let englishStrings = [
        en.addPlaceholder, en.nothingOpen, en.allDone, en.completedSection,
        en.markDone, en.markNotDone, en.menuDesktopPanel, en.menuKeepOnTop, en.menuAbout,
        en.menuOpenFile, en.menuReveal, en.menuQuit, en.panelDragHint,
        en.fileChanged, en.template, en.openCount(1), en.openCount(5),
        en.menuBarLabel(1), en.menuBarLabel(0), en.unreadable("/tmp/x"), en.writeFailed("x"),
    ]
    let chinese = englishStrings.filter { $0.unicodeScalars.contains { scalar in
        (0x4E00...0x9FFF).contains(scalar.value) || (0x3000...0x303F).contains(scalar.value)
    } }
    check("English strings contain no Chinese", chinese.isEmpty, chinese.joined(separator: " | "))

    // Menu labels have to stay short enough for a 320pt panel row.
    let widest = englishStrings.filter { $0 != en.template }.map(\.count).max() ?? 0
    check("English strings stay short", widest < 90, "longest \(widest) chars")
}

func listMetricsChecks() {
    check("metrics cap allows ten rows",
          ListMetrics.visibleHeight(rowHeights: Array(repeating: 20, count: 3), spacing: 6, padding: 12)
            == 20 * 3 + 6 * 2 + 12)
    check("metrics cap stops at ten",
          ListMetrics.visibleHeight(rowHeights: Array(repeating: 20, count: 12), spacing: 6, padding: 12)
            == 20 * 10 + 6 * 9 + 12)
    check("metrics with no rows", ListMetrics.visibleHeight(rowHeights: [], spacing: 6, padding: 12) == 12)
    check("metrics with one row",
          ListMetrics.visibleHeight(rowHeights: [30], spacing: 6, padding: 12) == 42)
    check("metrics scrolling at eleven", ListMetrics.needsScrolling(rowHeights: Array(repeating: 20, count: 11)))
    check("metrics no scrolling at ten", !ListMetrics.needsScrolling(rowHeights: Array(repeating: 20, count: 10)))
    check("metrics max is ten", ListMetrics.maxVisibleRows == 10)
}
