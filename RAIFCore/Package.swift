// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "RAIFCore", platforms: [.iOS(.v15), .macOS(.v12)], products: [.library(name: "RAIFCore", targets: ["RAIFCore"])], targets: [.target(name: "RAIFCore"), .testTarget(name: "RAIFCoreTests", dependencies: ["RAIFCore"])])
