// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TodoMemo",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "TodoMemo", targets: ["TodoMemoApp"]),
    ],
    targets: [
        .target(name: "TodoMemoCore"),
        .target(name: "TodoMemoUI", dependencies: ["TodoMemoCore"]),
        .executableTarget(name: "TodoMemoApp", dependencies: ["TodoMemoCore", "TodoMemoUI"]),
        .executableTarget(name: "TodoMemoChecks", dependencies: ["TodoMemoCore"], path: "Tests/TodoMemoChecks"),
    ],
    swiftLanguageVersions: [.v5]
)
