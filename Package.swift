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
    .target(name: "Session", dependencies: ["Contracts", "Core", "Rewrite"], path: "App/Session"),
    .executableTarget(name: "PasteTarget", path: "Bench/PasteTarget", exclude: ["build"]),
    .target(name: "ModelAssets", dependencies: ["Contracts"], path: "ModelAssets"),
    .target(name: "Contracts", path: "Contracts"),
    .target(
      name: "SpeechEngine", dependencies: ["Contracts", "ModelAssets", "FluidAudio"], path: "SpeechHelper/Engine",
      swiftSettings: [.unsafeFlags(["-enable-testing"])]),
    .executableTarget(
      name: "SpeechHelper", dependencies: ["Contracts", "SpeechEngine"], path: "SpeechHelper",
      exclude: ["Engine"]),
    .executableTarget(
      name: "Talkie", dependencies: ["Contracts", "Session", "Harness", "ModelAssets"] + adapters.map { .byName(name: $0) },
      path: "App", exclude: ["Session"]),
    .target(name: "Harness", dependencies: ["Contracts", "Core", "Language", "Session"], path: "Harness"),
    .executableTarget(
      name: "Checks",
      dependencies: [
        "Harness", "Contracts", "Persistence", "Core", "Language", "Interface", "Capture",
        "Triggers", "Destination", "SpeechEngine", "Session", "Rewrite", "ModelAssets",
      ],
      path: "Tests",
      swiftSettings: [
        .define("SPEECH_CHECKS"), .define("SPEECH_WIRE_CHECKS"), .define("DESTINATION_FIXTURES"),
        .define("DESTINATION_REWRITE_CONTRACT"),
      ]),
  ]
    + adapters.map {
      .target(
        name: $0, dependencies: $0 == "Persistence" ? ["Contracts", "Language"] : ["Contracts"], path: $0,
        exclude: $0 == "Interface" ? ["es.lproj", "en.lproj"] : [],
        swiftSettings: ["Destination", "Interface"].contains($0) ? [.unsafeFlags(["-enable-testing"])] : [])
    },
  swiftLanguageModes: [.v6]
)
