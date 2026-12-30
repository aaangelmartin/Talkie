import Contracts
import Foundation

private final class Redirects: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
    guard let url = request.url, url.scheme == "https", let host = url.host,
      host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host.hasSuffix(".hf.co"),
      url.user == nil, url.password == nil else { completionHandler(nil); return }
    var next = URLRequest(url: url)
    next.setValue(task.originalRequest?.value(forHTTPHeaderField: "Range"), forHTTPHeaderField: "Range")
    completionHandler(next)
  }
}

public actor ModelDownload {
  private let root: URL
  private let sizes: [String: Int64]
  private let hashes: [String: String]
  private let session: URLSession
  private var running = false
  public init() {
    root = URL(string: "https://huggingface.co/FluidInference/parakeet-ultra-coreml/resolve/main/")!
    sizes = ModelIntegrity.sizes
    hashes = ModelIntegrity.files
    session = Self.makeSession()
  }
  package init(loopbackPort: Int, bytes: Int64, digest: String) {
    root = URL(string: "http://127.0.0.1:\(loopbackPort)/")!
    sizes = ["fixture": bytes]
    hashes = ["fixture": digest]
    session = Self.makeSession()
  }
  private static func makeSession() -> URLSession {
    let c = URLSessionConfiguration.ephemeral
    c.urlCredentialStorage = nil
    c.httpCookieStorage = nil
    c.httpShouldSetCookies = false
    c.urlCache = nil
    c.httpAdditionalHeaders = ["User-Agent": "Talkie"]
    return URLSession(configuration: c, delegate: Redirects(), delegateQueue: nil)
  }
  deinit { session.invalidateAndCancel() }

  public func install(at target: URL, progress: Sink<ModelProgress>) async throws {
    let fm = FileManager.default
    guard !running, target.isFileURL, !fm.fileExists(atPath: target.path),
      Set(sizes.keys) == Set(hashes.keys) else { throw CocoaError(.fileWriteFileExists) }
    running = true
    defer { running = false }
    let stage = target.appendingPathExtension("partial")
    let total = sizes.values.reduce(0,+)
    var finished: Int64 = 0
    for name in sizes.keys.sorted() {
      try Task.checkCancellation()
      let file = stage.appendingPathComponent(name)
      let dir = file.deletingLastPathComponent()
      try fm.createDirectory(at: dir, withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
      guard file.resolvingSymlinksInPath().path == target.deletingLastPathComponent()
        .resolvingSymlinksInPath().appendingPathComponent(stage.lastPathComponent)
        .appendingPathComponent(name).path else { throw CocoaError(.fileWriteNoPermission) }
      let size = sizes[name]!
      if !fm.fileExists(atPath: file.path) { try Data().write(to: file, options: .withoutOverwriting) }
      let output = try FileHandle(forWritingTo: file)
      defer { try? output.close() }
      var offset = Int64(try output.seekToEnd())
      if offset > size { try output.truncate(atOffset: 0); offset = 0 }
      await progress(.downloading(received: finished + offset, total: total))
      while offset < size {
        try Task.checkCancellation()
        // The helper uses both names for the same published tokenizer.
        let remote = name == "parakeet_v3_vocab.json" ? "parakeet_vocab.json" : name
        var request = URLRequest(url: root.appendingPathComponent(remote))
        let end = min(offset + 8 * 1024 * 1024, size) - 1
        request.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
        let (temp, response) = try await session.download(for: request)
        defer { try? fm.removeItem(at: temp) }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let length = Int64(try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1)
        if http.statusCode == 200 && length == size {
          try output.truncate(atOffset: 0)
          offset = 0
        } else {
          guard http.statusCode == 206, length == end - offset + 1,
            http.value(forHTTPHeaderField: "Content-Range") == "bytes \(offset)-\(end)/\(size)"
          else { throw URLError(.badServerResponse) }
        }
        let input = try FileHandle(forReadingFrom: temp)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: 512 * 1024), !chunk.isEmpty {
          try Task.checkCancellation()
          try output.write(contentsOf: chunk)
          offset += Int64(chunk.count)
          await progress(.downloading(received: finished + offset, total: total))
        }
      }
      try output.synchronize()
      guard try ModelIntegrity.digest(file) == hashes[name] else {
        try fm.removeItem(at: file)
        throw CocoaError(.fileReadCorruptFile)
      }
      finished += size
    }
    await progress(.verifying)
    if hashes == ModelIntegrity.files { try ModelIntegrity.verify(stage) }
    try Task.checkCancellation()
    try fm.moveItem(at: stage, to: target)
    await progress(.ready)
  }
}
