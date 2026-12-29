// swift-tools-version: 6.2

import PackageDescription

// Dependencies point downward only. See AGENTS.md.
// TLDesign is the shared SwiftUI module. It is omitted on Linux.

let coreProducts: [Product] = [
    .library(name: "TLModel", targets: ["TLModel"]),
    .library(name: "TLStore", targets: ["TLStore"]),
    .library(name: "TLIPC", targets: ["TLIPC"]),
    .library(name: "TLCapture", targets: ["TLCapture"]),
    .library(name: "TLSpeech", targets: ["TLSpeech"]),
    .library(name: "TLEmbed", targets: ["TLEmbed"]),
    .library(name: "TLAI", targets: ["TLAI"]),
    .library(name: "TLExtract", targets: ["TLExtract"]),
    .library(name: "TLLinking", targets: ["TLLinking"]),
    .library(name: "TLCorrelation", targets: ["TLCorrelation"]),
    .library(name: "TLFocus", targets: ["TLFocus"]),
    .library(name: "TLPeople", targets: ["TLPeople"]),
    .library(name: "TLExport", targets: ["TLExport"]),
    .library(name: "TLTestSupport", targets: ["TLTestSupport"]),
]

#if os(macOS)
let appleProducts: [Product] = [
    .library(name: "TLDesign", targets: ["TLDesign"]),
]
#else
let appleProducts: [Product] = []
#endif

let coreTargets: [Target] = [
    .target(name: "TLModel", dependencies: []),
    .target(name: "TLStore", dependencies: ["TLModel", .product(name: "GRDB", package: "GRDB.swift")]),
    .target(name: "TLIPC", dependencies: ["TLModel"]),
    .target(name: "TLCapture", dependencies: ["TLModel"]),
    .target(name: "TLSpeech", dependencies: ["TLModel"]),
    .target(name: "TLEmbed", dependencies: ["TLModel"]),
    .target(name: "TLAI", dependencies: ["TLModel"]),
    .target(name: "TLExtract", dependencies: ["TLModel", "TLAI"]),
    .target(name: "TLLinking", dependencies: ["TLModel", "TLEmbed"]),
    .target(name: "TLCorrelation", dependencies: []),
    .target(name: "TLFocus", dependencies: ["TLModel"]),
    .target(name: "TLPeople", dependencies: ["TLModel"]),
    .target(name: "TLExport", dependencies: ["TLModel"]),
    .target(name: "TLTestSupport", dependencies: ["TLAI"]),

    .testTarget(name: "TLModelTests", dependencies: ["TLModel"]),
    .testTarget(name: "TLStoreTests", dependencies: ["TLStore", "TLExport", "TLModel"]),
    .testTarget(name: "TLIPCTests", dependencies: ["TLIPC", "TLModel"]),
    .testTarget(name: "TLCaptureTests", dependencies: ["TLCapture"]),
    .testTarget(name: "TLSpeechTests", dependencies: ["TLSpeech", "TLModel", "TLStore", "TLCapture"]),
    .testTarget(name: "TLEmbedTests", dependencies: ["TLEmbed"]),
    .testTarget(name: "TLAITests", dependencies: ["TLAI", "TLModel"]),
    .testTarget(name: "TLExtractTests", dependencies: ["TLExtract", "TLModel"]),
    .testTarget(name: "TLLinkingTests", dependencies: ["TLLinking", "TLEmbed", "TLModel"]),
    .testTarget(name: "TLCorrelationTests", dependencies: ["TLCorrelation"]),
    .testTarget(name: "TLFocusTests", dependencies: ["TLFocus", "TLModel"]),
    .testTarget(name: "TLPeopleTests", dependencies: ["TLPeople", "TLModel"]),
    .testTarget(name: "TLExportTests", dependencies: ["TLExport", "TLModel"]),
    .testTarget(name: "TLTestSupportTests", dependencies: ["TLTestSupport"]),
]

#if os(macOS)
let appleTargets: [Target] = [
    .target(name: "TLDesign", dependencies: ["TLModel"]),
    .testTarget(name: "TLDesignTests", dependencies: ["TLDesign", "TLModel"]),
]
#else
let appleTargets: [Target] = []
#endif

let package = Package(
    name: "ThinklineKit",
    platforms: [
        .macOS(.v26),
    ],
    products: coreProducts + appleProducts,
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: coreTargets + appleTargets,
    swiftLanguageModes: [.v6]
)
