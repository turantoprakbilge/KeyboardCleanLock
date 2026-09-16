// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyboardCleanLock",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "KeyboardCleanLock", targets: ["KeyboardCleanLock"])],
    targets: [.executableTarget(name: "KeyboardCleanLock")]
)
