import Combine
import Foundation

/// Reads `~/Documents/todo/todo.md`, keeps the parsed list in memory, and writes
/// checkbox changes back to the file.
@MainActor
public final class TodoStore: ObservableObject {
    public static let shared = TodoStore()

    public let fileURL: URL
    public let strings: Strings
    @Published public private(set) var items: [TodoItem] = []
    @Published public private(set) var errorMessage: String?

    public var openItems: [TodoItem] { items.filter { !$0.checked } }
    public var completedItems: [TodoItem] { items.filter(\.checked) }
    public var badgeTitle: String { openItems.isEmpty ? "" : "\(openItems.count)" }

    /// Also the strings the accessibility tree exposes for the menu bar item,
    /// which makes the count verifiable from `osascript`.
    public var menuBarAccessibilityLabel: String {
        strings.menuBarLabel(openItems.count)
    }

    private var fileWatcher: DispatchSourceFileSystemObject?
    private var directoryWatcher: DispatchSourceFileSystemObject?
    private var reloadWork: DispatchWorkItem?

    public init(fileURL: URL? = nil, strings: Strings = AppLanguage.current.strings) {
        self.strings = strings
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Documents")
        self.fileURL = fileURL
            ?? documents.appendingPathComponent("todo", isDirectory: true)
                .appendingPathComponent("todo.md")
        ensureFileExists()
        reload()
        startWatching()
    }

    // MARK: - Reading

    public func reload() {
        do {
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            let parsed = TodoParser.items(in: source)
            if parsed != items { items = parsed }
            if errorMessage != nil { errorMessage = nil }
        } catch {
            errorMessage = strings.unreadable(fileURL.path)
        }
    }

    // MARK: - Writing

    /// Reads the file fresh, flips the box, writes it back whole.
    public func toggle(_ item: TodoItem) {
        do {
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            guard let updated = TodoParser.toggling(item, in: source) else {
                errorMessage = strings.fileChanged
                reload()
                return
            }
            try write(updated)
            reload()
        } catch {
            errorMessage = strings.writeFailed((error as NSError).localizedDescription)
        }
    }

    public func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let source = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
            try write(TodoParser.appending(trimmed, to: source))
            reload()
        } catch {
            errorMessage = strings.writeFailed((error as NSError).localizedDescription)
        }
    }

    /// Removes every completed row from the file.
    public func deleteCompleted() {
        do {
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            try write(TodoParser.removingCompleted(from: source))
            reload()
        } catch {
            errorMessage = strings.writeFailed((error as NSError).localizedDescription)
        }
    }

    private func write(_ content: String) throws {
        try Data(content.utf8).write(to: fileURL, options: .atomic)
    }

    private func ensureFileExists() {
        guard !FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? Data(strings.template.utf8).write(to: fileURL, options: .atomic)
    }

    // MARK: - Watching

    /// Two watchers: the file itself catches in-place edits, the directory
    /// catches atomic saves that replace the file (most editors do this).
    private func startWatching() {
        observe(fileURL) { [weak self] source in self?.fileWatcher = source }
        observe(fileURL.deletingLastPathComponent()) { [weak self] source in self?.directoryWatcher = source }
    }

    private func observe(_ url: URL, store: @escaping (DispatchSourceFileSystemObject?) -> Void) {
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .extend, .rename, .delete, .attrib, .revoke],
            queue: .main
        )
        source.setEventHandler { [weak self] in self?.scheduleReload() }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        store(source)
    }

    private func scheduleReload() {
        reloadWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.reload()
            // Re-arm the file watcher: an atomic save closed the old handle.
            self.fileWatcher?.cancel()
            self.fileWatcher = nil
            self.observe(self.fileURL) { [weak self] source in self?.fileWatcher = source }
        }
        reloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }
}
