import Foundation

@objc public protocol SpeechWire {
  func perform(_ data: Data, reply: @escaping @Sendable (Data) -> Void)
}
public struct Request: Codable, Sendable {
  public let version: Int
  public let model: URL?
  public let audio: Audio?
  public let words: [String]
  public let final: Bool
  public let cancelID: UUID?
  public let idleSeconds: Int
  public init(
    model: URL?, audio: Audio? = nil, words: [String] = [], idleSeconds: Int = 60,
    final: Bool = true, cancelID: UUID? = nil
  ) {
    self.final = final
    self.cancelID = cancelID
    version = API.version
    self.model = model
    self.audio = audio
    self.words = words
    self.idleSeconds = idleSeconds
  }
}
extension Request {
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    version = try c.decode(Int.self, forKey: .version)
    model = try c.decodeIfPresent(URL.self, forKey: .model)
    audio = try c.decodeIfPresent(Audio.self, forKey: .audio)
    words = try c.decode([String].self, forKey: .words)
    idleSeconds = try c.decode(Int.self, forKey: .idleSeconds)
    final = try c.decodeIfPresent(Bool.self, forKey: .final) ?? true
    cancelID = try c.decodeIfPresent(UUID.self, forKey: .cancelID)
  }
}
public struct Response: Codable, Sendable {
  public var pid = ProcessInfo.processInfo.processIdentifier
  public var memory = Footprint()
  public var transcript: Transcript?
  public var failed = false
  public init() {}
}
public struct Footprint: Codable, Sendable, CustomStringConvertible {
  public let physical, neural: Double
  public init() {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
    let capacity = Int(count)
    _ = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    physical = Double(info.phys_footprint) / 1e6
    neural = Double(info.ledger_tag_neural_nofootprint_total) / 1e6
  }
  public var description: String {
    String(format: "%.2f MB physical, %.2f MB neural", physical, neural)
  }
}
