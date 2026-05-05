// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Core",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "PomodoroEngine", targets: ["PomodoroEngine"]),
        .library(name: "MeetingDetector", targets: ["MeetingDetector"]),
    ],
    targets: [
        .target(name: "PomodoroEngine"),
        .testTarget(name: "PomodoroEngineTests", dependencies: ["PomodoroEngine"]),

        .target(name: "MeetingDetector"),
        .testTarget(name: "MeetingDetectorTests", dependencies: ["MeetingDetector"]),
    ]
)
