import AppKit
import Observation
import SwiftUI
import TodoCore

@MainActor
@Observable
final class TodoModel {
    private(set) var list: TodoList
    var saveError: String?
    private let storage: TodoStorage

    /// TODO_FILE overrides the save location, which keeps manual testing away from real tasks.
    init(storage: TodoStorage = TodoStorage(
        url: ProcessInfo.processInfo.environment["TODO_FILE"].map { URL(fileURLWithPath: $0) } ?? TodoStorage.defaultURL
    )) {
        self.storage = storage
        self.list = storage.load()
    }

    func update(_ change: (inout TodoList) -> Void) {
        change(&list)
        do {
            try storage.save(list)
            saveError = nil
        } catch {
            saveError = "Couldn't save: \(error.localizedDescription)"
        }
    }
}

@main
struct TodoApp: App {
    @State private var model = TodoModel()

    init() {
        // Lets `swift run` show a normal window with a Dock icon, not just the bundled .app.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        Window("Tasks", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 720, minHeight: 420)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 600)
        .windowResizability(.contentMinSize)
    }
}

struct ContentView: View {
    @Bindable var model: TodoModel
    @State private var draft = ""
    /// The task shown in the left column. nil means the left column is adding a new task.
    @State private var selectedID: UUID?
    /// What was typed for a new task before a task was opened, restored on going back.
    @State private var unsavedNewTask = ""
    @FocusState private var inputFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            listColumn
                .frame(maxWidth: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
            Divider()
            inputColumn
                .frame(maxWidth: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        // Lay out from the window's top edge; the hidden title bar leaves only the window buttons there.
        .ignoresSafeArea(edges: .top)
        .background(WindowSizer(defaultSize: NSSize(width: 1080, height: 600)))
        .defaultFocus($inputFocused, true)
        .task {
            // The window isn't key on the first frame, so focusing right away is sometimes dropped.
            try? await Task.sleep(for: .milliseconds(300))
            NSApplication.shared.activate()
            inputFocused = true
        }
        // Launch focus is still racy, so also focus the input whenever the window becomes key.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            inputFocused = true
        }
        // Go back to adding if the open task is deleted.
        .onChange(of: model.list.items) { _, items in
            if let id = selectedID, !items.contains(where: { $0.id == id }) { closeTask() }
        }
    }

    // MARK: Left column

    private var inputColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.title2)
                .lineLimit(1...)
                .focused($inputFocused)
                .onSubmit(submit)
                .onExitCommand { if selectedID != nil { closeTask() } }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(inputFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.1))
                )
                // The text field is only as tall as its text, so a click anywhere in the box focuses it.
                .contentShape(RoundedRectangle(cornerRadius: 10))
                .onTapGesture { inputFocused = true }

            if let error = model.saveError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.top, 8)
            }

            HStack {
                newTaskButton
                Spacer()
                Button(action: submit) {
                    Text(selectedID == nil ? "Add" : "Update").frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Color(red: 0.17, green: 0.19, blue: 0.23))
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 24)
        .padding(.top, 40)
        .padding(.bottom, 24)
    }

    /// Bottom-left, across from Add/Update. Only shown while a task is open.
    @ViewBuilder
    private var newTaskButton: some View {
        if selectedID != nil {
            Button(action: newTask) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 20)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .keyboardShortcut("n", modifiers: .command)
            .help("New task (⌘N)")
        }
    }

    /// Leaves the open task without saving and starts an empty new task.
    private func newTask() {
        if selectedID != nil {
            selectedID = nil
            unsavedNewTask = ""
        }
        draft = ""
        inputFocused = true
    }

    // MARK: Right column

    private var listColumn: some View {
        taskList
            .padding(.top, 40)
            .padding(.bottom, 24)
    }

    @ViewBuilder
    private var taskList: some View {
        if model.list.items.isEmpty {
            Text("No tasks")
                .font(.callout)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            SlimScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.list.items) { item in
                        TodoRow(item: item, model: model, selected: item.id == selectedID) {
                            if selectedID == item.id { closeTask() } else { openTask(item) }
                        }
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 24)
            }
        }
    }

    // MARK: Actions

    private func openTask(_ item: TodoItem) {
        if selectedID == nil { unsavedNewTask = draft }
        selectedID = item.id
        draft = item.title
        inputFocused = true
    }

    private func closeTask() {
        selectedID = nil
        draft = unsavedNewTask
        unsavedNewTask = ""
        inputFocused = true
    }

    private func submit() {
        if let id = selectedID {
            model.update { $0.rename(id, to: draft) }
            closeTask()
        } else {
            model.update { $0.add(draft) }
            draft = ""
        }
    }
}

