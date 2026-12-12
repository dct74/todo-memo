import Foundation
import TodoMemoCore

// Parsing
let source = """
# 待办

- [ ] 第一件事
  - [x] 缩进里的已完成
* [ ] 用星号的
+ [X] 大写 X
- [ ] **粗体** 和 `代码`
不是待办的一行
- [ ] 末尾带空格   
"""

let items = TodoParser.items(in: source)
check("item count", items.count == 6, "got \(items.count)")
check("first unchecked", items[0].text == "第一件事" && !items[0].checked)
check("nested checked", items[1].checked && items[1].text == "缩进里的已完成")
check("star bullet", items[2].text == "用星号的")
check("capital X", items[3].checked && items[3].text == "大写 X")
check("inline markdown kept", items[4].text == "**粗体** 和 `代码`")
check("trailing spaces trimmed", items[4].text.hasSuffix("`代码`"))
check("line numbers", items.map(\.lineNumber) == [3, 4, 5, 6, 7, 9], "\(items.map(\.lineNumber))")

// Toggling writes exactly one character
let toggled = TodoParser.toggling(items[0], in: source)
check("toggle returns text", toggled != nil)
check("toggle flips only the box", toggled == source.replacingOccurrences(of: "- [ ] 第一件事", with: "- [x] 第一件事"))
check("toggle back", TodoParser.toggling(TodoParser.items(in: toggled!)[0], in: toggled!) == source)

// Refuses to write when the file moved underneath us
let stale = TodoItem(id: 3, text: "x", checked: false, lineNumber: 1)
check("stale offset rejected", TodoParser.toggling(stale, in: source) == nil)
check("out of range rejected", TodoParser.toggling(
    TodoItem(id: 9_999, text: "x", checked: false, lineNumber: 1), in: source) == nil)

// Appending
check("append to empty", TodoParser.appending("新的", to: "") == "- [ ] 新的\n")
check("append keeps newline", TodoParser.appending("新的", to: "# 标题\n") == "# 标题\n- [ ] 新的\n")
check("append without trailing newline", TodoParser.appending("新的", to: "# 标题") == "# 标题\n- [ ] 新的\n")
check("append trims", TodoParser.appending("  空的  ", to: "") == "- [ ] 空的\n")

// Deleting completed rows
let mixed = """
# 待办

- [ ] 留着
- [x] 删掉我
  - [x] 缩进的也删
- [ ] 也留着
* [x] 星号的也删

尾巴
"""
let pruned = TodoParser.removingCompleted(from: mixed)
check("removes completed rows", !pruned.contains("删掉我"))
check("removes nested completed", !pruned.contains("缩进的也删"))
check("removes starred completed", !pruned.contains("星号的也删"))
check("keeps unchecked rows", pruned.contains("- [ ] 留着") && pruned.contains("- [ ] 也留着"))
check("keeps headings and prose", pruned.contains("# 待办") && pruned.contains("尾巴"))
check("keeps file ending newline", pruned.hasSuffix("尾巴\n"), pruned)
check("pruned still parses", TodoParser.items(in: pruned).count == 2)
check("removing from nothing completed", TodoParser.removingCompleted(from: "- [ ] 一\n") == "- [ ] 一\n")
check("removing everything", TodoParser.removingCompleted(from: "- [x] 一\n") == "")
check("removing from empty", TodoParser.removingCompleted(from: "") == "")

// Empty / non-todo files
check("empty source", TodoParser.items(in: "").isEmpty)
check("no todos", TodoParser.items(in: "普通文本\n\n# 标题\n").isEmpty)
check("template parses", TodoParser.items(in: Strings(language: .zh).template).count == 2)

localizationChecks()
listMetricsChecks()
MainActor.assumeIsolated { storeChecks() }
finish()
