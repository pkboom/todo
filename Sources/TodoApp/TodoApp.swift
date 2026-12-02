import AppKit
import Observation
import SwiftUI
import TodoCore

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
        .windowResizability(.contentMinSize)
    }
}

struct ContentView: View {
    @Bindable var model: TodoModel
    @State private var draftTitle = ""
    @State private var draft = ""
    @State private var editor = Editor.adding
    @FocusState private var titleFocused: Bool
    @State private var draggingID: UUID?
    @State private var inputFocused = false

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
        .ignoresSafeArea(edges: .top)
        .background(WindowSizer(defaultSize: NSSize(width: 1080, height: 600)))
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            inputFocused = true
        }
        .onChange(of: model.list.items) { _, items in
            if let id = editor.editingID, !items.contains(where: { $0.id == id }) { closeTask() }
        }
    }

    private var inputColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField("Title", text: $draftTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .focused($titleFocused)
                .onSubmit { inputFocused = true }
                .onExitCommand(perform: closeTask)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(titleFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.1))
                )
                .padding(.bottom, 10)

            NoteEditor(text: $draft, isFocused: $inputFocused, onSelect: { draftTitle = $0 }, onCancel: closeTask)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(inputFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.1))
                )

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
                    Text(editor == .adding ? "Add" : "Update").frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Color(red: 0.17, green: 0.19, blue: 0.23))
                .keyboardShortcut(.return, modifiers: .command)
                .help(editor == .adding ? "Add (⌘Return or ⌘S)" : "Update (⌘Return or ⌘S)")
                .disabled(submitDisabled)
                .background {
                    // A button takes one shortcut, so ⌘S needs its own hidden button.
                    Button("", action: submit)
                        .keyboardShortcut("s", modifiers: .command)
                        .disabled(submitDisabled)
                        .opacity(0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 24)
        .padding(.top, 40)
        .padding(.bottom, 24)
    }

    private var submitDisabled: Bool {
        model.loadFailed || (draftTitle + draft).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var newTaskButton: some View {
        if editor.editingID != nil {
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

    private func newTask() {
        editor = .adding
        draftTitle = ""
        draft = ""
        inputFocused = true
    }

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
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(model.list.items) { item in
                        TodoRow(item: item, model: model, selected: item.id == editor.editingID) {
                            if editor.editingID == item.id { closeTask() } else { openTask(item) }
                        }
                        .opacity(draggingID == item.id ? 0.4 : 1)
                        .onDrag {
                            draggingID = item.id
                            return NSItemProvider(object: item.id.uuidString as NSString)
                        }
                        .onDrop(of: [.text], delegate: ReorderDropDelegate(target: item.id, draggingID: $draggingID, model: model))
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 24)
            }
            .slimScrollbar()
        }
    }

    private func openTask(_ item: TodoItem) {
        let stash = switch editor {
        case .adding: Draft(title: draftTitle, body: draft)
        case .editing(_, let stash): stash
        }
        editor = .editing(item.id, stash: stash)
        draftTitle = item.title
        draft = item.body
        inputFocused = true
    }

    private func closeTask() {
        guard case .editing(_, let stash) = editor else { return }
        editor = .adding
        draftTitle = stash.title
        draft = stash.body
        inputFocused = true
    }

    private func submit() {
        switch editor {
        case .editing(let id, _):
            model.update { $0.update(id, title: draftTitle, body: draft) }
            closeTask()
        case .adding:
            model.update { $0.add(title: draftTitle, body: draft) }
            draftTitle = ""
            draft = ""
        }
    }
}

private struct Draft: Equatable {
    var title: String
    var body: String
}

private enum Editor: Equatable {
    case adding
    case editing(UUID, stash: Draft)

    var editingID: UUID? {
        if case .editing(let id, _) = self { id } else { nil }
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
            Text(verbatim: " ")
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    Text(item.displayTitle).fixedSize()
                }
                .clipped()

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

struct ScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var contentHeight: CGFloat = 0
    var viewportHeight: CGFloat = 0
}

struct SlimThumb: View {
    let metrics: ScrollMetrics
    let scrollTo: (CGFloat) -> Void
    @State private var hovering = false
    @State private var dragStartOffset: CGFloat?

    private let inset: CGFloat = 4
    private let minThumb: CGFloat = 36

    private var scrollable: CGFloat { max(metrics.contentHeight - metrics.viewportHeight, 0) }
    private var track: CGFloat { max(metrics.viewportHeight - inset * 2, 0) }
    private var thumb: CGFloat {
        guard metrics.contentHeight > 0 else { return 0 }
        return min(track, max(minThumb, track * metrics.viewportHeight / metrics.contentHeight))
    }
    private var thumbY: CGFloat {
        guard scrollable > 0 else { return inset }
        return inset + (track - thumb) * min(max(metrics.offset / scrollable, 0), 1)
    }

