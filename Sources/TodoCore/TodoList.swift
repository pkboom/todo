import Foundation

public struct TodoItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var done: Bool

    public init(id: UUID = UUID(), title: String, done: Bool = false) {
        self.id = id
        self.title = title
        self.done = done
    }
}

public enum TodoFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case active = "Active"
    case completed = "Completed"

    public var id: String { rawValue }
}

/// The task list and its rules. A value type, so the UI and tests share the same logic.
public struct TodoList: Codable, Equatable, Sendable {
    public private(set) var items: [TodoItem]

    public init(items: [TodoItem] = []) {
        self.items = items
    }

    public var remainingCount: Int { items.filter { !$0.done }.count }
    public var hasCompleted: Bool { items.contains { $0.done } }

    /// Adds a task. Blank or whitespace-only text is ignored.
    @discardableResult
    public mutating func add(_ text: String) -> TodoItem? {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let item = TodoItem(title: title)
        items.append(item)
        return item
    }

    public mutating func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].done.toggle()
    }

    /// Renames a task. Renaming to blank text deletes it.
    public mutating func rename(_ id: UUID, to text: String) {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return remove(id) }
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].title = title
    }

    public mutating func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
    }

    public mutating func clearCompleted() {
        items.removeAll { $0.done }
    }

    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.map { items[$0] }
        var rest = items.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let insertAt = destination - source.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: insertAt)
        items = rest
    }

    public func visible(_ filter: TodoFilter) -> [TodoItem] {
        switch filter {
        case .all: items
        case .active: items.filter { !$0.done }
        case .completed: items.filter { $0.done }
        }
    }
}

/// Reads and writes the list as JSON. A missing or unreadable file loads as an empty list.
public struct TodoStorage: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static var defaultURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Todo", isDirectory: true).appendingPathComponent("todos.json")
    }

    public func load() -> TodoList {
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode(TodoList.self, from: data)
        else { return TodoList() }
        return list
    }

    public func save(_ list: TodoList) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(list).write(to: url, options: .atomic)
    }
}
