import Contracts
import SwiftUI

extension Edit.Kind {
  /// Changes of words, which the user wants to see. Punctuation and lists speak for themselves.
  var isWord: Bool { [.fusion, .term, .symbol, .correction, .snippet].contains(self) }
}
extension Entry {
  /// The final text with the corrected words in bold.
  var marked: AttributedString {
    var result = AttributedString(text)
    let characters = result.characters
    for edit in edits where edit.kind.isWord && !edit.range.isEmpty && edit.range.upperBound <= characters.count {
      let start = characters.index(characters.startIndex, offsetBy: edit.range.lowerBound)
      let end = characters.index(start, offsetBy: edit.range.count)
      result[start..<end].inlinePresentationIntent = .stronglyEmphasized
    }
    return result
  }
  func after(_ edit: Edit) -> String {
    guard edit.range.upperBound <= text.count else { return "" }
    let start = text.index(text.startIndex, offsetBy: edit.range.lowerBound)
    return String(text[start..<text.index(start, offsetBy: edit.range.count)])
  }
}

/// A saved dictation: the whole text, where it went and what to do with it.
struct HistoryRow: View {
  let entry: Entry
  let workspace: Workspace
  let strings: Localization
  var now: Date?
  @State var open = false
  private var details: String {
    let words = entry.edits.count { $0.kind.isWord }
    let last = entry.reason(strings)
      ?? (words > 0 ? strings.count("history.corrected", words) : clock(max(1, entry.audio.samples / API.sampleRate)))
    return [entry.place(workspace, strings), strings.ago(entry.date, now: now ?? Date()), last].joined(separator: " · ")
  }
  private var missed: Bool { entry.reason(strings) != nil }
  var body: some View {
    VStack(spacing: 0) {
      Row(title: Text(entry.marked), detail: details, lead: { EmptyView() }) {
        if !entry.edits.isEmpty {
          Button { open.toggle() } label: {
            Icon("arrow.uturn.backward")
            Text(strings.text(open ? "original.hide" : "original.show"))
          }
          .buttonStyle(.quiet)
        }
        if missed {
          Button(strings.text("copyText")) { workspace.perform(.copyEntry(entry.audio.id)) }.buttonStyle(.rubber)
        } else if entry.edits.isEmpty || open {
          Button { workspace.perform(.copyEntry(entry.audio.id)) } label: { Icon("square.on.square") }
            .buttonStyle(.quiet).accessibilityLabel(strings.text("copyText"))
        }
      }
      if open && !entry.edits.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text(strings.text("original")).type(.glassTime).soft()
          Text(entry.original.plain).type(.body).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
          ForEach(Array(entry.edits.enumerated()), id: \.offset) { i, edit in
            HStack(spacing: 8) {
              Text(change(edit)).type(.body).fixedSize(horizontal: false, vertical: true)
              Spacer(minLength: 0)
              Button(strings.text("undo")) { workspace.perform(.revert(entry.audio.id, edit: i)) }
                .buttonStyle(.rubber).accessibilityHint(change(edit))
            }
          }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .skin(.screen, Corner(Radius.inset))
        .padding(.horizontal, 14).padding(.bottom, 14)
      }
    }
  }
  private func change(_ edit: Edit) -> String {
    let (before, after) = (edit.before, entry.after(edit))
    func quoted(_ text: String) -> String {
      let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
      return clean.isEmpty ? strings.text("edit.space") : "“\(clean)”"
    }
    if after.isEmpty { return strings.text("edit.removed", quoted(before)) }
    if before.isEmpty { return strings.text("edit.added", quoted(after)) }
    return quoted(before) + " → " + quoted(after)
  }
}

struct HistoryView: View {
  let workspace: Workspace
  let strings: Localization
  var now: Date?
  var body: some View {
    let entries = workspace.history.filter(\.hasText)
    Shell {
      WindowButtons(zooms: true)
    } title: {
      Text(strings.text("history"))
    } trailing: {
      Light(lamp: workspace.capture == .recording ? .rec : workspace.lamp)
    } content: {
      Pane {
        if !workspace.recovered.isEmpty {
          Listing(radius: Radius.inset) {
            ForEach(workspace.recovered, id: \.id) { clip in RecoveredRow(clip: clip, workspace: workspace, strings: strings) }
          }
        }
        if entries.isEmpty {
          Text(strings.text("history.empty")).type(.body).soft().padding(.horizontal, 14)
        } else {
          Listing(radius: Radius.inset) {
            ForEach(entries, id: \.audio.id) { entry in
              HistoryRow(entry: entry, workspace: workspace, strings: strings, now: now)
            }
          }
          Listing(radius: Radius.inset) { ClearRow(workspace: workspace, strings: strings) }
        }
      }
    }
  }
}
/// Audio of a dictation that never became text. Nothing is pasted when it is recovered.
struct RecoveredRow: View {
  let clip: Audio
  let workspace: Workspace
  let strings: Localization
  var body: some View {
    let working = workspace.recovering == clip.id
    Row(
      title: Text(strings.text("recovered.title")),
      detail: clock(max(1, clip.samples / API.sampleRate)) + " · "
        + strings.text(working ? "pill.transcribing" : "recovered.detail"),
      strong: true, lead: { Icon("exclamationmark.triangle") }
    ) {
      Button(strings.text("delete")) { workspace.perform(.discardRecovered(clip.id)) }.buttonStyle(.quiet)
        .disabled(working)
      Button(strings.text("recover")) { workspace.perform(.recover(clip.id)) }.buttonStyle(.main)
        .disabled(workspace.recovering != nil || !workspace.missing.filter { $0 == .model }.isEmpty)
    }
  }
}
