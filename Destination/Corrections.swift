import AppKit
import Contracts

struct WordEdits {
  let id: UUID
  var text: String
  private var changes = [Correction]()

  init(_ id: UUID, _ text: String) {
    self.id = id
    self.text = text
  }

  mutating func update(_ next: String, undo: Bool) -> Correction? {
    guard next != text else { return nil }
    defer { text = next }
    let old = text.split(whereSeparator: { !$0.isLetter })
    let new = next.split(whereSeparator: { !$0.isLetter })
    guard old.count == new.count else {
      changes.removeAll()
      return nil
    }
    let different = old.indices.filter { old[$0] != new[$0] }
    guard different.count == 1, let index = different.first,
      text.replacingCharacters(in: old[index].startIndex..<old[index].endIndex, with: new[index])
        == next
    else {
      changes.removeAll()
      return nil
    }
    let a = String(old[index])
    let b = String(new[index])
    if undo {
      guard let last = changes.last, last.before == b, last.after == a else { return nil }
      changes.removeLast()
      return Correction(id, b, a, undo: true)
    }
    guard max(a.count, b.count) <= 64,
      a.lowercased().difference(from: b.lowercased()).count <= max(2, max(a.count, b.count) / 2)
    else {
      changes.removeAll()
      return nil
    }
    let change = Correction(id, a, b)
    changes.append(change)
    return change
  }
}

@MainActor final class CorrectionWatch {
  private var monitor: Any?
  private var expiry: Task<Void, Never>?
  private var pending: Task<Void, Never>?
  private var edits: WordEdits
  private let start: Int
  private let outside: Int
  private let field: Field
  private let editor: SystemEditor
  private let emit: Sink<Correction>
  private let count = NSPasteboard.general.changeCount
  private let deadline = ContinuousClock.now + .seconds(60)

  init(
    _ id: UUID, _ field: Field, _ state: EditorState, _ range: NSRange,
    _ editor: SystemEditor, _ emit: @escaping Sink<Correction>
  ) {
    self.field = field
    self.editor = editor
    self.emit = emit
    start = range.location
    outside = state.value.utf16.count - range.length
    edits = WordEdits(id, (state.value as NSString).substring(with: range))
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .rightMouseDown]) {
      [weak self] event in
      MainActor.assumeIsolated { self?.input(event) }
    }
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(60))
      self?.stop()
    }
  }

  func stop() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    pending?.cancel()
    expiry?.cancel()
    edits = WordEdits(edits.id, "")
  }

  isolated deinit { stop() }

  private func input(_ event: NSEvent) {
    guard event.type == .keyDown, ![36, 76].contains(event.keyCode),
      NSPasteboard.general.changeCount == count, editor.current() == field
    else {
      stop()
      return
    }
    let command = event.modifierFlags.contains(.command)
    let undo = command && event.keyCode == 6 && !event.modifierFlags.contains(.shift)
    guard !command || undo else {
      stop()
      return
    }
    pending?.cancel()
    pending = Task { [weak self] in
      do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
      guard let self, self.monitor != nil else { return }
      guard .now < self.deadline, NSPasteboard.general.changeCount == self.count,
        let text = self.editor.inserted(self.field, start: self.start, outside: self.outside),
        self.editor.current() == self.field
      else {
        self.stop()
        return
      }
      if let change = self.edits.update(text, undo: undo) { self.emit(change) }
    }
  }
}
