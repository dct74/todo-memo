import Foundation

/// One `- [ ]` / `- [x]` line found in a Markdown file.
public struct TodoItem: Identifiable, Equatable, Sendable {
    /// UTF-16 offset of the single character inside the brackets (`" "` or `"x"`).
    public let id: Int
    /// Markdown source of the item text, without the bullet and checkbox.
    public let text: String
    public let checked: Bool
    /// 1-based line number in the file.
    public let lineNumber: Int

    public init(id: Int, text: String, checked: Bool, lineNumber: Int) {
        self.id = id
        self.text = text
        self.checked = checked
        self.lineNumber = lineNumber
    }
}

public enum TodoParser {
    private static let pattern = try! NSRegularExpression(
        pattern: "^\\s*[-*+]\\s+\\[([ xX])\\]\\s*(.*)$"
    )

    /// Every checkbox line, in file order, completed ones included.
    public static func items(in source: String) -> [TodoItem] {
        let ns = source as NSString
        var items: [TodoItem] = []
        var location = 0
        var lineNumber = 0

        while location < ns.length {
            var lineStart = 0
            var lineEnd = 0
            var contentsEnd = 0
            ns.getLineStart(
                &lineStart, end: &lineEnd, contentsEnd: &contentsEnd,
                for: NSRange(location: location, length: 0)
            )
            lineNumber += 1
            let line = ns.substring(with: NSRange(location: lineStart, length: contentsEnd - lineStart))
            let lineRange = NSRange(location: 0, length: (line as NSString).length)

            if let match = pattern.firstMatch(in: line, range: lineRange) {
                let stateRange = match.range(at: 1)
                let state = ns.substring(with: NSRange(location: lineStart + stateRange.location, length: 1))
                let text = ns.substring(with: NSRange(
                    location: lineStart + match.range(at: 2).location,
                    length: match.range(at: 2).length
                )).trimmingCharacters(in: .whitespaces)
                items.append(TodoItem(
                    id: lineStart + stateRange.location,
                    text: text,
                    checked: state.lowercased() == "x",
                    lineNumber: lineNumber
                ))
            }

            location = lineEnd
        }
        return items
    }

    /// Flips the checkbox of `item`, returning `nil` when the file no longer
    /// matches what was parsed (someone edited it in the meantime).
    public static func toggling(_ item: TodoItem, in source: String) -> String? {
        let ns = NSMutableString(string: source)
        guard item.id >= 0, item.id < ns.length else { return nil }
        let state = ns.substring(with: NSRange(location: item.id, length: 1))
        guard state == " " || state.lowercased() == "x" else { return nil }
        ns.replaceCharacters(
            in: NSRange(location: item.id, length: 1),
            with: state == " " ? "x" : " "
        )
        return ns as String
    }

    /// Drops every checked row, leaving all other lines untouched.
    public static func removingCompleted(from source: String) -> String {
        let ns = source as NSString
        var kept: [String] = []
        var location = 0
        while location < ns.length {
            var lineStart = 0
            var lineEnd = 0
            var contentsEnd = 0
            ns.getLineStart(
                &lineStart, end: &lineEnd, contentsEnd: &contentsEnd,
                for: NSRange(location: location, length: 0)
            )
            let line = ns.substring(with: NSRange(location: lineStart, length: contentsEnd - lineStart))
            let isCompleted = pattern.firstMatch(
                in: line, range: NSRange(location: 0, length: (line as NSString).length)
            ).map { match in
                let state = (line as NSString).substring(with: match.range(at: 1))
                return state.lowercased() == "x"
            } ?? false
            if !isCompleted { kept.append(line) }
            location = lineEnd
        }
        var result = kept.joined(separator: "\n")
        if !kept.isEmpty { result += "\n" }
        return result
    }

    /// Appends a new unchecked item, keeping a blank line before it.
    public static func appending(_ text: String, to source: String) -> String {
        let line = "- [ ] " + text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else { return line + "\n" }
        if source.hasSuffix("\n") { return source + line + "\n" }
        return source + "\n" + line + "\n"
    }
}
