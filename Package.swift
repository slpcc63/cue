// swift-tools-version: 6.0
import PackageDescription

// Cue follows the same layered structure as Prism (slpcc63/pulse):
// UI → services → domain, with storage behind repository interfaces.
// - CueDomain: Foundation only (types, leave math, engine, notification planner).
// - CuePersistence: phone-only storage behind the Domain's repository protocols.
// - CueServices: EventKit and UserNotifications adapters.
// The iPhone app (Cue.xcodeproj) holds the SwiftUI features.
let package = Package(
    name: "Cue",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CueDomain", targets: ["CueDomain"]),
        .library(name: "CuePersistence", targets: ["CuePersistence"]),
        .library(name: "CueServices", targets: ["CueServices"]),
    ],
    targets: [
        .target(name: "CueDomain", path: "Cue/Domain"),
        .target(name: "CuePersistence", dependencies: ["CueDomain"], path: "Cue/Persistence"),
        .target(name: "CueServices", dependencies: ["CueDomain"], path: "Cue/Services"),
        .testTarget(
            name: "CueTests", dependencies: ["CueDomain", "CuePersistence"], path: "Cue/Tests"),
    ]
)
