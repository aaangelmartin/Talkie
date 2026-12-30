import Contracts
import Core
import Foundation
import Harness
import Session

@MainActor func linkTests() async {
  let editor = Editor()
  let field = Field(1, UUID(), "terminal")
  editor.field = field
  var prefs = Preferences()
  prefs.excluded = ["private"]
  let session = DictationSession(
    prefs, recorder: Microphone(), speech: Voice(), target: editor, engine: Words(), store: Memory()
  )
  func link(_ ms: Int, _ epoch: UInt64 = 1, age: Int = 0) {
    session.process(.gesture(.link(epoch: epoch, ms: ms)), at: ms + age)
  }
  session.process(.gesture(.connected(1)))
  link(0, age: 1000)
  link(1, age: -1)
  link(1000, 2)
  precondition(editor.physicalReturns == 0)
  link(1001, age: 999)
  link(1400, age: 600)
  precondition(editor.physicalReturns == 1)
  link(1401, age: 599)
  precondition(editor.physicalReturns == 2)
  session.process(.remoteDisconnected)
  link(2400)
  session.process(.gesture(.connected(2)))
  link(2800)
  editor.field = Field(2, UUID(), "private")
  link(3200, 2)
  editor.field = nil
  link(3600, 2)
  precondition(editor.physicalReturns == 2)
  editor.field = field
  editor.pasteResult = .unverified
  var status = ""
  session.status = { status = $0 }
  session.process(.gesture(.toggle), at: 4000)
  session.process(.gesture(.toggle), at: 4500)
  editor.willPaste = { link(5000, 2) }
  let deadline = ContinuousClock.now + .seconds(3)
  while status != "confirm" && ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(1)) }
  precondition(status == "confirm" && editor.text == "\n\nplain")
  link(5399, 2)
  precondition(editor.physicalReturns == 2)
  link(5400, 2)
  precondition(status == "ready" && editor.text == "\n\nplain\n" && editor.physicalReturns == 3)
  editor.willPaste = nil
  // A dictation started from the microphone ignores the keyboard, and Esc still reaches the app.
  var watching = false
  session.pending = { watching = $0 }
  session.process(.gesture(.orange(epoch: 2, ms: 9000)), at: 9000)
  precondition(!watching && [.press, .release, .cancel, .send, .chord].allSatisfy { !session.accepts(keyboard: $0) })
  session.process(.gesture(.link(epoch: 2, ms: 9500)), at: 9500)
  precondition(session.accepts(keyboard: .cancel))
  session.process(.gesture(.toggle), at: 9600)
  precondition(watching && session.accepts(keyboard: .cancel))
  // And what the keyboard starts, the microphone does not touch.
  session.process(.gesture(.orange(epoch: 2, ms: 10200)), at: 10200)
  session.process(.gesture(.link(epoch: 2, ms: 10300)), at: 10300)
  precondition(!session.active.isEmpty && watching)
  session.process(.gesture(.cancel), at: 10400)
  print("PASS physical link freshness, debounce, exclusion, disconnect, delivery and confirmation")
}
