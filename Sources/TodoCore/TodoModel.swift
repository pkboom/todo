import Foundation
import Observation

@MainActor
@Observable
public final class TodoModel {
    public private(set) var list: TodoList
    public private(set) var loadFailed = false
    public var saveError: String?
    private let storage: TodoStorage

    public init(storage: TodoStorage = .fromEnvironment()) {
        self.storage = storage
        do {
            list = try storage.load()
        } catch {
            list = TodoList()
            loadFailed = true
            saveError = "Couldn't read \(storage.url.path). \(error.localizedDescription) Changes are disabled until the file is fixed and Todo is relaunched."
        }
    }

    public func update(_ change: (inout TodoList) -> Void) {
        guard !loadFailed else { return }
        change(&list)
        do {
            try storage.save(list)
            saveError = nil
        } catch {
            saveError = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
