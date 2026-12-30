// swift-tools-version: 6.2
import PackageDescription

let adapters = [
  "Core", "Capture", "Triggers", "Destination", "Language", "Interface", "Persistence", "Rewrite",
]
let package = Package(
  name: "Talkie", platforms: [.macOS(.v26)],
  dependencies: [
    .package(
      url: "https://github.com/FluidInference/FluidAudio.git",
      revision: "07346bf506b60968f88054d58d21e2e0fd66417a", traits: [])
  ],
  targets: [
    .target(name: "Contracts", path: "Contracts"),
    .executableTarget(
      name: "SpeechHelper", dependencies: ["Contracts", "FluidAudio"], path: "SpeechHelper"),
    .executableTarget(
      name: "Talkie", dependencies: ["Contracts"] + adapters.map { .byName(name: $0) }, path: "App"),
    .target(name: "Harness", dependencies: ["Contracts", "Core"], path: "Harness"),
    .executableTarget(
      name: "Checks",
      dependencies: ["Harness", "Contracts", "Persistence", "Core", "Language", "Interface"],
      path: "Tests"),
  ]
    + adapters.map {
      .target(
        name: $0, dependencies: ["Contracts"], path: $0,
        exclude: $0 == "Interface" ? ["es.lproj", "en.lproj"] : [])
    },
  swiftLanguageModes: [.v6]
)
