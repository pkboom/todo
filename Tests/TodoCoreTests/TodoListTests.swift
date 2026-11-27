import Foundation
import Testing
@testable import TodoCore

@Suite struct TodoListTests {
    @Test func addTrimsAndIgnoresBlank() {
        var list = TodoList()
        list.add("  buy milk  ")
        list.add("   ")
        list.add("")
        #expect(list.items.map(\.title) == ["buy milk"])
        #expect(list.items[0].done == false)
    }

    @Test func toggleFlipsOnlyThatItem() {
        var list = TodoList()
        let a = list.add("a")!
        list.add("b")
        list.toggle(a.id)
        #expect(list.items.map(\.done) == [true, false])
        list.toggle(a.id)
        #expect(list.items.map(\.done) == [false, false])
    }

    @Test func renameUpdatesTitleAndBlankDeletes() {
        var list = TodoList()
        let a = list.add("a")!
        let b = list.add("b")!
        list.rename(a.id, to: "  apples ")
        #expect(list.items.map(\.title) == ["apples", "b"])
        list.rename(b.id, to: "  ")
        #expect(list.items.map(\.title) == ["apples"])
    }

    @Test func removeAndClearCompleted() {
        var list = TodoList()
        let a = list.add("a")!
        let b = list.add("b")!
        list.add("c")
        list.remove(a.id)
        list.toggle(b.id)
        #expect(list.remainingCount == 1)
        #expect(list.hasCompleted)
        list.clearCompleted()
        #expect(list.items.map(\.title) == ["c"])
        #expect(!list.hasCompleted)
    }

    @Test func visibleFilters() {
        var list = TodoList()
        let a = list.add("a")!
        list.add("b")
        list.toggle(a.id)
        #expect(list.visible(.all).map(\.title) == ["a", "b"])
        #expect(list.visible(.active).map(\.title) == ["b"])
        #expect(list.visible(.completed).map(\.title) == ["a"])
    }

    @Test(arguments: [
        (IndexSet([0]), 3, ["b", "c", "a"]),
        (IndexSet([2]), 0, ["c", "a", "b"]),
        (IndexSet([0, 1]), 3, ["c", "a", "b"]),
        (IndexSet([1]), 1, ["a", "b", "c"]),
    ])
    func moveReordersLikeSwiftUIList(source: IndexSet, destination: Int, expected: [String]) {
        var list = TodoList()
        ["a", "b", "c"].forEach { list.add($0) }
        list.move(fromOffsets: source, toOffset: destination)
        #expect(list.items.map(\.title) == expected)
    }

    @Test func storageRoundTripsAndToleratesBadFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = TodoStorage(url: dir.appendingPathComponent("nested/todos.json"))

        #expect(storage.load() == TodoList())

        var list = TodoList()
        let a = list.add("a")!
        list.add("b")
        list.toggle(a.id)
        try storage.save(list)
        #expect(storage.load() == list)

        try Data("not json".utf8).write(to: storage.url)
        #expect(storage.load() == TodoList())
    }
}
