import Foundation

// Optimized Swift traps can otherwise lose both the failed expression's location and stdout.
func precondition(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String = "",
  file: StaticString = #fileID, line: UInt = #line) {
  guard !condition() else { return }
  print("FAIL \(file):\(line) \(message())")
  fflush(nil)
  Swift.preconditionFailure("Check failed", file: file, line: line)
}
