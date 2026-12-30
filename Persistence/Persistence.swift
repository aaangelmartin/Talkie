import Contracts
import Foundation
import SQLite3

private final class Database {
  let handle: OpaquePointer
  init(_ url: URL) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else {
      sqlite3_close(db)
      throw CocoaError(.fileWriteUnknown)
    }
    handle = db
  }
  deinit { sqlite3_close(handle) }
}

@MainActor public final class History: Store {
  private let db: Database
  public init(_ url: URL) throws {
    db = try Database(url)
    try execute(
      "CREATE TABLE IF NOT EXISTS records(kind TEXT, id TEXT, body BLOB NOT NULL, PRIMARY KEY(kind,id))"
    )
  }
  @discardableResult private func execute(_ sql: String, binding: Data? = nil) throws -> [Data] {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db.handle, sql, -1, &statement, nil) == SQLITE_OK else {
      throw CocoaError(.fileWriteUnknown)
    }
    defer { sqlite3_finalize(statement) }
    if let binding {
      let code = binding.withUnsafeBytes {
        sqlite3_bind_blob(
          statement, 1, $0.baseAddress, Int32($0.count),
          unsafeBitCast(-1, to: sqlite3_destructor_type.self))
      }
      guard code == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
    }
    var rows = [Data]()
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_DONE: return rows
      case SQLITE_ROW:
        guard let bytes = sqlite3_column_blob(statement, 0) else {
          throw CocoaError(.fileReadCorruptFile)
        }
        rows.append(Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0))))
      default: throw CocoaError(.fileWriteUnknown)
      }
    }
  }
  public func save(_ entry: Entry) throws {
    try execute(
      "INSERT OR REPLACE INTO records VALUES('entry','\(entry.audio.id.uuidString)',?)",
      binding: JSONEncoder().encode(entry))
  }
  public func history() throws -> [Entry] {
    try execute("SELECT body FROM records WHERE kind='entry' ORDER BY rowid DESC").map {
      try JSONDecoder().decode(Entry.self, from: $0)
    }
  }
  public func update(_ preferences: Preferences) throws {
    try execute(
      "INSERT OR REPLACE INTO records VALUES('settings','v1',?)",
      binding: JSONEncoder().encode(preferences))
  }
  public func preferences() throws -> Preferences {
    guard let data = try execute("SELECT body FROM records WHERE kind='settings'").first else {
      return Preferences()
    }
    return try JSONDecoder().decode(Preferences.self, from: data)
  }
  public func learn(_ correction: Correction) throws {
    try execute(
      "INSERT OR REPLACE INTO records VALUES('correction','\(correction.id.uuidString)',?)",
      binding: JSONEncoder().encode(correction))
  }
  public func vocabulary() throws -> [String] {
    let changes = try execute("SELECT body FROM records WHERE kind='correction'").map {
      try JSONDecoder().decode(Correction.self, from: $0)
    }
    return Dictionary(grouping: changes, by: { $0.after }).filter {
      $0.value.count >= 2 && !$0.value.contains(where: \.undo)
    }.keys.sorted()
  }
}
