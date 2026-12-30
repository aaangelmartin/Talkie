import Contracts
import Foundation
import SQLite3

public struct Term: Codable, Sendable, Equatable {
  public enum Source: String, Codable, Sendable {
    case manual, learned, imported, project, technical
  }
  public let word: String
  public let source: Source
  public let spoken: [String]
  public init(_ word: String, source: Source, spoken: [String] = []) {
    self.word = word
    self.source = source
    self.spoken = spoken
  }
}

@MainActor public final class History: Store {
  private let db: Database
  package var connection: OpaquePointer { db.handle }
  public init(_ url: URL) throws {
    db = try Database(url)
    guard try db.strings("PRAGMA journal_mode=WAL").first == "wal" else {
      throw DatabaseError(code: SQLITE_CANTOPEN)
    }
    try db.run("PRAGMA synchronous=FULL")
    try db.transaction {
      switch try db.strings("PRAGMA user_version").first {
      case "0":
        try db.run(
          """
          CREATE TABLE history(
            id TEXT PRIMARY KEY, payload TEXT NOT NULL CHECK(json_valid(payload)),
            original TEXT AS (json_extract(payload,'$.original.plain')),
            corrected TEXT AS (json_extract(payload,'$.text')),
            created REAL AS (json_extract(payload,'$.date')),
            kind TEXT AS (json_extract(payload,'$.kind')))
          """)
        try db.run("CREATE INDEX recent ON history(created DESC)")
        try db.run(
          "CREATE TABLE preferences(id INTEGER PRIMARY KEY CHECK(id=1), payload TEXT NOT NULL)")
        try db.run(
          "CREATE TABLE terms(word TEXT PRIMARY KEY, source TEXT NOT NULL, payload TEXT NOT NULL)")
        try db.run(
          "CREATE TABLE votes(dictation TEXT, heard TEXT, word TEXT, PRIMARY KEY(dictation,heard,word))"
        )
        try db.run("CREATE INDEX pairs ON votes(heard,word)")
        try db.run("CREATE TABLE blocks(heard TEXT, word TEXT, PRIMARY KEY(heard,word))")
        if try !db.run("SELECT 1 FROM sqlite_master WHERE type='table' AND name='records'").isEmpty
        {
          let decoder = JSONDecoder()
          for row in try db.run("SELECT body FROM records WHERE kind='entry' ORDER BY rowid") {
            try save(decoder.decode(Entry.self, from: row))
          }
          for row in try db.run("SELECT body FROM records WHERE kind='settings'") {
            try update(decoder.decode(Preferences.self, from: row))
          }
          for row in try db.run("SELECT body FROM records WHERE kind='correction'") {
            try apply(decoder.decode(Correction.self, from: row))
          }
          guard
            try db.run("SELECT 1 FROM records WHERE kind NOT IN ('entry','settings','correction')")
              .isEmpty
          else { throw CocoaError(.coderInvalidValue) }
          try db.run("DROP TABLE records")
        }
        try db.run("PRAGMA user_version=1")
      case "1": break
      default: throw CocoaError(.coderInvalidValue)
      }
    }
  }
  private func json(_ value: some Encodable) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
  }
  public func save(_ entry: Entry) throws {
    try db.run(
      "INSERT OR REPLACE INTO history(id,payload) VALUES(?,?)",
      [entry.audio.id.uuidString, try json(entry)])
  }
  public func history() throws -> [Entry] {
    try db.run("SELECT payload FROM history ORDER BY created DESC,rowid DESC").map {
      try JSONDecoder().decode(Entry.self, from: $0)
    }
  }
  public func update(_ preferences: Preferences) throws {
    try db.run("INSERT OR REPLACE INTO preferences VALUES(1,?)", [try json(preferences)])
  }
  public func preferences() throws -> Preferences {
    guard let data = try db.run("SELECT payload FROM preferences").first else {
      return Preferences()
    }
    return try JSONDecoder().decode(Preferences.self, from: data)
  }
  public func learn(_ correction: Correction) throws {
    try db.transaction { try apply(correction) }
  }
  private func apply(_ correction: Correction) throws {
    let pair = [correction.before, correction.after]
    if correction.undo {
      try db.run("INSERT OR IGNORE INTO blocks VALUES(?,?)", pair)
      try db.run("DELETE FROM votes WHERE heard=? AND word=?", pair)
    } else if try db.run("SELECT 1 FROM blocks WHERE heard=? AND word=?", pair).isEmpty {
      try db.run("INSERT OR IGNORE INTO votes VALUES(?,?,?)", [correction.id.uuidString] + pair)
    }
  }
  public func upsert(_ term: Term) throws {
    try db.run(
      "INSERT OR REPLACE INTO terms VALUES(?,?,?)",
      [term.word, term.source.rawValue, try json(term)])
  }
  public func terms() throws -> [Term] {
    let saved = try db.run("SELECT payload FROM terms").map {
      try JSONDecoder().decode(Term.self, from: $0)
    }
    let learned = try db.strings(
      """
      SELECT json_object('word',word,'source','learned','spoken',json_group_array(heard))
      FROM (SELECT word,heard FROM votes WHERE word NOT IN (SELECT word FROM terms)
        GROUP BY word,heard HAVING COUNT(*)>=2 ORDER BY heard) GROUP BY word
      """
    ).map { try JSONDecoder().decode(Term.self, from: Data($0.utf8)) }
    return (saved + learned).sorted { $0.word < $1.word }
  }
  public func vocabulary() throws -> [String] { try terms().map(\.word) }

  // Only inspect the dedicated recording directory. Never follow a path supplied by a database row.
  public func maintainAudio(in directory: URL, now: Date = Date(), excluding active: Set<UUID> = [])
    throws -> [Audio]
  {
    let files = try FileManager.default.contentsOfDirectory(
      at: directory,
      includingPropertiesForKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey,
      ])
    var recovered = [Audio]()
    for file in files where file.pathExtension == "pcm" {
      guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
        !active.contains(id)
      else { continue }
      let info = try file.resourceValues(forKeys: [
        .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey,
      ])
      guard info.isRegularFile == true, info.isSymbolicLink == false,
        let modified = info.contentModificationDate, let size = info.fileSize
      else { continue }
      if now.timeIntervalSince(modified) >= 86400 {
        try FileManager.default.removeItem(at: file)
      } else if size >= 4, try db.run("SELECT 1 FROM history WHERE id=?", [id.uuidString]).isEmpty {
        recovered.append(Audio(id, file, size / 4, incomplete: true))
      }
    }
    return recovered
  }
}
