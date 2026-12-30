import Contracts
import Foundation
import Harness
import Interface

@MainActor func interfaceStateTests() throws {
  var prefs = try JSONDecoder().decode(Preferences.self, from: Data(#"{"tapMS":240}"#.utf8))
  precondition(
    prefs.tapMS == 240 && prefs.interfaceLanguage == .english && prefs.sounds && !prefs.openAtLogin)
  prefs.sounds = false
  prefs.openAtLogin = true
  prefs.triggerDevice = "remote"
  for language in InterfaceLanguage.allCases {
    prefs.interfaceLanguage = language
    let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
    precondition(restored == prefs)
  }
  let localization = Localization(
    root: URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
      "Interface"))
  var titles = [String]()
  localization.onChange = { [weak localization] in titles.append(localization?.text("ready") ?? "")
  }
  localization.select(.spanish)
  localization.select(.english)
  precondition(titles == ["Listo", "Ready"])
  for example in Preview.allCases {
    let w = example.make()
    precondition(localization.text(w.status) != w.status)
    w.perform(.talk)
  }
  let fake = Status()
  let source: any InterfaceStatus = fake
  var seen = [InterfaceState]()
  let stop = source.observe { seen.append($0) }
  fake.state.microphones = [Device("input", name: "Mic", state: .active)]
  fake.state.triggers = [Device("remote", name: "DJI", state: .selected)]
  fake.state.languageLimited = true
  fake.state.link = .connected(epoch: 1)
  fake.state.model = .downloading(received: 10, total: 20)
  stop()
  precondition(seen.first == InterfaceState() && seen.last == fake.state && seen.count == 6)
  fake.state.model = .ready
  precondition(seen.count == 6)
  print("PASS v1.1 preferences and interface status")
}
