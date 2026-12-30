import AppKit
import Synchronization

private final class ClipboardText: NSObject, NSPasteboardItemDataProvider, Sendable {
  let text: String
  let read = Mutex(false)
  init(_ text: String) { self.text = text }
  func pasteboard(
    _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
    provideDataForType type: NSPasteboard.PasteboardType
  ) {
    if item.setString(text, forType: type) { read.withLock { $0 = true } }
  }
}

@MainActor final class SystemClipboard: Clipboard {
  private let board = NSPasteboard.general
  var count: Int { board.changeCount }

  func save() throws -> (@MainActor () -> Void)? {
    guard board.accessBehavior != .alwaysDeny, let items = board.pasteboardItems else { return nil }
    var copies = [NSPasteboardItem]()
    for item in items {
      let copy = NSPasteboardItem()
      for type in item.types {
        guard let data = item.data(forType: type), copy.setData(data, forType: type) else {
          throw CocoaError(.fileReadUnknown)
        }
      }
      copies.append(copy)
    }
    return { [board] in
      board.prepareForNewContents(with: .currentHostOnly)
      if !copies.isEmpty { board.writeObjects(copies) }
    }
  }

  func offer(_ text: String, rollback: (@MainActor () -> Void)?) -> Offer? {
    let provider = ClipboardText(text)
    let item = NSPasteboardItem()
    guard item.setDataProvider(provider, forTypes: [.string]),
      item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
    else { return nil }
    let generation = board.prepareForNewContents(with: .currentHostOnly)
    guard board.writeObjects([item]) else {
      if count == generation { rollback?() }
      return nil
    }
    guard count == generation else { return nil }
    return Offer(count: generation) { provider.read.withLock { $0 } }
  }
}
