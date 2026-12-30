import Contracts
import Foundation
import Persistence
import SQLite3

private func interrupt() -> Never {
  kill(getpid(), SIGKILL)
  exit(99)
}
@MainActor func crashChild() throws {
  let args = CommandLine.arguments
  let root = URL(fileURLWithPath: args[2])
  let stage = args[3]
  let db = try History(root.appendingPathComponent("test.sqlite"))
  let id = UUID()
  let file = root.appendingPathComponent(id.uuidString + ".pcm")
  try Data().write(to: file)
  if stage == "open" { interrupt() }
  let handle = try FileHandle(forWritingTo: file)
  try handle.write(contentsOf: Data(repeating: 0, count: 19))
  if stage == "writing" { interrupt() }
  try handle.close()
  if stage == "closed" { interrupt() }
  let entry = Entry(Audio(id, file, 4), Transcript("original"), "edited", "test")
  if stage == "recognized" { interrupt() }
  if stage == "insert" {
    sqlite3_update_hook(db.connection, { _, _, _, _, _ in interrupt() }, nil)
  }
  if stage == "commit" {
    sqlite3_commit_hook(db.connection, { _ in interrupt() }, nil)
  }
  try db.save(entry)
  if stage == "saved" { interrupt() }
  try db.learn(Correction(id, "ritmi", "README"))
  if stage == "undo" {
    sqlite3_update_hook(db.connection, { _, _, _, _, _ in interrupt() }, nil)
    try db.learn(Correction(id, "ritmi", "README", undo: true))
  }
  if stage == "purged" { _ = try db.maintainAudio(in: root, now: Date().addingTimeInterval(86401)) }
  withExtendedLifetime(db) { interrupt() }
}

@MainActor func persistenceTests() throws {
  let fm = FileManager.default
  let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: root, withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: root) }
  for stage in [
    "open", "writing", "closed", "recognized", "insert", "commit", "saved", "undo", "purged",
  ] {
    let dir = root.appendingPathComponent(stage)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
    process.arguments = ["--crash-stage", dir.path, stage]
    try process.run()
    process.waitUntilExit()
    precondition(
      process.terminationReason == .uncaughtSignal && process.terminationStatus == SIGKILL)
    let db = try History(dir.appendingPathComponent("test.sqlite"))
    let clips = try db.maintainAudio(in: dir)
    let rows = try db.history()
    if ["saved", "undo", "purged"].contains(stage) {
      precondition(
        rows.count == 1 && rows[0].original.plain == "original" && rows[0].text == "edited"
          && clips.isEmpty)
      precondition(fm.fileExists(atPath: rows[0].audio.file.path) == (stage != "purged"))
      if stage == "undo" {
        try db.learn(Correction(UUID(), "ritmi", "README"))
        let words = try db.vocabulary()
        precondition(words == ["README"])
      }
    } else {
      precondition(rows.isEmpty)
      if stage == "open" {
        precondition(clips.isEmpty)
      } else {
        precondition(clips.count == 1 && clips[0].samples == 4 && clips[0].incomplete)
      }
    }
  }
  let legacy = root.appendingPathComponent("v1.sqlite")
  let vote = Correction(UUID(), "ritmi", "README")
  do {
    let v1 = try History(legacy)
    let id = UUID()
    try v1.save(Entry(Audio(id, legacy, 1), Transcript("old"), "old", "test"))
    let sql = """
      DROP TABLE corrections;
      UPDATE history SET payload=json_remove(payload,'$.edits');
      CREATE TABLE votes(dictation TEXT, heard TEXT, word TEXT);
      CREATE TABLE blocks(heard TEXT, word TEXT);
      INSERT INTO votes VALUES('\(vote.id.uuidString)','ritmi','README');
      INSERT INTO blocks VALUES('comis','commit');
      PRAGMA user_version=1;
      """
    precondition(sqlite3_exec(v1.connection, sql, nil, nil, nil) == SQLITE_OK)
  }
  let upgraded = try History(legacy)
  let log = try upgraded.corrections()
  let rows = try upgraded.history()
  let again = try History(legacy).corrections()
  precondition(log.count == 2 && log.first == vote && log.last?.undo == true && again == log)
  precondition(rows.first?.edits == [] && rows.first?.text == "old")
  let path = root.appendingPathComponent("old.sqlite")
  var old: OpaquePointer?
  precondition(sqlite3_open(path.path, &old) == SQLITE_OK)
  precondition(
    sqlite3_exec(
      old,
      """
      CREATE TABLE records(kind TEXT,id TEXT,body BLOB,PRIMARY KEY(kind,id));
      INSERT INTO records VALUES('settings','v1','{"tapMS":222}');
      """, nil, nil, nil) == SQLITE_OK)
  sqlite3_close(old)
  let db = try History(path)
  let prefs = try db.preferences()
  precondition(prefs.tapMS == 222)
  let term = Term("example", source: .manual, spoken: ["sample"])
  try db.upsert(term)
  let persisted = try History(path).terms()
  precondition(persisted == [term])
  let id = UUID()
  let file = root.appendingPathComponent(id.uuidString + ".pcm")
  try Data(repeating: 0, count: 16).write(to: file)
  let date = try file.resourceValues(forKeys: [.contentModificationDateKey])
    .contentModificationDate!
  let original = Entry(Audio(id, file, 4), Transcript("plain"), "edited", "test")
  try db.save(original)
  precondition(sqlite3_exec(db.connection, "PRAGMA max_page_count=1", nil, nil, nil) == SQLITE_OK)
  do {
    try db.save(
      Entry(original.audio, original.original, String(repeating: "x", count: 2_000_000), "test"))
    fatalError("SQLite must report a full database")
  } catch let error as DatabaseError { precondition(error.code == SQLITE_FULL) }
  let intact = try db.history()
  precondition(intact == [original] && fm.fileExists(atPath: file.path))
  _ = try db.maintainAudio(in: root, now: date.addingTimeInterval(86399))
  precondition(fm.fileExists(atPath: file.path))
  _ = try db.maintainAudio(in: root, now: date.addingTimeInterval(86400))
  precondition(!fm.fileExists(atPath: file.path))
  print("PASS migration, 9 SIGKILL stages, SQLITE_FULL and 24-hour retention")
}
