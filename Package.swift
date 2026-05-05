// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PomodoroEngine",
    products: [
        .library(name: "PomodoroEngine", targets: ["PomodoroEngine"]),
    ],
    targets: [
        .target(name: "PomodoroEngine", path: "Sources/PomodoroEngine"),
        .testTarget(
            name: "PomodoroEngineTests",
            dependencies: ["PomodoroEngine"],
            path: "Tests/PomodoroEngineTests"
        ),
    ]
)