    var body: some View {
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
                            let start = dragStartOffset ?? metrics.offset
                            if dragStartOffset == nil { dragStartOffset = start }
                            let perPoint = scrollable / max(track - thumb, 1)
                            scrollTo(min(max(start + drag.translation.height * perPoint, 0), scrollable))
                        }
                        .onEnded { _ in dragStartOffset = nil }
                )
        }
    }
}

struct SlimScrollbar: ViewModifier {
    @State private var position = ScrollPosition(edge: .top)
    @State private var metrics = ScrollMetrics()

    func body(content: Content) -> some View {
        content
            .scrollIndicators(.never)
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollMetrics.self) { geo in
                ScrollMetrics(
                    offset: geo.contentOffset.y + geo.contentInsets.top,
                    contentHeight: geo.contentSize.height,
                    viewportHeight: geo.containerSize.height
                )
            } action: { _, new in
                metrics = new
            }
            .overlay(alignment: .topTrailing) {
                SlimThumb(metrics: metrics) { position.scrollTo(y: $0) }
            }
    }
}

extension View {
    func slimScrollbar() -> some View { modifier(SlimScrollbar()) }
}

struct NoteEditor: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    let onSelect: (String) -> Void
    let onCancel: () -> Void
    @State private var metrics = ScrollMetrics()
    @State private var scrollRequest: CGFloat?

    var body: some View {
        NativeTextView(
            text: $text, isFocused: $isFocused, metrics: $metrics, scrollRequest: $scrollRequest,
            onSelect: onSelect, onCancel: onCancel
        )
        .overlay(alignment: .topTrailing) {
            SlimThumb(metrics: metrics) { scrollRequest = $0 }
        }
    }
}

private struct NativeTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    @Binding var metrics: ScrollMetrics
    @Binding var scrollRequest: CGFloat?
    let onSelect: (String) -> Void
    let onCancel: () -> Void

    static let fontSize: CGFloat = 16
    static let lineHeightMultiple: CGFloat = 1.5

    static var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = lineHeightMultiple
        return [.font: NSFont.systemFont(ofSize: fontSize), .paragraphStyle: paragraph, .foregroundColor: NSColor.textColor]
    }

    private static let linkDetector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func style(_ textView: NSTextView) {
        guard let storage = textView.textStorage else { return }
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.setAttributes(attributes, range: full)
        for match in linkDetector.matches(in: storage.string, range: full) {
            if let url = match.url { storage.addAttribute(.link, value: url, range: match.range) }
        }
        storage.endEditing()
        textView.typingAttributes = attributes
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = TextHeightCaretTextView(usingTextLayoutManager: false)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 11, height: 12)
        textView.string = text
        Self.style(textView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.reportMetrics),
            name: NSView.boundsDidChangeNotification, object: scrollView.contentView
        )
        context.coordinator.scrollView = scrollView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        let textView = scrollView.documentView as! NSTextView
        if textView.string != text {
            textView.string = text
            Self.style(textView)
            textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            textView.scroll(.zero)
            DispatchQueue.main.async { context.coordinator.reportMetrics() }
        }
        if isFocused, let window = scrollView.window, window.firstResponder !== textView {
            DispatchQueue.main.async { window.makeFirstResponder(textView) }
        }
        if let y = scrollRequest {
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            DispatchQueue.main.async { scrollRequest = nil }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTextView
        weak var scrollView: NSScrollView?

        init(_ parent: NativeTextView) { self.parent = parent }

        @objc func reportMetrics() {
            guard let scrollView, let textView = scrollView.documentView else { return }
            let new = ScrollMetrics(
                offset: scrollView.contentView.bounds.origin.y,
                contentHeight: textView.frame.height,
                viewportHeight: scrollView.contentView.bounds.height
            )
            if new != parent.metrics { parent.metrics = new }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            NativeTextView.style(textView)
            parent.text = textView.string
            DispatchQueue.main.async { self.reportMetrics() }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let range = textView.selectedRange()
            guard range.length > 0 else { return }
            let words = (textView.string as NSString).substring(with: range).split(whereSeparator: \.isWhitespace)
            guard !words.isEmpty else { return }
            parent.onSelect(words.joined(separator: " "))
        }

        func textDidBeginEditing(_ notification: Notification) { parent.isFocused = true }
        func textDidEndEditing(_ notification: Notification) { parent.isFocused = false }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)),
                 #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                textView.insertNewlineIgnoringFieldEditor(nil)
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}

private final class TextHeightCaretTextView: NSTextView {
    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        super.drawInsertionPoint(in: textHeightRect(rect), color: color, turnedOn: flag)
    }

    private func textHeightRect(_ rect: NSRect) -> NSRect {
        let font = (typingAttributes[.font] as? NSFont) ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let height = min(rect.height, ceil(font.ascender - font.descender))
        return NSRect(x: rect.minX, y: rect.maxY - height, width: rect.width, height: height)
    }
}

private struct ReorderDropDelegate: DropDelegate {
    let target: UUID
    @Binding var draggingID: UUID?
    let model: TodoModel

    func dropEntered(info: DropInfo) {
        guard let id = draggingID, id != target else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            model.update { $0.move(id, to: target) }
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }
}
