import Foundation
import SQLite3

public struct DatabaseError: Error {
  public let code: Int32
}
final class Database {
  let handle: OpaquePointer
  init(_ url: URL) throws {
    var db: OpaquePointer?
    let code = sqlite3_open(url.path, &db)
    guard code == SQLITE_OK, let db else {
      sqlite3_close(db)
      throw DatabaseError(code: code)
    }
    handle = db
    sqlite3_busy_timeout(db, 2000)
  }
  deinit { sqlite3_close(handle) }

  // Statements return their first column as bytes, including text and numeric values.
  @discardableResult func run(_ sql: String, _ values: [String] = []) throws -> [Data] {
    var statement: OpaquePointer?
    try check(sqlite3_prepare_v2(handle, sql, -1, &statement, nil))
    defer { sqlite3_finalize(statement) }
    for (offset, value) in values.enumerated() {
      try check(
        sqlite3_bind_text(
          statement, Int32(offset + 1), value, Int32(value.utf8.count),
          unsafeBitCast(-1, to: sqlite3_destructor_type.self)))
    }
    var rows = [Data]()
    while true {
      let code = sqlite3_step(statement)
      switch code {
      case SQLITE_DONE: return rows
      case SQLITE_ROW:
        if let bytes = sqlite3_column_blob(statement, 0) {
          rows.append(Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0))))
        } else {
          rows.append(Data())
        }
      default: throw DatabaseError(code: code)
      }
    }
  }
  func strings(_ sql: String, _ values: [String] = []) throws -> [String] {
    try run(sql, values).map { String(decoding: $0, as: UTF8.self) }
  }
  func transaction(_ work: () throws -> Void) throws {
    try run("BEGIN IMMEDIATE")
    do {
      try work()
      try run("COMMIT")
    } catch {
      _ = try? run("ROLLBACK")
      throw error
    }
  }
  private func check(_ code: Int32) throws {
    if code != SQLITE_OK { throw DatabaseError(code: code) }
  }
}
