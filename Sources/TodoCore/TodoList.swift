import Foundation

public struct TodoItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var body: String

    public init(id: UUID = UUID(), title: String, body: String = "") {
        self.id = id
        self.title = title
        self.body = body
    }

    public var displayTitle: String {
        title.isEmpty ? String(body.prefix { !$0.isNewline }) : title
    }

    private enum CodingKeys: String, CodingKey { case id, title, body }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        let title = try c.decode(String.self, forKey: .title)
        if let body = try c.decodeIfPresent(String.self, forKey: .body) {
            self.title = title
            self.body = body
        } else {
            self.title = ""
            self.body = title
        }
    }
}

public struct TodoList: Codable, Equatable, Sendable {
    public private(set) var items: [TodoItem]

    public init(items: [TodoItem] = []) {
        self.items = items
    }

    @discardableResult
    public mutating func add(title: String, body: String) -> TodoItem? {
        guard let (title, body) = Self.cleaned(title: title, body: body) else { return nil }
        let item = TodoItem(title: title, body: body)
        items.append(item)
        return item
    }

    public mutating func update(_ id: UUID, title: String, body: String) {
        guard let (title, body) = Self.cleaned(title: title, body: body),
              let i = items.firstIndex(where: { $0.id == id })
        else { return }
        items[i].title = title
        items[i].body = body
    }

    private static func cleaned(title: String, body: String) -> (String, String)? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty && body.isEmpty ? nil : (title, body)
    }

    public mutating func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
    }

    public mutating func move(_ id: UUID, to targetID: UUID) {
        guard id != targetID,
              let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == targetID })
        else { return }
        items.insert(items.remove(at: from), at: to)
    }
}

public struct TodoStorage: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func fromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> TodoStorage {
        TodoStorage(url: environment["TODO_FILE"].map { URL(fileURLWithPath: $0) } ?? defaultURL)
    }

    public static var defaultURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Todo", isDirectory: true).appendingPathComponent("todos.json")
    }

    public func load() throws -> TodoList {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return TodoList()
        }
        return try JSONDecoder().decode(TodoList.self, from: data)
    }

    public func save(_ list: TodoList) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(list).write(to: url, options: .atomic)
    }
}