struct TodoRow: View {
    let item: TodoItem
    let model: TodoModel
    let selected: Bool
    let onOpen: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Text(item.title)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                model.update { $0.remove(item.id) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .help("Delete")
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(selected ? Color.accentColor.opacity(0.12) : .clear)
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 10)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Open", action: onOpen)
            Divider()
            Button("Delete", role: .destructive) { model.update { $0.remove(item.id) } }
        }
    }
}

/// Opens the window at `defaultSize` the first time, then at whatever size the user last left it.
/// SwiftUI's `.defaultSize` alone was not honored for this window.
struct WindowSizer: NSViewRepresentable {
    let defaultSize: NSSize
    private static let autosaveName = "TodoMainWindow"

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            if !window.setFrameUsingName(Self.autosaveName) {
                window.setContentSize(defaultSize)
                window.center()
            }
            window.setFrameAutosaveName(Self.autosaveName)
            window.makeKeyAndOrderFront(nil)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Vertical scroll view with a slim, trackless scrollbar drawn by the app instead of the system one.
/// Scroll with the trackpad or wheel as usual, or drag the bar.
struct SlimScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var position = ScrollPosition(edge: .top)
    @State private var offset: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var hovering = false
    @State private var dragStartOffset: CGFloat?

    private let inset: CGFloat = 4
    private let minThumb: CGFloat = 36

    var body: some View {
        ScrollView(.vertical) {
            content
        }
        .scrollIndicators(.never)
        .scrollPosition($position)
        .onScrollGeometryChange(for: [CGFloat].self) { geo in
            [geo.contentOffset.y + geo.contentInsets.top, geo.contentSize.height, geo.containerSize.height]
        } action: { _, values in
            offset = values[0]
            contentHeight = values[1]
            viewportHeight = values[2]
        }
        .overlay(alignment: .topTrailing) { bar }
    }

    private var scrollable: CGFloat { max(contentHeight - viewportHeight, 0) }
    private var track: CGFloat { max(viewportHeight - inset * 2, 0) }
    private var thumb: CGFloat {
        guard contentHeight > 0 else { return 0 }
        return min(track, max(minThumb, track * viewportHeight / contentHeight))
    }
    private var thumbY: CGFloat {
        guard scrollable > 0 else { return inset }
        return inset + (track - thumb) * min(max(offset / scrollable, 0), 1)
    }

    @ViewBuilder
    private var bar: some View {
        if scrollable > 0 {
            let active = hovering || dragStartOffset != nil
            Capsule()
                .fill(Color.primary.opacity(active ? 0.35 : 0.18))
                .frame(width: active ? 7 : 5, height: thumb)
                .frame(width: 14, height: thumb)
                .contentShape(Rectangle())
                .offset(y: thumbY)
                .padding(.trailing, 4)
                .animation(.easeOut(duration: 0.15), value: active)
                .onHover { hovering = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let start = dragStartOffset ?? offset
                            if dragStartOffset == nil { dragStartOffset = start }
                            let perPoint = scrollable / max(track - thumb, 1)
                            let target = min(max(start + drag.translation.height * perPoint, 0), scrollable)
                            position.scrollTo(y: target)
                        }
                        .onEnded { _ in dragStartOffset = nil }
                )
        }
    }
}
