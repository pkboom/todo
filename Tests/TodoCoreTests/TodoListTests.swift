import Foundation
import Testing
@testable import TodoCore

@Suite struct TodoListTests {
    @Test func addTrimsAndNeedsTitleOrBody() {
        var list = TodoList()
        list.add(title: "  Taxes  ", body: "  pay by Friday \n")
        list.add(title: "", body: "body only")
        list.add(title: "title only", body: "")
        list.add(title: "   ", body: "\n ")
        #expect(list.items.map(\.title) == ["Taxes", "", "title only"])
        #expect(list.items.map(\.body) == ["pay by Friday", "body only", ""])
    }

    @Test func updateChangesTitleAndBodyAndIgnoresBlank() {
        var list = TodoList()
        let a = list.add(title: "a", body: "first")!
        list.update(a.id, title: " apples ", body: "second ")
        #expect(list.items[0].title == "apples")
        #expect(list.items[0].body == "second")
        list.update(a.id, title: " ", body: "  ")
        #expect(list.items[0].title == "apples")
        #expect(list.items[0].body == "second")
    }

    @Test func displayTitleFallsBackToFirstLineOfBody() {
        #expect(TodoItem(title: "Taxes", body: "pay\nby Friday").displayTitle == "Taxes")
        #expect(TodoItem(title: "", body: "pay\nby Friday").displayTitle == "pay")
        #expect(TodoItem(title: "", body: "").displayTitle == "")
    }

    @Test func removeDeletesOnlyThatItem() {
        var list = TodoList()
        let a = list.add(title: "a", body: "")!
        list.add(title: "b", body: "")
        list.remove(a.id)
        #expect(list.items.map(\.title) == ["b"])
    }

    @Test func moveTakesTheTargetsPlace() {
        var list = TodoList()
        let a = list.add(title: "a", body: "")!
        let b = list.add(title: "b", body: "")!
        let c = list.add(title: "c", body: "")!
        list.move(a.id, to: c.id)
        #expect(list.items.map(\.title) == ["b", "c", "a"])
        list.move(a.id, to: b.id)
        #expect(list.items.map(\.title) == ["a", "b", "c"])
        list.move(b.id, to: b.id)
        list.move(UUID(), to: a.id)
        #expect(list.items.map(\.title) == ["a", "b", "c"])
    }

    @Test func storageFromEnvironmentHonorsTodoFile() {
        #expect(TodoStorage.fromEnvironment(["TODO_FILE": "/tmp/x.json"]).url.path == "/tmp/x.json")
        #expect(TodoStorage.fromEnvironment([:]).url == TodoStorage.defaultURL)
    }
}

@Suite struct TodoStorageTests {
    private func tempStorage() -> (TodoStorage, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (TodoStorage(url: dir.appendingPathComponent("nested/todos.json")), dir)
    }

    private func writeCorrupt(_ storage: TodoStorage) throws -> Data {
        try FileManager.default.createDirectory(at: storage.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = Data("not json".utf8)
        try bytes.write(to: storage.url)
        return bytes
    }

    @Test func loadMissingFileReturnsEmpty() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(try storage.load() == TodoList())
    }

    @Test func storageRoundTrips() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        var list = TodoList()
        list.add(title: "a", body: "line 1\nline 2")
        list.add(title: "", body: "b")
        try storage.save(list)
        #expect(try storage.load() == list)
    }

    @Test func loadMovesLegacyTextIntoBodyWithEmptyTitle() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: storage.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let id = UUID()
        try Data(#"{"items":[{"id":"\#(id.uuidString)","title":"old\nnotes","done":true}]}"#.utf8).write(to: storage.url)
        #expect(try storage.load() == TodoList(items: [TodoItem(id: id, title: "", body: "old\nnotes")]))
    }

    @Test func loadCorruptFileThrowsAndLeavesBytes() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bytes = try writeCorrupt(storage)
        #expect(throws: (any Error).self) { try storage.load() }
        #expect(try Data(contentsOf: storage.url) == bytes)
    }

    @Test func loadUnreadableThrows() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: storage.url, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try storage.load() }
    }

    @MainActor @Test func modelSavesUpdates() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = TodoModel(storage: storage)
        model.update { $0.add(title: "a", body: "") }
        #expect(!model.loadFailed)
        #expect(model.saveError == nil)
        #expect(try storage.load().items.map(\.title) == ["a"])
    }

    @MainActor @Test func modelBlocksChangesAfterLoadFailure() throws {
        let (storage, dir) = tempStorage()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bytes = try writeCorrupt(storage)
        let model = TodoModel(storage: storage)
        #expect(model.loadFailed)
        #expect(model.saveError != nil)
        model.update { $0.add(title: "a", body: "") }
        #expect(model.list.items.isEmpty)
        #expect(try Data(contentsOf: storage.url) == bytes)
    }
}
