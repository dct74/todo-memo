import AppKit
import SwiftUI
import TodoMemoCore

/// Inline Markdown (`**bold**`, `` `code` ``, `[link](url)`) rendered as a
/// single block of text.
enum InlineMarkdown {
    static func attributed(_ source: String, size: CGFloat = 13) -> AttributedString {
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        options.failurePolicy = .returnPartiallyParsedIfPossible
        var text = (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
        text.font = .system(size: size)
        return text
    }
}

// MARK: - Height measurement
//
// Rows report their own height so the list can size itself: content height up
// to ten rows, scrolls beyond that. Nothing is clipped or squeezed.

struct RowHeightKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct RowHeightReader: View {
    let index: Int
    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: RowHeightKey.self, value: [index: proxy.size.height])
        }
    }
}

// MARK: - Row

struct TodoRow: View {
    let item: TodoItem
    let strings: Strings
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button(action: toggle) {
                Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                    .imageScale(.medium)
                    .foregroundStyle(
                        item.checked ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint)
                    )
                    // 20pt target around a 13pt glyph.
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(item.checked ? strings.markNotDone : strings.markDone)

            Text(InlineMarkdown.attributed(item.text))
                .strikethrough(item.checked)
                .foregroundStyle(item.checked ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

// MARK: - List

/// Grows with its content and stops at ten rows.
public struct TodoListView: View {
    @ObservedObject var store: TodoStore

    @State private var draft = ""
    @State private var showCompleted = false
    @State private var rowHeights: [Int: CGFloat] = [:]

    private let spacing: CGFloat = 6
    private let padding: CGFloat = 12

    public init(store: TodoStore) {
        self.store = store
    }

    private var strings: Strings { store.strings }

    // Row indices in display order. The two rows that can both be first (the
    // "nothing open" placeholder and the completed header) must not share an
    // index, or their measured heights collide.
    private var placeholderRows: Int { store.openItems.isEmpty ? 1 : 0 }
    private var openBase: Int { placeholderRows }
    private var completedHeaderIndex: Int { placeholderRows + store.openItems.count }
    private var completedRowBase: Int { completedHeaderIndex + 1 }
    private var visibleRows: Int {
        completedRowBase + (showCompleted ? store.completedItems.count : 0)
    }

    private var orderedRowHeights: [CGFloat] {
        (0..<visibleRows).map { rowHeights[$0] ?? 34 }
    }

    /// Derived from the measured rows alone — deliberately not from the height
    /// the scroll view happened to be given, which would feed back into itself
    /// and leave the list stuck at a too-small height.
    private var listHeight: CGFloat {
        ListMetrics.visibleHeight(
            rowHeights: orderedRowHeights,
            spacing: spacing,
            padding: padding
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                TextField(strings.addPlaceholder, text: $draft)
                    .textFieldStyle(.plain)
                    .onSubmit(add)
                Button(action: add) {
                    Image(systemName: "plus.circle.fill").imageScale(.large)
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    if store.openItems.isEmpty {
                        Text(strings.nothingOpen)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .background(RowHeightReader(index: 0))
                    }
                    ForEach(Array(store.openItems.enumerated()), id: \.element.id) { index, item in
                        TodoRow(item: item, strings: strings) { store.toggle(item) }
                            .background(RowHeightReader(index: openBase + index))
                    }
                    if !store.completedItems.isEmpty {
                        completedHeader
                            .background(RowHeightReader(index: completedHeaderIndex))
                        if showCompleted {
                            ForEach(Array(store.completedItems.enumerated()), id: \.element.id) { row, item in
                                TodoRow(item: item, strings: strings) { store.toggle(item) }
                                    .background(RowHeightReader(index: completedRowBase + row))
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, padding / 2)
            }
            .frame(height: listHeight)

            if let error = store.errorMessage {
                Divider()
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
            }
        }
        .onPreferenceChange(RowHeightKey.self) { rowHeights = $0 }
    }

    private var completedHeader: some View {
        HStack(spacing: 4) {
            Button {
                showCompleted.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showCompleted ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                    Text("\(strings.completedSection) \(store.completedItems.count)")
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                confirmDeleteCompleted()
            } label: {
                // 20pt target so it is not a pixel hunt.
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(strings.menuDeleteCompleted)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    /// Deleting is destructive and there is no undo, so it asks first.
    private func confirmDeleteCompleted() {
        let count = store.completedItems.count
        guard count > 0 else { return }
        let alert = NSAlert()
        alert.messageText = strings.deleteCompletedPrompt(count)
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.addButton(withTitle: strings.deleteAction)
        alert.addButton(withTitle: strings.cancelAction)
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.deleteCompleted()
    }

    private func add() {
        let text = draft
        draft = ""
        store.add(text)
    }
}
